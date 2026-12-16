package com.coveplayer.app

import android.app.Notification
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.StatFs
import android.os.Handler
import android.os.Looper
import androidx.media3.common.util.UnstableApi
import androidx.media3.database.StandaloneDatabaseProvider
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.cache.Cache
import androidx.media3.datasource.cache.NoOpCacheEvictor
import androidx.media3.datasource.cache.SimpleCache
import androidx.media3.exoplayer.offline.Download
import androidx.media3.exoplayer.offline.DownloadManager
import androidx.media3.exoplayer.offline.DownloadNotificationHelper
import androidx.media3.exoplayer.offline.DownloadRequest
import androidx.media3.exoplayer.offline.DownloadService
import androidx.media3.exoplayer.scheduler.Requirements
import androidx.media3.exoplayer.scheduler.Scheduler
import org.json.JSONObject
import java.io.File
import java.io.InterruptedIOException
import java.net.ConnectException
import java.net.UnknownHostException
import java.util.concurrent.Executors

private const val DOWNLOAD_NOTIFICATION_CHANNEL_ID = "offline_downloads"
private const val DOWNLOAD_FOREGROUND_NOTIFICATION_ID = 2
private const val DOWNLOAD_NOTIFICATION_UPDATE_INTERVAL_MS = 1_000L
private const val DOWNLOAD_SETTINGS_NAME = "offline_download_settings"
private const val DOWNLOAD_NETWORK_POLICY_KEY = "network_policy"
private const val DOWNLOAD_STORAGE_RESERVE_BYTES_KEY = "storage_reserve_bytes"
private const val MUSIC_CACHE_ENABLED_KEY = "music_cache_enabled"
private const val MUSIC_CACHE_LIMIT_BYTES_KEY = "music_cache_limit_bytes"
private const val MUSIC_CACHE_ID_PREFIX = "music:"
private const val DEFAULT_MUSIC_CACHE_LIMIT_BYTES = 512L * 1024L * 1024L
private const val DEFAULT_STORAGE_RESERVE_BYTES = 512L * 1024L * 1024L
private const val EXPECTED_BYTES_DATA_PREFIX = "cove.expectedBytes.v1:"
private const val DOWNLOAD_CREDENTIALS_NAME = "offline_download_credentials_private"
private const val DOWNLOAD_TASK_METADATA_FALLBACK_NAME = "offline_download_tasks_fallback"
private const val DOWNLOAD_FAILURE_REASONS_FALLBACK_NAME = "offline_download_failures_fallback"

private enum class OfflineDownloadNetworkPolicy(val wireValue: String) {
    WIFI_ONLY("wifiOnly"),
    ANY_NETWORK("anyNetwork"),
    ;

    companion object {
        fun fromWireValue(value: String?): OfflineDownloadNetworkPolicy =
            entries.firstOrNull { it.wireValue == value } ?: WIFI_ONLY
    }
}

class OfflineDownloadStorageException(
    val availableBytes: Long,
    val requiredBytes: Long,
) : IllegalStateException("Offline download exceeds the reserved storage budget.")

/**
 * Stable, user-facing-safe categories for download failures.
 *
 * The native downloader can include request URLs, headers, and server details
 * in exception messages. Keep only these allow-listed values across the
 * platform boundary and in persistent task state.
 */
private enum class OfflineDownloadFailureReason(val wireValue: String) {
    AUTHENTICATION("authentication"),
    FORBIDDEN("forbidden"),
    SOURCE_EXPIRED("sourceExpired"),
    NETWORK("network"),
    SERVER("server"),
    UNKNOWN("unknown"),
    ;

    companion object {
        fun classify(error: Throwable?): OfflineDownloadFailureReason {
            val responseCode = findHttpResponseCode(error)
            return when {
                responseCode == 401 -> AUTHENTICATION
                responseCode == 403 -> FORBIDDEN
                responseCode == 404 || responseCode == 410 -> SOURCE_EXPIRED
                responseCode != null && responseCode in 400..599 -> SERVER
                hasNetworkCause(error) -> NETWORK
                else -> UNKNOWN
            }
        }

        fun fromWireValue(value: String?): OfflineDownloadFailureReason? =
            entries.firstOrNull { it.wireValue == value }

        private fun findHttpResponseCode(error: Throwable?): Int? {
            var cause = error
            var depth = 0
            while (cause != null && depth < MAX_CAUSE_DEPTH) {
                if (cause is HttpDataSource.InvalidResponseCodeException) {
                    return cause.responseCode
                }
                cause = cause.cause
                depth += 1
            }
            return null
        }

        private fun hasNetworkCause(error: Throwable?): Boolean {
            var cause = error
            var depth = 0
            while (cause != null && depth < MAX_CAUSE_DEPTH) {
                if (
                    cause is UnknownHostException ||
                    cause is ConnectException ||
                    cause is InterruptedIOException ||
                    cause is HttpDataSource.HttpDataSourceException
                ) {
                    return true
                }
                cause = cause.cause
                depth += 1
            }
            return false
        }

        private const val MAX_CAUSE_DEPTH = 16
    }
}

@UnstableApi
class OfflineDownloadManager private constructor(context: Context) {
    private val appContext = context.applicationContext
    private val downloadSettings = appContext.getSharedPreferences(
        DOWNLOAD_SETTINGS_NAME,
        Context.MODE_PRIVATE,
    )
    private val credentials = appContext.getSharedPreferences(
        DOWNLOAD_CREDENTIALS_NAME,
        Context.MODE_PRIVATE,
    )
    private val taskMetadata = appContext.getSharedPreferences(
        DOWNLOAD_TASK_METADATA_FALLBACK_NAME,
        Context.MODE_PRIVATE,
    )
    private val failureReasons = appContext.getSharedPreferences(
        DOWNLOAD_FAILURE_REASONS_FALLBACK_NAME,
        Context.MODE_PRIVATE,
    )
    private val inMemoryCredentials = mutableMapOf<String, Map<String, String>>()
    private val credentialsLock = Any()
    private val dataSourceFactory = AuthenticatedHttpDataSourceFactory(context) { id -> headersFor(id) }
    private val cache: Cache = SimpleCache(
        File(appContext.filesDir, "offline-media"),
        // A completed download must remain playable until the user removes it.
        NoOpCacheEvictor(),
        StandaloneDatabaseProvider(appContext),
    )
    private val downloadManager = DownloadManager(
        appContext,
        StandaloneDatabaseProvider(appContext),
        cache,
        dataSourceFactory,
        Executors.newFixedThreadPool(3),
    )
    private var onDownloadChanged: ((Map<String, Any>) -> Unit)? = null
    private var networkPolicy = OfflineDownloadNetworkPolicy.fromWireValue(
        downloadSettings.getString(DOWNLOAD_NETWORK_POLICY_KEY, null),
    )
    private var storageReserveBytes = normalizeStorageReserve(
        downloadSettings.getLong(
            DOWNLOAD_STORAGE_RESERVE_BYTES_KEY,
            DEFAULT_STORAGE_RESERVE_BYTES,
        ),
    )
    private var musicCacheEnabled = downloadSettings.getBoolean(MUSIC_CACHE_ENABLED_KEY, false)
    private var musicCacheLimitBytes = downloadSettings.getLong(
        MUSIC_CACHE_LIMIT_BYTES_KEY,
        DEFAULT_MUSIC_CACHE_LIMIT_BYTES,
    )
    private var notMetRequirements = 0
    private val storageBudgetLock = Any()
    private val pendingAdmissionBytes = mutableMapOf<String, Long>()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pendingRemovals = mutableMapOf<String, (Boolean) -> Unit>()

    init {
        downloadManager.setRequirements(requirementsFor(networkPolicy))
        notMetRequirements = downloadManager.notMetRequirements
        downloadManager.addListener(object : DownloadManager.Listener {
            override fun onDownloadChanged(
                downloadManager: DownloadManager,
                download: Download,
                finalException: Exception?,
            ) {
                synchronized(storageBudgetLock) {
                    pendingAdmissionBytes.remove(download.request.id)
                }
                if (download.state == Download.STATE_FAILED) {
                    storeFailureReason(download.request.id, finalException)
                } else {
                    clearFailureReason(download.request.id)
                }
                notifyDownloadChanged(download)
                if (download.request.id.startsWith(MUSIC_CACHE_ID_PREFIX) &&
                    download.state == Download.STATE_COMPLETED
                ) {
                    trimMusicCache()
                }
            }

            override fun onDownloadRemoved(
                downloadManager: DownloadManager,
                download: Download,
            ) {
                synchronized(storageBudgetLock) {
                    pendingAdmissionBytes.remove(download.request.id)
                }
                finishRemoval(download.request.id, succeeded = true)
                notifyDownloadChanged(download, Download.STATE_REMOVING)
            }

            override fun onRequirementsStateChanged(
                downloadManager: DownloadManager,
                requirements: Requirements,
                notMetRequirements: Int,
            ) {
                this@OfflineDownloadManager.notMetRequirements = notMetRequirements
                notifyAllDownloadsChanged()
            }
        })
    }

    fun setDownloadListener(listener: ((Map<String, Any>) -> Unit)?) {
        onDownloadChanged = listener
    }

    fun cache(): Cache = cache

    fun downloadManager(): DownloadManager = downloadManager

    fun configure(networkPolicyValue: String?, storageReserve: Long?) {
        val configuredNetworkPolicy = OfflineDownloadNetworkPolicy.fromWireValue(networkPolicyValue)
        val configuredStorageReserve = normalizeStorageReserve(
            storageReserve ?: DEFAULT_STORAGE_RESERVE_BYTES,
        )
        synchronized(storageBudgetLock) {
            networkPolicy = configuredNetworkPolicy
            storageReserveBytes = configuredStorageReserve
            downloadSettings.edit()
                .putString(DOWNLOAD_NETWORK_POLICY_KEY, networkPolicy.wireValue)
                .putLong(DOWNLOAD_STORAGE_RESERVE_BYTES_KEY, storageReserveBytes)
                .apply()
        }
        downloadManager.setRequirements(requirementsFor(configuredNetworkPolicy))
        notMetRequirements = downloadManager.notMetRequirements
        notifyAllDownloadsChanged()
    }

    fun enqueue(
        id: String,
        url: String,
        headers: Map<String, String>,
        title: String,
        expectedBytes: Long?,
    ) {
        val sourceUri = Uri.parse(url)
        // Authentication always travels in encrypted request headers. Keeping
        // no query parameters in the persisted request prevents signed URLs,
        // api_key, token, and future credential names from reaching the index.
        val sanitizedUri = sourceUri.buildUpon().clearQuery().build()
        val knownExpectedBytes = expectedBytes?.takeIf { it > 0L }
        val requestBuilder = DownloadRequest.Builder(id, sanitizedUri)
            .setCustomCacheKey(id)
        knownExpectedBytes?.let {
            requestBuilder.setData(expectedBytesData(it))
        }
        val request = requestBuilder.build()

        synchronized(storageBudgetLock) {
            requireStorageBudget(expectedBytes)
            val previousPendingAdmission = pendingAdmissionBytes[id]
            knownExpectedBytes?.let { pendingAdmissionBytes[id] = it }
            try {
                storeHeaders(id, headers)
                taskMetadata.edit().putString(id, title).apply()
                clearFailureReason(id)
                DownloadService.sendAddDownload(
                    appContext,
                    CoveDownloadService::class.java,
                    request,
                    false,
                )
            } catch (error: Throwable) {
                if (previousPendingAdmission == null) {
                    pendingAdmissionBytes.remove(id)
                } else {
                    pendingAdmissionBytes[id] = previousPendingAdmission
                }
                throw error
            }
        }
    }

    fun pause(id: String) = DownloadService.sendSetStopReason(
        appContext,
        CoveDownloadService::class.java,
        id,
        STOP_REASON_USER,
        false,
    )

    fun resume(id: String) {
        clearFailureReason(id)
        DownloadService.sendSetStopReason(
            appContext,
            CoveDownloadService::class.java,
            id,
            STOP_REASON_NONE,
            false,
        )
    }

    fun retry(id: String) {
        val download = downloadManager.downloadIndex.getDownload(id) ?: return
        clearFailureReason(id)
        DownloadService.sendAddDownload(
            appContext,
            CoveDownloadService::class.java,
            download.request,
            false,
        )
    }

    fun remove(id: String, onComplete: (Boolean) -> Unit) {
        if (pendingRemovals.containsKey(id)) {
            onComplete(false)
            return
        }
        if (downloadManager.downloadIndex.getDownload(id) == null) {
            clearRemovedDownloadState(id)
            onComplete(true)
            return
        }
        synchronized(storageBudgetLock) {
            pendingAdmissionBytes.remove(id)
        }
        pendingRemovals[id] = onComplete
        try {
            DownloadService.sendRemoveDownload(
                appContext,
                CoveDownloadService::class.java,
                id,
                false,
            )
        } catch (_: Exception) {
            finishRemoval(id, succeeded = false)
            return
        }
        mainHandler.postDelayed({ finishRemoval(id, succeeded = false) }, 15_000L)
    }

    fun configureMusicCache(enabled: Boolean, limitBytes: Long) {
        require(limitBytes in 1L..(2L * 1024L * 1024L * 1024L))
        musicCacheEnabled = enabled
        musicCacheLimitBytes = limitBytes
        downloadSettings.edit()
            .putBoolean(MUSIC_CACHE_ENABLED_KEY, enabled)
            .putLong(MUSIC_CACHE_LIMIT_BYTES_KEY, limitBytes)
            .apply()
        if (!enabled) {
            musicDownloads().filter { it.state != Download.STATE_COMPLETED }
                .forEach { remove(it.request.id) { } }
        } else {
            trimMusicCache()
        }
    }

    fun enqueueMusic(
        id: String,
        url: String,
        headers: Map<String, String>,
        title: String,
        expectedBytes: Long?,
    ) {
        require(id.startsWith(MUSIC_CACHE_ID_PREFIX))
        check(musicCacheEnabled) { "Music listening cache is disabled." }
        require(expectedBytes != null && expectedBytes > 0 &&
            expectedBytes <= musicCacheLimitBytes) {
            "Music file has no supported size for the cache."
        }
        val existing = downloadManager.downloadIndex.getDownload(id)
        if (existing != null && existing.state != Download.STATE_FAILED &&
            existing.state != Download.STATE_STOPPED
        ) return
        enqueue(id, url, headers, title, expectedBytes)
    }

    private fun musicDownloads(): List<Download> {
        val downloads = mutableListOf<Download>()
        downloadManager.downloadIndex.getDownloads().use { cursor ->
            while (cursor.moveToNext()) {
                if (cursor.download.request.id.startsWith(MUSIC_CACHE_ID_PREFIX)) {
                    downloads += cursor.download
                }
            }
        }
        return downloads
    }

    private fun trimMusicCache() {
        val completed = musicDownloads()
            .filter { it.state == Download.STATE_COMPLETED }
            .sortedBy { it.startTimeMs }
        var usedBytes = completed.sumOf { it.bytesDownloaded }
        for (download in completed) {
            if (usedBytes <= musicCacheLimitBytes) break
            if (pendingRemovals.containsKey(download.request.id)) continue
            usedBytes -= download.bytesDownloaded
            remove(download.request.id) { }
        }
    }

    private fun finishRemoval(id: String, succeeded: Boolean) {
        val completion = pendingRemovals.remove(id) ?: return
        if (succeeded) clearRemovedDownloadState(id)
        completion(succeeded)
    }

    private fun clearRemovedDownloadState(id: String) {
        credentials.edit().remove(id).apply()
        synchronized(credentialsLock) {
            inMemoryCredentials.remove(id)
        }
        taskMetadata.edit().remove(id).apply()
        clearFailureReason(id)
    }

    fun list(): List<Map<String, Any>> {
        val downloads = mutableListOf<Map<String, Any>>()
        downloadManager.downloadIndex.getDownloads().use { cursor ->
            while (cursor.moveToNext()) {
                downloads += snapshot(cursor.download)
            }
        }
        return downloads
    }

    fun status(id: String): Map<String, Any> {
        val download = downloadManager.downloadIndex.getDownload(id)
        return download?.let(::snapshot) ?: mapOf(
            "id" to id,
            "title" to id,
            "state" to "none",
            "bytesDownloaded" to 0,
            "contentLength" to 0,
        )
    }

    fun storageStatus(): Map<String, Long> = synchronized(storageBudgetLock) {
        mapOf(
            "availableBytes" to availableStorageBytes(),
            "storageReserveBytes" to storageReserveBytes,
            "pendingReservedBytes" to pendingReservedBytes(),
        )
    }

    fun completedSource(id: String): String? {
        val download = downloadManager.downloadIndex.getDownload(id) ?: return null
        if (download.state != Download.STATE_COMPLETED) return null
        // CacheDataSource is addressed by the explicit cache key, so a
        // cache-only playback request does not need any signed query string.
        // Keeping the path preserves Media3's content-type inference while
        // preventing server tokens from crossing back into Flutter.
        return download.request.uri.buildUpon().clearQuery().build().toString()
    }

    private fun notifyDownloadChanged(download: Download, state: Int = download.state) {
        onDownloadChanged?.invoke(snapshot(download, state))
    }

    private fun notifyAllDownloadsChanged() {
        val listener = onDownloadChanged ?: return
        list().forEach(listener)
    }

    private fun snapshot(download: Download, state: Int = download.state): Map<String, Any> {
        val snapshot = linkedMapOf<String, Any>(
            "id" to download.request.id,
            "title" to (taskMetadata.getString(download.request.id, download.request.id) ?: download.request.id),
            "state" to stateName(state),
            "bytesDownloaded" to download.bytesDownloaded,
            "contentLength" to download.contentLength,
        )
        failureReasonFor(download.request.id, state)?.let {
            snapshot["failureReason"] = it
        }
        return snapshot
    }

    private fun storeFailureReason(id: String, exception: Throwable?) {
        val reason = OfflineDownloadFailureReason.classify(exception)
        failureReasons.edit().putString(id, reason.wireValue).apply()
    }

    private fun clearFailureReason(id: String) {
        failureReasons.edit().remove(id).apply()
    }

    private fun failureReasonFor(id: String, state: Int): String? {
        if (state != Download.STATE_FAILED) return null
        return OfflineDownloadFailureReason.fromWireValue(failureReasons.getString(id, null))
            ?.wireValue
            ?: OfflineDownloadFailureReason.UNKNOWN.wireValue
    }

    private fun storeHeaders(id: String, headers: Map<String, String>) {
        val normalized = CoveNetworkPolicy.withUserAgent(headers)
        credentials.edit()
            .putString(id, JSONObject(normalized).toString())
            .apply()
        synchronized(credentialsLock) {
            inMemoryCredentials[id] = normalized
        }
    }

    private fun headersFor(id: String?): Map<String, String> {
        if (id.isNullOrBlank()) return emptyMap()
        val memoryHeaders = synchronized(credentialsLock) { inMemoryCredentials[id] }
        val encoded = runCatching { credentials.getString(id, null) }.getOrNull()
        if (encoded == null) return memoryHeaders ?: emptyMap()
        return runCatching {
            val json = JSONObject(encoded)
            json.keys().asSequence().associateWith { key -> json.getString(key) }
        }.getOrElse { memoryHeaders ?: emptyMap() }
    }

    private fun stateName(state: Int) = when {
        state == Download.STATE_QUEUED && isWaitingForWifi() -> "waitingForWifi"
        else -> when (state) {
            Download.STATE_QUEUED -> "queued"
            Download.STATE_STOPPED -> "paused"
            Download.STATE_DOWNLOADING, Download.STATE_RESTARTING -> "downloading"
            Download.STATE_COMPLETED -> "completed"
            Download.STATE_FAILED -> "failed"
            Download.STATE_REMOVING -> "none"
            else -> "queued"
        }
    }

    private fun isWaitingForWifi(): Boolean =
        networkPolicy == OfflineDownloadNetworkPolicy.WIFI_ONLY &&
            notMetRequirements and Requirements.NETWORK_UNMETERED != 0

    private fun requirementsFor(policy: OfflineDownloadNetworkPolicy) = Requirements(
        when (policy) {
            OfflineDownloadNetworkPolicy.WIFI_ONLY -> Requirements.NETWORK_UNMETERED
            OfflineDownloadNetworkPolicy.ANY_NETWORK -> Requirements.NETWORK
        },
    )

    private fun requireStorageBudget(expectedBytes: Long?) {
        val availableBytes = availableStorageBytes()
        val requiredBytes = requiredBytesFor(expectedBytes)
        if (availableBytes < requiredBytes) {
            throw OfflineDownloadStorageException(availableBytes, requiredBytes)
        }
    }

    private fun availableStorageBytes(): Long =
        StatFs(appContext.filesDir.absolutePath).availableBytes

    private fun requiredBytesFor(expectedBytes: Long?): Long {
        val incomingExpectedBytes = expectedBytes?.coerceAtLeast(0L) ?: 0L
        return saturatingAdd(
            storageReserveBytes,
            saturatingAdd(pendingReservedBytes(), incomingExpectedBytes),
        )
    }

    private fun pendingReservedBytes(): Long {
        var reservedBytes = 0L
        val representedPendingAdmissions = mutableSetOf<String>()
        downloadManager.downloadIndex.getDownloads().use { cursor ->
            while (cursor.moveToNext()) {
                val download = cursor.download
                if (!countsTowardStorageReservation(download)) continue
                knownExpectedBytesFor(download)?.let { expectedBytes ->
                    reservedBytes = saturatingAdd(
                        reservedBytes,
                        (expectedBytes - download.bytesDownloaded).coerceAtLeast(0L),
                    )
                    if (pendingAdmissionBytes[download.request.id] == expectedBytesFor(download)) {
                        representedPendingAdmissions += download.request.id
                    }
                }
            }
        }
        pendingAdmissionBytes.forEach { (id, expectedBytes) ->
            if (id !in representedPendingAdmissions) {
                reservedBytes = saturatingAdd(reservedBytes, expectedBytes)
            }
        }
        return reservedBytes
    }

    private fun countsTowardStorageReservation(download: Download): Boolean =
        download.state != Download.STATE_COMPLETED &&
            download.state != Download.STATE_REMOVING

    private fun knownExpectedBytesFor(download: Download): Long? =
        maxOf(
            expectedBytesFor(download) ?: 0L,
            download.contentLength.coerceAtLeast(0L),
        ).takeIf { it > 0L }

    private fun expectedBytesFor(download: Download): Long? {
        val data = download.request.data ?: return null
        val encoded = String(data, Charsets.UTF_8)
        if (!encoded.startsWith(EXPECTED_BYTES_DATA_PREFIX)) return null
        return encoded.removePrefix(EXPECTED_BYTES_DATA_PREFIX)
            .toLongOrNull()
            ?.takeIf { it > 0L }
    }

    private fun expectedBytesData(expectedBytes: Long): ByteArray =
        "$EXPECTED_BYTES_DATA_PREFIX$expectedBytes".toByteArray(Charsets.UTF_8)

    private fun saturatingAdd(first: Long, second: Long): Long {
        if (first >= Long.MAX_VALUE - second) return Long.MAX_VALUE
        return first + second
    }

    private fun normalizeStorageReserve(value: Long): Long = when (value) {
        0L,
        128L * 1024L * 1024L,
        256L * 1024L * 1024L,
        512L * 1024L * 1024L,
        1024L * 1024L * 1024L,
        2L * 1024L * 1024L * 1024L,
        5L * 1024L * 1024L * 1024L,
        -> value
        else -> DEFAULT_STORAGE_RESERVE_BYTES
    }

    private class AuthenticatedHttpDataSourceFactory(
        context: Context,
        private val headersFor: (String?) -> Map<String, String>,
    ) : HttpDataSource.Factory {
        private val delegateFactory = CoveMediaHttp2.factory(context)

        override fun setDefaultRequestProperties(
            defaultRequestProperties: MutableMap<String, String>,
        ): HttpDataSource.Factory {
            delegateFactory.setDefaultRequestProperties(
                CoveNetworkPolicy.withUserAgent(defaultRequestProperties).toMutableMap(),
            )
            return this
        }

        override fun createDataSource(): HttpDataSource =
            AuthenticatedHttpDataSource(headersFor, delegateFactory.createDataSource())
    }

    private class AuthenticatedHttpDataSource(
        private val headersFor: (String?) -> Map<String, String>,
        private val delegate: HttpDataSource,
    ) : HttpDataSource {
        override fun setRequestProperty(name: String, value: String) = delegate.setRequestProperty(name, value)
        override fun clearRequestProperty(name: String) = delegate.clearRequestProperty(name)
        override fun clearAllRequestProperties() = delegate.clearAllRequestProperties()
        override fun getResponseCode(): Int = delegate.responseCode
        override fun getResponseHeaders(): Map<String, List<String>> = delegate.responseHeaders
        override fun addTransferListener(transferListener: TransferListener) = delegate.addTransferListener(transferListener)
        override fun open(dataSpec: DataSpec): Long = delegate.open(
            dataSpec.withRequestHeaders(
                CoveNetworkPolicy.withUserAgent(headersFor(dataSpec.key)),
            ),
        )
        override fun read(buffer: ByteArray, offset: Int, length: Int): Int =
            delegate.read(buffer, offset, length)
        override fun getUri(): Uri? = delegate.uri
        override fun close() = delegate.close()
    }

    companion object {
        private const val STOP_REASON_NONE = 0
        private const val STOP_REASON_USER = 1
        @Volatile private var instance: OfflineDownloadManager? = null

        fun shared(context: Context): OfflineDownloadManager = instance ?: synchronized(this) {
            instance ?: OfflineDownloadManager(context).also { instance = it }
        }
    }
}

@UnstableApi
class CoveDownloadService : DownloadService(
    DOWNLOAD_FOREGROUND_NOTIFICATION_ID,
    DOWNLOAD_NOTIFICATION_UPDATE_INTERVAL_MS,
    DOWNLOAD_NOTIFICATION_CHANNEL_ID,
    R.string.offline_download_notification_channel_name,
    R.string.offline_download_notification_channel_description,
) {
    private val notificationHelper by lazy {
        DownloadNotificationHelper(this, DOWNLOAD_NOTIFICATION_CHANNEL_ID)
    }

    override fun getDownloadManager(): DownloadManager =
        OfflineDownloadManager.shared(applicationContext).downloadManager()

    override fun getScheduler(): Scheduler? = null

    override fun getForegroundNotification(
        downloads: List<Download>,
        notMetRequirements: Int,
    ): Notification = notificationHelper.buildProgressNotification(
        this,
        android.R.drawable.stat_sys_download,
        null,
        null,
        downloads,
        notMetRequirements,
    )
}
