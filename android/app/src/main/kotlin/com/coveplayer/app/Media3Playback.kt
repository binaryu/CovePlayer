package com.coveplayer.app

import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.PictureInPictureParams
import android.content.DialogInterface
import android.content.Intent
import android.content.Context
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Typeface
import android.media.AudioManager
import android.media.audiofx.BassBoost
import android.media.audiofx.Equalizer
import android.media.audiofx.DynamicsProcessing
import android.media.AudioAttributes as PlatformAudioAttributes
import android.media.MediaMetadataRetriever
import android.net.ConnectivityManager
import android.net.Network
import android.net.TrafficStats
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import android.util.Rational
import android.util.Log
import android.view.PixelCopy
import android.view.SurfaceView
import android.view.TextureView
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.PlaybackException
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSourceException
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.FileDataSource
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.ExoPlaybackException
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecDecoderException
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import androidx.media3.exoplayer.source.MergingMediaSource
import androidx.media3.exoplayer.source.ProgressiveMediaSource
import androidx.media3.exoplayer.source.SingleSampleMediaSource
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.text.SubtitleExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.exoplayer.hls.DefaultHlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaSource
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.PlayerView
import androidx.media3.ui.CaptionStyleCompat
import androidx.mediarouter.app.MediaRouteChooserDialogFragment
import androidx.mediarouter.media.MediaRouter
import androidx.mediarouter.media.MediaRouteSelector
import com.google.android.gms.cast.CastMediaControlIntent
import com.google.android.gms.cast.CastStatusCodes
import com.google.android.gms.cast.MediaInfo
import com.google.android.gms.cast.MediaLoadRequestData
import com.google.android.gms.cast.MediaMetadata
import com.google.android.gms.cast.framework.CastContext
import com.google.android.gms.cast.framework.CastSession
import com.google.android.gms.cast.framework.SessionManagerListener
import com.google.android.gms.common.images.WebImage
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.InterruptedIOException
import java.io.IOException
import java.net.SocketException
import java.security.MessageDigest
import java.net.UnknownHostException
import java.io.ByteArrayOutputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import android.util.LruCache
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@UnstableApi
internal class Media3Player : EventChannel.StreamHandler {
    private var exoPlayer: ExoPlayer? = null
    private var events: EventChannel.EventSink? = null
    private var pictureInPicture = false
    private var playerView: PlayerView? = null
    private var appContext: Context? = null
    private var offlineCache: androidx.media3.datasource.cache.Cache? = null
    private val streamingCache = Media3StreamingCache()
    private val preloadExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private var preloadTask: java.util.concurrent.Future<*>? = null
    private var preloadSessionId: String? = null
    private var preloadAttemptId: Long? = null
    private data class PreloadedRange(val cache: Any, val key: String, val end: Long)
    private var completedPreload: PreloadedRange? = null
    private var preloadCancellation: AtomicBoolean? = null
    private val streamingCacheClearPending = AtomicBoolean(false)
    private var activeStreamingCache = false
    private var streamingCacheMaximumBytes = 0L
    private var clearCacheAfterPlayback = false
    // MediaMetadataRetriever has no CacheDataSource integration. Keep the
    // cache-only state here so thumbnail and frame work cannot reopen the
    // negotiated URL while an offline fallback is playing.
    private var offlineOnly = false
    private var itemId: String? = null
    private var reportContext: PlaybackReportContext? = null
    private var thumbnailUrl: String? = null
    private var thumbnailHeaders: Map<String, String> = emptyMap()
    private var thumbnailSession = 0L
    private val thumbnailExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val thumbnailCache = LruCache<Int, ByteArray>(12)
    private val thumbnailRequests = mutableMapOf<Int, MutableList<MethodChannel.Result>>()
    private var subtitleConfigurations: List<MediaItem.SubtitleConfiguration> = emptyList()
    private val failedSubtitleUris = mutableSetOf<Uri>()
    private var pendingSidecarSelection: String? = null
    private var pendingSubtitleRestoreId: String? = null
    private var subtitleRestoreGeneration = 0L
    private var playbackMediaItem: MediaItem? = null
    private var playbackSourceBuilder: ((MediaItem) -> MediaSource)? = null
    private var libass: Media3Libass? = null
    private var embeddedSubtitleOffsetSource: SubtitleOffsetMediaSource? = null
    private var sidecarSubtitleOffsetSources: List<SubtitleOffsetMediaSource> = emptyList()
    private var manualSubtitleOffsetUs = 0L
    private var hlsSubtitleOffsetUs = 0L
    private var frameExportCancellationListener: (() -> Unit)? = null
    private var desiredSpeed = 1f
    private var desiredResizeMode = "fit"
    private var desiredSeekMode = "precise"
    private val retryHandler = Handler(Looper.getMainLooper())
    private val snapshotHandler = Handler(Looper.getMainLooper())
    private var retryAttempts = 0
    private var decoderRetryAttempts = 0
    private var retriedReclaimedDecoder = false
    private var retryTask: Runnable? = null
    private var resumeRecoveryTask: Runnable? = null
    private var networkRetryManager: ConnectivityManager? = null
    private var networkRetryCallback: ConnectivityManager.NetworkCallback? = null
    private var snapshotTask: Runnable? = null
    private var activeSession: PlayerSession? = null
    private var sessionGeneration = 0L
    private var videoDecoderName: String? = null
    private var audioDecoderName: String? = null
    private var droppedVideoFrames = 0L
    private var subtitleTypeface: Typeface? = null
    private var subtitleFallbackFontAsset = "assets/fonts/HarmonyOS_Sans_SC_Regular.ttf"
    private var mediaSessionEnabled = true
    private var musicEqualizer: Equalizer? = null
    private var musicBassBoost: BassBoost? = null
    private var musicChannelEffect: DynamicsProcessing? = null
    private var musicSoundEnabled = false
    private var musicBandGains = listOf(0, 0, 0, 0, 0)
    private var musicBassStrength = 0
    private var musicSpatialAudio = false
    private var musicChannelMode = "stereo"
    private var musicBalance = 0
    private var musicPreampDb = 0
    private var musicSkipSilence = false
    private var musicIsMusic = false
    private var musicAudioOutputMode = "automatic"
    private var musicSoundUnavailable = false

    fun setMusicSoundPreferences(
        enabled: Boolean,
        bandGains: List<Int>,
        bassBoost: Int,
        spatialAudio: Boolean,
        channelMode: String,
        balance: Int,
        preampDb: Int,
        skipSilence: Boolean,
    ): Boolean {
        require(bandGains.size == 5 && bandGains.all { it in -12..12 })
        require(bassBoost in 0..1000)
        require(channelMode in setOf("stereo", "left", "right"))
        require(balance in -100..100)
        require(preampDb in -12..12)
        musicSoundEnabled = enabled
        musicBandGains = bandGains
        musicBassStrength = bassBoost
        musicSpatialAudio = spatialAudio
        musicChannelMode = channelMode
        musicBalance = balance
        musicPreampDb = preampDb
        musicSkipSilence = skipSilence
        exoPlayer?.let { player ->
            player.skipSilenceEnabled = musicIsMusic && skipSilence
            player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                .setMaxAudioChannelCount(
                    if (musicAudioOutputMode == "stereo" ||
                        (musicIsMusic && (channelMode != "stereo" || balance != 0))) 2
                    else Int.MAX_VALUE,
                ).build()
            if (musicIsMusic && Build.VERSION.SDK_INT >= 32) {
                player.setAudioAttributes(
                    AudioAttributes.Builder().setSpatializationBehavior(
                        if (spatialAudio) PlatformAudioAttributes.SPATIALIZATION_BEHAVIOR_AUTO
                        else PlatformAudioAttributes.SPATIALIZATION_BEHAVIOR_NEVER,
                    ).build(),
                    true,
                )
            }
        }
        return applyMusicSoundPreferences()
    }

    private fun releaseMusicSoundEffects() {
        musicEqualizer?.release()
        musicEqualizer = null
        musicBassBoost?.release()
        musicBassBoost = null
        musicChannelEffect?.release()
        musicChannelEffect = null
    }

    private fun applyMusicSoundPreferences(): Boolean {
        releaseMusicSoundEffects()
        musicSoundUnavailable = false
        val sessionId = exoPlayer?.audioSessionId ?: return true
        if (!musicIsMusic) return true
        if (musicSpatialAudio && Build.VERSION.SDK_INT < 32) {
            musicSoundUnavailable = true
            emitCurrent(mapOf("type" to "musicSoundError"))
            return false
        }
        if ((musicChannelMode != "stereo" || musicBalance != 0 || musicPreampDb != 0) &&
            Build.VERSION.SDK_INT < 28) {
            musicSoundUnavailable = true
            emitCurrent(mapOf("type" to "musicSoundError"))
            return false
        }
        if (sessionId == C.AUDIO_SESSION_ID_UNSET) return true
        try {
            if (musicSoundEnabled) {
                val equalizer = Equalizer(0, sessionId)
                musicEqualizer = equalizer
                val frequencies = intArrayOf(60, 230, 910, 3600, 14000)
                val range = equalizer.bandLevelRange
                for (index in frequencies.indices) {
                    val band = equalizer.getBand(frequencies[index] * 1000)
                    val level = (musicBandGains[index] * 100)
                        .coerceIn(range[0].toInt(), range[1].toInt()).toShort()
                    equalizer.setBandLevel(band, level)
                }
                equalizer.enabled = true
                if (musicBassStrength > 0) {
                    val bass = BassBoost(0, sessionId)
                    musicBassBoost = bass
                    bass.setStrength(musicBassStrength.toShort())
                    bass.enabled = true
                }
            }
            if (musicChannelMode != "stereo" || musicBalance != 0 || musicPreampDb != 0) {
                val channelEffect = DynamicsProcessing(sessionId)
                musicChannelEffect = channelEffect
                if (channelEffect.channelCount < 2) {
                    throw IllegalStateException("Stereo channel effect unavailable")
                }
                val leftGain = if (musicChannelMode == "right") -60f
                    else musicPreampDb - if (musicBalance > 0) 60f * musicBalance / 100 else 0f
                val rightGain = if (musicChannelMode == "left") -60f
                    else musicPreampDb - if (musicBalance < 0) -60f * musicBalance / 100 else 0f
                channelEffect.setInputGainbyChannel(0, leftGain)
                channelEffect.setInputGainbyChannel(1, rightGain)
                channelEffect.enabled = true
            }
            return true
        } catch (error: RuntimeException) {
            releaseMusicSoundEffects()
            musicSoundUnavailable = true
            Log.w(TAG, "Music sound effect unavailable for current audio session", error)
            emitCurrent(mapOf("type" to "musicSoundError"))
            return false
        }
    }

    fun setOfflineCache(cache: androidx.media3.datasource.cache.Cache) {
        offlineCache = cache
    }

    fun clearStreamingCache(context: Context, result: MethodChannel.Result) {
        if (exoPlayer != null || !streamingCacheClearPending.compareAndSet(false, true)) {
            result.error("cache_clear_busy", "请先关闭播放器或等待当前清理完成", null)
            return
        }
        streamingCache.invalidateSources()
        cancelPreload()
        scheduleStreamingCacheClear(context.applicationContext) { error ->
            if (error == null) result.success(null)
            else result.error("cache_clear_failed", "清空磁盘缓存失败", null)
        }
    }

    private fun scheduleStreamingCacheClear(context: Context, completed: (Exception?) -> Unit) {
        // 清理与预读共用队列；若取消后的网络读取迟迟不退出，及时报告失败。
        val state = AtomicInteger(0)
        val timeout = Runnable {
            if (state.compareAndSet(0, 2)) {
                streamingCacheClearPending.set(false)
                completed(IOException("Waiting for preload cancellation timed out"))
            }
        }
        retryHandler.postDelayed(timeout, 30_000L)
        try {
            preloadExecutor.execute {
                if (!state.compareAndSet(0, 1)) return@execute
                val error = try {
                    streamingCache.clear(context)
                    null
                } catch (failure: Exception) {
                    failure
                } finally {
                    streamingCacheClearPending.set(false)
                }
                retryHandler.post {
                    retryHandler.removeCallbacks(timeout)
                    completed(error)
                }
            }
        } catch (error: Exception) {
            retryHandler.removeCallbacks(timeout)
            if (state.compareAndSet(0, 2)) {
                streamingCacheClearPending.set(false)
                completed(error)
            }
        }
    }

    fun cancelPreload(expectedSessionId: String? = null, expectedAttemptId: Long? = null) {
        val cancellation = preloadCancellation ?: return
        if (expectedSessionId != null && expectedSessionId != preloadSessionId) return
        if (expectedAttemptId != null && expectedAttemptId != preloadAttemptId) return
        val canceledAttemptId = preloadAttemptId
        cancellation.set(true)
        preloadTask?.cancel(true)
        preloadTask = null
        preloadCancellation = null
        preloadSessionId = null
        preloadAttemptId = null
        emitCurrent(mapOf("type" to "preload", "status" to "cancel_requested", "attemptId" to canceledAttemptId))
    }

    private fun streamingCacheKey(scope: String, url: String): String {
        // 该缓存键不包含可能含凭据的原始 URL，且同一输入跨进程保持稳定。
        val source = "${scope.length}:$scope$url"
        return java.util.UUID.nameUUIDFromBytes(source.toByteArray(Charsets.UTF_8)).toString()
    }

    /** Warm the beginning of the next online item without replacing the active player. */
    fun preload(
        context: Context,
        url: String,
        sourceMimeType: String?,
        headers: Map<String, String>,
        cacheScopeKey: String,
        maximumBytes: Long,
        ignoreInvalidCertificates: Boolean,
        mediaProxyRoute: CoveMediaProxyRoute,
        sessionId: String? = null,
        attemptId: Long? = null,
    ): String {
        if (sessionId == null || sessionId != activeSession?.id) return "session_changed"
        if (streamingCacheClearPending.get() || !activeStreamingCache) return "cache_unavailable"
        if (clearCacheAfterPlayback) return "cache_cleared_after_playback"
        val cache = streamingCache.current() ?: return "cache_unavailable"
        if (isHlsSource(url, sourceMimeType) || isDashSource(url, sourceMimeType)) {
            return "unsupported_stream"
        }
        val cacheKey = streamingCacheKey(cacheScopeKey, url)
        val length = maximumBytes.coerceIn(0L, 8L * 1024 * 1024)
        if (length == 0L) return "invalid_length"
        cancelPreload()
        val cancellation = AtomicBoolean(false)
        var read = 0L
        var cachedBytes = 0L
        val sourceFactory = streamingCache.track(DataSource.Factory {
            val upstreamFactory = DefaultDataSource.Factory(
                context,
                PrimaryMediaHeadersDataSourceFactory(
                    primaryUrl = url,
                    headers = CoveNetworkPolicy.withUserAgent(headers),
                    ignoreInvalidCertificates = ignoreInvalidCertificates,
                    mediaProxyRoute = mediaProxyRoute,
                    http2Enabled = CoveMediaHttp2.enabled(context),
                ),
            )
            CacheDataSource.Factory()
                .setCache(cache)
                .setUpstreamDataSourceFactory(upstreamFactory)
                .setCacheKeyFactory { _: DataSpec -> cacheKey }
                .createDataSource()
        }, onClosed = {
            if (!cancellation.get() && read > 0) {
                cachedBytes = cache.getCachedBytes(cacheKey, 0, read)
            }
        }) { streamingCacheClearPending.get() }
        preloadCancellation = cancellation
        preloadSessionId = sessionId
        preloadAttemptId = attemptId
        preloadTask = preloadExecutor.submit {
            try {
                retryHandler.post {
                    if (preloadCancellation === cancellation && !cancellation.get() &&
                        activeSession?.id == sessionId && preloadAttemptId == attemptId
                    ) {
                        emitCurrent(mapOf("type" to "preload", "status" to "in_progress", "attemptId" to attemptId))
                    }
                }
                val dataSource = sourceFactory.createDataSource()
                val dataSpec = DataSpec.Builder()
                    .setUri(Uri.parse(url))
                    .setPosition(0)
                    .setLength(length)
                    .setKey(cacheKey)
                    .build()
                val buffer = ByteArray(64 * 1024)
                try {
                    if (cancellation.get()) return@submit
                    dataSource.open(dataSpec)
                    while (read < length && !cancellation.get()) {
                        val count = dataSource.read(
                            buffer,
                            0,
                            minOf(buffer.size.toLong(), length - read).toInt(),
                        )
                        if (count == C.RESULT_END_OF_INPUT) break
                        if (count <= 0) continue
                        read += count
                    }
                } finally {
                    dataSource.close()
                }
                if (cancellation.get()) return@submit
                val completed = read > 0 && cachedBytes == read
                retryHandler.post {
                    if (preloadCancellation !== cancellation || cancellation.get() ||
                        activeSession?.id != sessionId) return@post
                    preloadTask = null
                    preloadCancellation = null
                    preloadSessionId = null
                    preloadAttemptId = null
                    if (completed) completedPreload = PreloadedRange(cache, cacheKey, cachedBytes)
                    emitCurrent(
                        mapOf(
                            "type" to "preload",
                            "attemptId" to attemptId,
                            "status" to if (completed) "completed" else "failed",
                            "bytes" to cachedBytes,
                            "reason" to if (completed) null else "cache_incomplete",
                        ),
                    )
                }
            } catch (error: Exception) {
                if (!cancellation.get()) {
                    val responseCode = findHttpResponseCode(error)
                    val reason = when (responseCode) {
                        401 -> "authentication"
                        403 -> "forbidden"
                        404, 410 -> "stream_expired"
                        429 -> "server_busy"
                        in 500..599 -> "server_unavailable"
                        else -> when {
                            hasNetworkCause(error) -> "network"
                            error is IOException -> "preload_io_error"
                            else -> "preload_failed"
                        }
                    }
                    retryHandler.post {
                        if (preloadCancellation !== cancellation || cancellation.get() ||
                            activeSession?.id != sessionId) return@post
                        preloadTask = null
                        preloadCancellation = null
                        preloadSessionId = null
                        preloadAttemptId = null
                        emitCurrent(
                            mapOf(
                                "type" to "preload",
                                "attemptId" to attemptId,
                                "status" to "failed",
                                "reason" to reason,
                                "responseCode" to responseCode,
                            ),
                        )
                    }
                }
            }
        }
        return "started"
    }

    private fun observePreloadedRange(range: PreloadedRange, session: PlayerSession): DataSource.Factory {
        val positions = java.util.IdentityHashMap<DataSource, Long>()
        val reported = AtomicBoolean(false)
        val listener = object : TransferListener {
            override fun onTransferInitializing(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) = Unit

            override fun onTransferStart(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {
                if (!isNetwork && dataSpec.key == range.key) {
                    synchronized(positions) {
                        positions[source] = dataSpec.uriPositionOffset + dataSpec.position
                    }
                }
            }

            override fun onBytesTransferred(
                source: DataSource,
                dataSpec: DataSpec,
                isNetwork: Boolean,
                bytesTransferred: Int,
            ) {
                val start = synchronized(positions) {
                    val position = positions[source] ?: return
                    positions[source] = position + bytesTransferred
                    position
                }
                if (bytesTransferred > 0 && start < range.end &&
                    start + bytesTransferred > 0 && reported.compareAndSet(false, true)
                ) {
                    retryHandler.post {
                        if (activeSession == session) {
                            emitCurrent(mapOf("type" to "preload_range_reused"))
                        }
                    }
                }
            }

            override fun onTransferEnd(source: DataSource, dataSpec: DataSpec, isNetwork: Boolean) {
                synchronized(positions) { positions.remove(source) }
            }
        }
        return FileDataSource.Factory().setListener(listener)
    }

    fun setFrameExportCancellationListener(listener: (() -> Unit)?) {
        frameExportCancellationListener = listener
    }

    fun prepare(
        context: Context,
        sessionId: String,
        url: String,
        itemId: String,
        title: String,
        subtitle: String?,
        artworkUri: String?,
        reportContext: PlaybackReportContext?,
        headers: Map<String, String>,
        mediaHeaders: Map<String, String>,
        ignoreInvalidCertificates: Boolean,
        mediaProxyRoute: CoveMediaProxyRoute,
        subtitles: List<ExternalSubtitle>,
        subtitlePolicy: NativeSubtitlePlaybackPolicy,
        startPositionMs: Long,
        bufferPreset: String,
        startupBufferSeconds: Int,
        hlsPrefetchEnabled: Boolean,
        videoDecoderPreference: String,
        audioDecoderPreference: String,
        mediaSessionEnabled: Boolean,
        exoLibassEnabled: Boolean,
        streamingCacheSizeBytes: Long,
        clearCacheAfterPlayback: Boolean,
        bufferTimeLimitSeconds: Int,
        bufferByteLimit: Int,
        audioOutputMode: String,
        musicSoundEnabled: Boolean,
        isMusic: Boolean,
        musicBandGains: List<Int>,
        musicBassBoost: Int,
        musicSpatialAudio: Boolean,
        musicChannelMode: String,
        musicBalance: Int,
        musicPreampDb: Int,
        musicSkipSilence: Boolean,
        subtitleDelayMilliseconds: Long,
        offlineCacheKey: String?,
        streamingCacheScopeKey: String?,
        offlineOnly: Boolean,
        initialSpeed: Double,
        initialResizeMode: String,
        initialSeekMode: String,
        initialAudioStreamIndex: Int?,
        initialSubtitleStreamIndex: Int?,
        initialSubtitleDisabled: Boolean,
        isLive: Boolean = false,
        sourceMimeType: String? = null,
    ): ExoPlayer {
        release()
        val hlsSource = isHlsSource(url, sourceMimeType)
        val dashSource = isDashSource(url, sourceMimeType)
        val adaptiveSource = hlsSource || dashSource
        Log.i(
            TAG,
            "prepare session=$sessionId item=$itemId url=${diagnosticUri(Uri.parse(url))} " +
                "startPositionMs=$startPositionMs offlineOnly=$offlineOnly headers=${mediaHeaders.keys.joinToString(",")}",
        )
        val session = PlayerSession(sessionId, ++sessionGeneration)
        this.itemId = itemId
        this.offlineOnly = offlineOnly
        this.reportContext = reportContext
        this.mediaSessionEnabled = mediaSessionEnabled
        this.musicIsMusic = isMusic
        this.musicAudioOutputMode = audioOutputMode
        this.streamingCacheMaximumBytes = streamingCacheSizeBytes.coerceAtLeast(0L)
        this.clearCacheAfterPlayback = clearCacheAfterPlayback
        subtitleTypeface = coveSubtitleTypeface(
            context,
            subtitlePolicy.fallbackFontAsset,
            subtitlePolicy.customFontPath,
        )
        subtitleFallbackFontAsset = subtitlePolicy.fallbackFontAsset
        desiredSpeed = initialSpeed.toFloat().coerceIn(0.25f, 8.0f)
        desiredResizeMode = initialResizeMode
        desiredSeekMode = initialSeekMode
        manualSubtitleOffsetUs = subtitleDelayMilliseconds.coerceIn(-10_000L, 10_000L) * 1000L
        hlsSubtitleOffsetUs = 0L
        thumbnailUrl = url
        thumbnailHeaders = CoveNetworkPolicy.withUserAgent(headers)
        failedSubtitleUris.clear()
        pendingSidecarSelection = null
        pendingSubtitleRestoreId = null
        subtitleConfigurations = subtitles.mapIndexed { index, subtitle ->
            MediaItem.SubtitleConfiguration.Builder(android.net.Uri.parse(subtitle.url))
                .setId("sidecar-$index")
                .setLabel(subtitle.label)
                .setMimeType(
                    subtitle.codec?.let(::subtitleMimeType)
                        ?: subtitleMimeTypeForUrl(subtitle.url),
                )
                .setSelectionFlags(
                    if (subtitle.selectedByDefault) C.SELECTION_FLAG_DEFAULT else 0,
                )
                .build()
        }
        retryAttempts = 0
        decoderRetryAttempts = 0
        retriedReclaimedDecoder = false
        initialTrackSelections.clear()
        videoDecoderName = null
        audioDecoderName = null
        droppedVideoFrames = 0L
        appContext = context.applicationContext
        val upstreamFactory = DefaultDataSource.Factory(
            context,
            PrimaryMediaHeadersDataSourceFactory(
                primaryUrl = url,
                headers = mediaHeaders,
                ignoreInvalidCertificates = ignoreInvalidCertificates,
                mediaProxyRoute = mediaProxyRoute,
                http2Enabled = CoveMediaHttp2.enabled(context),
            ),
        )
        val onlineCache = if (
            offlineCacheKey == null && !isLive && !streamingCacheClearPending.get()
        ) {
            streamingCache.get(context, streamingCacheMaximumBytes)
        } else {
            null
        }
        activeStreamingCache = onlineCache != null
        val previousPreload = completedPreload
        completedPreload = null
        val preloadedRange = previousPreload?.takeIf {
            onlineCache != null && it.cache === onlineCache &&
                !streamingCacheScopeKey.isNullOrBlank() && !adaptiveSource &&
                it.key == streamingCacheKey(streamingCacheScopeKey, url)
        }
        val dataSourceFactory = if (offlineCacheKey != null && offlineCache != null) {
            CacheDataSource.Factory()
                .setCache(offlineCache!!)
                // A completed offline download must never fall through to the
                // network. The cache-only upstream turns a miss into a playback
                // error, while the online path remains cache-first with HTTP
                // as its explicit upstream.
                .setUpstreamDataSourceFactory(
                    if (offlineOnly) OfflineCacheOnlyDataSourceFactory() else upstreamFactory,
                )
                .apply {
                    if (offlineOnly) setFlags(CacheDataSource.FLAG_BLOCK_ON_CACHE)
                }
                .setCacheKeyFactory { offlineCacheKey }
        } else if (onlineCache != null) {
            val factory = CacheDataSource.Factory()
                .setCache(onlineCache)
                .setUpstreamDataSourceFactory(upstreamFactory)
                .setFlags(CacheDataSource.FLAG_IGNORE_CACHE_ON_ERROR)
                .apply {
                    if (preloadedRange != null) {
                        setCacheReadDataSourceFactory(observePreloadedRange(preloadedRange, session))
                    }
                    val path = Uri.parse(url).path.orEmpty()
                    if (!streamingCacheScopeKey.isNullOrBlank() && !adaptiveSource) {
                        setCacheKeyFactory { dataSpec ->
                            if (dataSpec.uri.toString() == url) {
                                streamingCacheKey(streamingCacheScopeKey, url)
                            } else {
                                dataSpec.key ?: dataSpec.uri.toString()
                            }
                        }
                    }
                }
            streamingCache.track(factory) { streamingCacheClearPending.get() }
        } else {
            upstreamFactory
        }
        val subtitleDataSourceFactory = SubtitleSizeLimitDataSourceFactory(
            dataSourceFactory,
            subtitlePolicy.maximumSubtitleBytes,
        )
        val ass = if (exoLibassEnabled) Media3Libass(context, subtitlePolicy) else null
        libass = ass
        val subtitleParserFactory = ass?.subtitleParserFactory ?: CoveSubtitleParserFactory
        val mediaSourceFactory = if (ass != null) {
            DefaultMediaSourceFactory(subtitleDataSourceFactory, ass.extractorsFactory())
        } else {
            DefaultMediaSourceFactory(subtitleDataSourceFactory)
        }.setSubtitleParserFactory(subtitleParserFactory)
        val excludedDecoders = ConcurrentHashMap.newKeySet<String>()
        val defaultRenderers = renderersFactory(
            context,
            videoDecoderPreference,
            audioDecoderPreference,
            excludedDecoders,
        )
        val player = ExoPlayer.Builder(context)
            .setRenderersFactory(ass?.renderersFactory(defaultRenderers) ?: defaultRenderers)
            .setLoadControl(
                loadControlFor(
                    bufferPreset,
                    startupBufferSeconds,
                    hlsPrefetchEnabled && !offlineOnly && hlsSource,
                    bufferTimeLimitSeconds,
                    bufferByteLimit,
                ),
            )
            .setMediaSourceFactory(mediaSourceFactory)
            .setHandleAudioBecomingNoisy(true)
            .build()
        exoPlayer = player
        activeSession = session
        ass?.init(player)
        ass?.setOffsets(manualSubtitleOffsetUs, hlsSubtitleOffsetUs)
        player.setAudioAttributes(AudioAttributes.DEFAULT, true)
        setMusicSoundPreferences(
            musicSoundEnabled,
            musicBandGains,
            musicBassBoost,
            musicSpatialAudio,
            musicChannelMode,
            musicBalance,
            musicPreampDb,
            musicSkipSilence,
        )
        player.trackSelectionParameters = player.trackSelectionParameters
            .buildUpon()
            .setMaxAudioChannelCount(
                if (audioOutputMode == "stereo" ||
                    (isMusic && (musicChannelMode != "stereo" || musicBalance != 0))) 2
                else Int.MAX_VALUE,
            )
            .build()
        setSpeed(desiredSpeed.toDouble())
        setSeekMode(desiredSeekMode)
        player.addListener(object : Player.Listener {
            override fun onAudioSessionIdChanged(audioSessionId: Int) {
                if (isCurrentSession(player, session)) applyMusicSoundPreferences()
            }
            override fun onRenderedFirstFrame() {
                if (!isCurrentSession(player, session)) return
                Log.i(TAG, "first_frame session=${session.id} positionMs=${player.currentPosition}")
                emit(
                    player,
                    session,
                    mapOf(
                        "type" to "firstFrame",
                        "elapsedMs" to (SystemClock.elapsedRealtime() - session.startedAtElapsedMs)
                            .coerceAtLeast(0L),
                    ),
                )
            }

            override fun onPlaybackStateChanged(playbackState: Int) {
                if (!isCurrentSession(player, session)) return
                Log.i(
                    TAG,
                    "state session=${session.id} state=${playbackStateName(playbackState)} " +
                        "positionMs=${player.currentPosition} bufferedMs=${player.bufferedPosition}",
                )
                emitState(player, session, playbackState)
                if (playbackState == Player.STATE_READY) {
                    retryAttempts = 0
                    emitPlaybackInfo(player, session)
                    emitTracks(player, session, player.currentTracks)
                }
            }

            override fun onIsPlayingChanged(isPlaying: Boolean) {
                if (!isCurrentSession(player, session)) return
                emit(player, session, mapOf("type" to "playing", "value" to isPlaying))
            }

            override fun onTracksChanged(tracks: Tracks) {
                if (!isCurrentSession(player, session)) return
                ass?.updateTracks(tracks)
                applyPendingSubtitleRestore(player, tracks)
                pendingSidecarSelection?.let { id ->
                    val group = tracks.groups.firstOrNull { group ->
                        group.type == C.TRACK_TYPE_TEXT && group.length == 1 &&
                            group.getTrackFormat(0).id?.substringAfter(':') == id
                    }
                    if (group != null) {
                        pendingSidecarSelection = null
                        initialTrackSelections += C.TRACK_TYPE_TEXT
                        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                            .addOverride(TrackSelectionOverride(group.mediaTrackGroup, 0))
                            .build()
                    }
                }
                applyInitialTrackSelection(
                    player,
                    C.TRACK_TYPE_AUDIO,
                    initialAudioStreamIndex,
                    reportContext?.audioStreams,
                )
                applyInitialTrackSelection(
                    player,
                    C.TRACK_TYPE_TEXT,
                    initialSubtitleStreamIndex,
                    reportContext?.subtitleStreams,
                    initiallyDisabled = initialSubtitleDisabled,
                )
                emitTracks(player, session, tracks)
            }

            override fun onPlayerError(error: PlaybackException) {
                if (!isCurrentSession(player, session)) return
                val playbackError = classifyError(error)
                Log.e(
                    TAG,
                    "player_error session=${session.id} errorCode=${error.errorCode} " +
                        "category=${playbackError.category} stage=${playbackError.stage} " +
                        "httpStatus=${findHttpResponseCode(error)} causes=${causeTypes(error)}",
                )
                if (playbackError.category == "subtitle" &&
                    recoverFromSubtitleFailure(player, session, error)
                ) return
                if (playbackError.stage == "decoder" &&
                    recoverFromDecoderFailure(context, player, session, error, excludedDecoders)
                ) return
                if (playbackError.retryable && retryAttempts < MAX_NETWORK_RETRIES) {
                    retryAttempts += 1
                    val context = appContext
                    val waitForNetwork = playbackError.category == "network" &&
                        context != null && !hasDefaultNetwork(context)
                    val retryDelayMs = if (waitForNetwork) NETWORK_WAIT_TIMEOUT_MS else RETRY_DELAY_MS
                    emit(
                        player,
                        session,
                        mapOf(
                            "type" to "retrying",
                            "attempt" to retryAttempts,
                            "category" to playbackError.category,
                            "stage" to playbackError.stage,
                            "delayMs" to retryDelayMs,
                            "message" to "${playbackError.message} 正在重试 ($retryAttempts/$MAX_NETWORK_RETRIES)。",
                        ),
                    )
                    if (waitForNetwork && context != null) {
                        waitForNetworkRetry(context, player, session)
                    } else {
                        scheduleRetry(player, session)
                    }
                } else {
                    cancelNetworkRetry()
                    retryTask?.let(retryHandler::removeCallbacks)
                    retryTask = null
                    appContext?.let { PlaybackService.stop(it, player) }
                    emit(
                        player,
                        session,
                        mapOf(
                            "type" to "error",
                            "category" to playbackError.category,
                            "stage" to playbackError.stage,
                            "message" to playbackError.message,
                            "retryable" to playbackError.retryable,
                            "attempts" to retryAttempts,
                        ),
                    )
                }
            }
        })
        fun loadResourceKind(info: LoadEventInfo, data: MediaLoadData): String? {
            val requestedUri = info.dataSpec.uri
            if (requestedUri.toString() == url) return "primary"
            if (subtitleConfigurations.any { it.uri == requestedUri }) return "sidecar_subtitle"
            if (!hlsSource) {
                if (!dashSource) return null
                if (data.dataType == C.DATA_TYPE_MANIFEST) return "dash_manifest"
                val prefix = when (data.dataType) {
                    C.DATA_TYPE_MEDIA_INITIALIZATION -> "dash_init"
                    C.DATA_TYPE_MEDIA -> "dash"
                    else -> return null
                }
                val track = when (data.trackType) {
                    C.TRACK_TYPE_VIDEO -> "video"
                    C.TRACK_TYPE_AUDIO -> "audio"
                    C.TRACK_TYPE_TEXT -> "subtitle"
                    else -> return null
                }
                return "${prefix}_$track"
            }
            return when {
                data.dataType == C.DATA_TYPE_MANIFEST -> "hls_playlist"
                data.dataType == C.DATA_TYPE_MEDIA -> when (data.trackType) {
                    C.TRACK_TYPE_DEFAULT -> "hls_main"
                    C.TRACK_TYPE_VIDEO -> "hls_video"
                    C.TRACK_TYPE_AUDIO -> "hls_audio"
                    C.TRACK_TYPE_TEXT -> "hls_subtitle"
                    else -> null
                }
                data.dataType == C.DATA_TYPE_DRM -> when (data.trackType) {
                    C.TRACK_TYPE_DEFAULT -> "hls_key_main"
                    C.TRACK_TYPE_VIDEO -> "hls_key_video"
                    C.TRACK_TYPE_AUDIO -> "hls_key_audio"
                    C.TRACK_TYPE_TEXT -> "hls_key_subtitle"
                    else -> null
                }
                else -> null
            }
        }
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onLoadStarted(
                eventTime: AnalyticsListener.EventTime,
                loadEventInfo: LoadEventInfo,
                mediaLoadData: MediaLoadData,
                retryCount: Int,
            ) {
                if (!isCurrentSession(player, session) || retryCount == 0) return
                val resourceKind = loadResourceKind(loadEventInfo, mediaLoadData) ?: return
                emit(
                    player,
                    session,
                    mapOf(
                        "type" to "loadRetry",
                        "resourceKind" to resourceKind,
                        "attempt" to retryCount,
                    ),
                )
            }

            override fun onLoadError(
                eventTime: AnalyticsListener.EventTime,
                loadEventInfo: LoadEventInfo,
                mediaLoadData: MediaLoadData,
                error: IOException,
                wasCanceled: Boolean,
            ) {
                if (!isCurrentSession(player, session)) return
                val resourceKind = loadResourceKind(loadEventInfo, mediaLoadData) ?: return
                val isPrimary = resourceKind == "primary"
                val responseCode = findHttpResponseCode(error)
                val category = when (responseCode) {
                    401 -> "authentication"
                    403 -> "forbidden"
                    404, 410 -> if (isPrimary) "stream_expired" else "source_load"
                    429 -> "server_busy"
                    in 500..599 -> if (isPrimary && reportContext?.playMethod == "Transcode") {
                        "transcode"
                    } else {
                        "server_unavailable"
                    }
                    else -> if (hasNetworkCause(error)) "network" else "source_load"
                }
                emit(
                    player,
                    session,
                    mapOf(
                        "type" to "loadError",
                        "category" to category,
                        "resourceKind" to resourceKind,
                        "stage" to if (isPrimary) {
                            if (reportContext?.playMethod == "Transcode") "server-transcode"
                            else "source-open"
                        } else {
                            resourceKind.replace('_', '-')
                        },
                        "responseCode" to responseCode,
                        "loadCanceled" to wasCanceled,
                    ),
                )
            }

            override fun onVideoDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializedTimestampMs: Long,
                initializationDurationMs: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                videoDecoderName = decoderName
                emitPlaybackSnapshot(player, session)
            }

            override fun onAudioDecoderInitialized(
                eventTime: AnalyticsListener.EventTime,
                decoderName: String,
                initializedTimestampMs: Long,
                initializationDurationMs: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                audioDecoderName = decoderName
                emitPlaybackSnapshot(player, session)
            }

            override fun onDroppedVideoFrames(
                eventTime: AnalyticsListener.EventTime,
                droppedFrames: Int,
                elapsedMs: Long,
            ) {
                if (!isCurrentSession(player, session)) return
                droppedVideoFrames += droppedFrames.coerceAtLeast(0).toLong()
                emitPlaybackSnapshot(player, session)
            }
        })
        val mediaItem = MediaItem.Builder()
            .setUri(url)
            .apply {
                sourceMimeType?.trim()?.takeIf { it.isNotEmpty() }?.let { mimeType ->
                    setMimeType(mimeType)
                }
            }
            .setMediaMetadata(
                androidx.media3.common.MediaMetadata.Builder()
                    .setTitle(title)
                    .setSubtitle(subtitle)
                    .setArtworkUri(artworkUri?.let(android.net.Uri::parse))
                    .build(),
            )
            .setSubtitleConfigurations(subtitleConfigurations)
            .build()
        playbackMediaItem = mediaItem
        playbackSourceBuilder = { item ->
            buildPlaybackSource(
                item,
                mediaSourceFactory,
                subtitleDataSourceFactory,
                subtitleParserFactory,
                session.generation,
            )
        }
        player.setMediaSource(playbackSourceBuilder!!.invoke(mediaItem))
        player.prepare()
        Log.i(TAG, "prepare_called session=${session.id}")
        if (startPositionMs > 0) player.seekTo(startPositionMs)
        player.playWhenReady = true
        startPlaybackSnapshots(player, session)
        if (mediaSessionEnabled) {
            appContext?.let { appContext ->
                reportContext?.let { PlaybackService.start(appContext, player, it) }
            }
        }
        return player
    }

    @Suppress("DEPRECATION")
    private fun buildPlaybackSource(
        mediaItem: MediaItem,
        defaultFactory: DefaultMediaSourceFactory,
        dataSourceFactory: DataSource.Factory,
        subtitleParserFactory: SubtitleParser.Factory,
        generation: Long,
    ): MediaSource {
        val contentItem = mediaItem.buildUpon()
            .setSubtitleConfigurations(emptyList())
            .build()
        val uri = checkNotNull(contentItem.localConfiguration).uri
        val contentSource = if (
            isHlsSource(
                uri.toString(),
                contentItem.localConfiguration?.mimeType,
            )
        ) {
            HlsMediaSource.Factory(dataSourceFactory)
                .setSubtitleParserFactory(subtitleParserFactory)
                .setExtractorFactory(
                    HlsTimestampObserver(DefaultHlsExtractorFactory()) { offsetUs ->
                        onHlsSubtitleOffset(generation, offsetUs)
                    },
                )
                .createMediaSource(contentItem)
        } else {
            defaultFactory.createMediaSource(contentItem)
        }
        val embedded = SubtitleOffsetMediaSource(
            contentSource,
            manualSubtitleOffsetUs,
            textTracksOnly = true,
        )
        val sidecars = mediaItem.localConfiguration.orEmptySubtitleConfigurations()
            .filterNot { it.uri in failedSubtitleUris }
            .map { configuration ->
                val format = Format.Builder()
                    .setId(configuration.id)
                    .setSampleMimeType(configuration.mimeType)
                    .setLanguage(configuration.language)
                    .setLabel(configuration.label)
                    .setSelectionFlags(configuration.selectionFlags)
                    .setRoleFlags(configuration.roleFlags)
                    .build()
                // 可解析的外挂字幕必须在提取阶段转换为 cues；新版 TextRenderer 不再默认解码原始文本。
                val source = if (subtitleParserFactory.supportsFormat(format)) {
                    ProgressiveMediaSource.Factory(
                        dataSourceFactory,
                        ExtractorsFactory {
                            arrayOf(SubtitleExtractor(subtitleParserFactory.create(format), format))
                        },
                    ).createMediaSource(MediaItem.fromUri(configuration.uri))
                } else {
                    // 保留不支持格式的轨道信息，由播放器报告其支持状态。
                    SingleSampleMediaSource.Factory(dataSourceFactory)
                        .setTreatLoadErrorsAsEndOfStream(false)
                        .createMediaSource(configuration, C.TIME_UNSET)
                }
                SubtitleOffsetMediaSource(
                    source,
                    hlsSubtitleOffsetUs + manualSubtitleOffsetUs,
                    textTracksOnly = false,
                    subtitleUri = configuration.uri,
                )
            }
        embeddedSubtitleOffsetSource = embedded
        sidecarSubtitleOffsetSources = sidecars
        return if (sidecars.isEmpty()) {
            embedded
        } else {
            MergingMediaSource(embedded, *sidecars.toTypedArray())
        }
    }

    private fun MediaItem.LocalConfiguration?.orEmptySubtitleConfigurations():
        List<MediaItem.SubtitleConfiguration> = this?.subtitleConfigurations ?: emptyList()

    private fun onHlsSubtitleOffset(generation: Long, offsetUs: Long) {
        retryHandler.post {
            if (activeSession?.generation != generation || offsetUs == hlsSubtitleOffsetUs) return@post
            hlsSubtitleOffsetUs = offsetUs
            applySubtitleOffsets()
        }
    }

    private fun setSubtitleDelay(delayMilliseconds: Long) {
        val offsetUs = delayMilliseconds.coerceIn(-10_000L, 10_000L) * 1000L
        if (manualSubtitleOffsetUs == offsetUs) return
        manualSubtitleOffsetUs = offsetUs
        applySubtitleOffsets()
    }

    private fun applySubtitleOffsets() {
        libass?.setOffsets(manualSubtitleOffsetUs, hlsSubtitleOffsetUs)
        val embedded = embeddedSubtitleOffsetSource
        val sidecars = sidecarSubtitleOffsetSources
        val embeddedOffsetUs = manualSubtitleOffsetUs
        val sidecarOffsetUs = hlsSubtitleOffsetUs + manualSubtitleOffsetUs
        val player = exoPlayer ?: return
        val parameters = player.trackSelectionParameters
        Handler(player.playbackLooper).post {
            embedded?.updateOffsetUs(embeddedOffsetUs)
            sidecars.forEach { it.updateOffsetUs(sidecarOffsetUs) }
            retryHandler.post {
                if (exoPlayer !== player ||
                    parameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT)
                ) {
                    return@post
                }
                player.trackSelectionParameters = parameters.buildUpon()
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                    .build()
                player.trackSelectionParameters = parameters
            }
        }
    }

    private fun renderersFactory(
        context: Context,
        videoDecoderPreference: String,
        audioDecoderPreference: String,
        excludedDecoders: Set<String>,
    ): DefaultRenderersFactory {
        val selector = MediaCodecSelector { mimeType, requiresSecureDecoder, requiresTunnelingDecoder ->
            val candidates = MediaCodecSelector.DEFAULT.getDecoderInfos(
                mimeType,
                requiresSecureDecoder,
                requiresTunnelingDecoder,
            ).filterNot { it.name in excludedDecoders }
            val decoderPreference =
                if (mimeType.startsWith("audio/", ignoreCase = true)) {
                    audioDecoderPreference
                } else {
                    videoDecoderPreference
                }
            when (decoderPreference) {
                "preferHardware" -> candidates.sortedByDescending { it.hardwareAccelerated }
                "preferSoftware" -> candidates.sortedBy { it.hardwareAccelerated }
                else -> candidates
            }
        }
        return Media3FfmpegRenderersFactory(context, audioDecoderPreference)
            .setMediaCodecSelector(selector)
            .setEnableDecoderFallback(true)
    }

    private fun loadControlFor(
        preset: String,
        startupBufferSeconds: Int,
        hlsPrefetch: Boolean,
        bufferTimeLimitSeconds: Int,
        bufferByteLimit: Int,
    ): DefaultLoadControl {
        val (minBufferMs, maxBufferMs, bufferForPlaybackMs, bufferForPlaybackAfterRebufferMs) = when (preset) {
            "dataSaver" -> intArrayOf(5_000, 15_000, 750, 1_500)
            "lessStalls" -> intArrayOf(30_000, 90_000, 2_500, 5_000)
            else -> intArrayOf(15_000, 50_000, 1_500, 3_000)
        }
        val explicitMaximumMs = (bufferTimeLimitSeconds.coerceIn(15, 90) * 1_000)
        val requestedStartupMs = startupBufferSeconds.coerceIn(0, 15) * 1_000
        val boundedMinimumMs = minOf(
            maxOf(minBufferMs, requestedStartupMs, if (hlsPrefetch) 30_000 else 0),
            explicitMaximumMs,
        )
        return DefaultLoadControl.Builder()
            .setBufferDurationsMs(
                boundedMinimumMs,
                explicitMaximumMs,
                if (requestedStartupMs == 0) bufferForPlaybackMs else requestedStartupMs,
                bufferForPlaybackAfterRebufferMs,
            )
            .setTargetBufferBytes(bufferByteLimit.coerceIn(16 * 1024 * 1024, 128 * 1024 * 1024))
            .setPrioritizeTimeOverSizeThresholdsForStreaming(hlsPrefetch)
            .setBackBuffer(minOf(explicitMaximumMs, MAX_BACK_BUFFER_MS), true)
            .build()
    }

    fun play() {
        val player = exoPlayer ?: return
        if (player.playerError != null) {
            retry()
        } else {
            player.play()
        }
    }
    fun pause() = exoPlayer?.pause()
    fun seekBy(offsetMs: Long) {
        val player = exoPlayer ?: return
        val duration = player.duration.takeIf { it != C.TIME_UNSET } ?: Long.MAX_VALUE
        val position = (player.currentPosition + offsetMs).coerceIn(0, duration)
        val wasPlaying = player.isPlaying
        player.seekTo(position)
        if (wasPlaying) player.play()
        emitCurrent(mapOf("type" to "position", "value" to position))
    }

    fun seekTo(positionMs: Long) {
        val player = exoPlayer ?: return
        val duration = player.duration.takeIf { it != C.TIME_UNSET } ?: Long.MAX_VALUE
        val position = positionMs.coerceIn(0, duration)
        val wasPlaying = player.isPlaying
        player.seekTo(position)
        if (wasPlaying) player.play()
        emitCurrent(mapOf("type" to "position", "value" to position))
    }
    fun thumbnail(positionMs: Long, result: MethodChannel.Result) {
        val url = thumbnailUrl
        if (offlineOnly || url.isNullOrBlank()) {
            result.success(null)
            return
        }
        val headers = thumbnailHeaders
        val session = thumbnailSession
        val key = (positionMs / 1000).toInt()
        thumbnailCache.get(key)?.let {
            result.success(it)
            return
        }
        synchronized(thumbnailRequests) {
            thumbnailRequests[key]?.add(result)?.let { return }
            thumbnailRequests[key] = mutableListOf(result)
        }
        thumbnailExecutor.execute {
            val bytes = runCatching {
                decodeFrame(url, headers, positionMs)?.toPreviewBytes()
            }.getOrNull()
            snapshotHandler.post {
                if (session != thumbnailSession) return@post
                if (bytes != null) thumbnailCache.put(key, bytes)
                val requests = synchronized(thumbnailRequests) {
                    thumbnailRequests.remove(key).orEmpty()
                }
                requests.forEach { it.success(bytes) }
            }
        }
    }

    fun exportFrame(positionMs: Long, callback: (DecodedFrameExport) -> Unit) {
        val url = thumbnailUrl
        if (offlineOnly || url.isNullOrBlank() || exoPlayer == null) {
            callback(DecodedFrameExport(FrameExportStatus.UNSUPPORTED))
            return
        }
        val headers = thumbnailHeaders
        val session = thumbnailSession
        captureDisplayedFrame { displayedFrame ->
            if (session != thumbnailSession) {
                displayedFrame?.recycle()
                callback(DecodedFrameExport(FrameExportStatus.UNSUPPORTED))
            } else if (displayedFrame != null) {
                callback(DecodedFrameExport(FrameExportStatus.READY, displayedFrame))
            } else {
                decodeExportFrame(url, headers, positionMs, session, callback)
            }
        }
    }

    private fun captureDisplayedFrame(callback: (Bitmap?) -> Unit) {
        when (val surface = playerView?.videoSurfaceView) {
            is TextureView -> {
                callback(surface.bitmap)
            }
            is SurfaceView -> {
                if (surface.width <= 0 || surface.height <= 0 || !surface.holder.surface.isValid) {
                    callback(null)
                    return
                }
                val bitmap = Bitmap.createBitmap(surface.width, surface.height, Bitmap.Config.ARGB_8888)
                PixelCopy.request(surface, bitmap, { result ->
                    if (result == PixelCopy.SUCCESS) {
                        callback(bitmap)
                    } else {
                        bitmap.recycle()
                        callback(null)
                    }
                }, snapshotHandler)
            }
            else -> callback(null)
        }
    }

    private fun decodeExportFrame(
        url: String,
        headers: Map<String, String>,
        positionMs: Long,
        session: Long,
        callback: (DecodedFrameExport) -> Unit,
    ) {
        thumbnailExecutor.execute {
            val frame = runCatching {
                decodeFrame(url, headers, positionMs)
            }.getOrNull()
            snapshotHandler.post {
                if (session != thumbnailSession) {
                    frame?.recycle()
                    callback(DecodedFrameExport(FrameExportStatus.UNSUPPORTED))
                } else if (frame == null) {
                    callback(DecodedFrameExport(FrameExportStatus.FAILED))
                } else {
                    callback(DecodedFrameExport(FrameExportStatus.READY, frame))
                }
            }
        }
    }

    private fun decodeFrame(
        url: String,
        headers: Map<String, String>,
        positionMs: Long,
    ): Bitmap? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(
                url,
                HashMap(CoveNetworkPolicy.withUserAgent(headers)),
            )
            retriever.getFrameAtTime(
                positionMs * 1000,
                MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
            )
        } finally {
            retriever.release()
        }
    }

    private fun Bitmap.toPreviewBytes(): ByteArray {
        val scaled = if (width > 320) {
            Bitmap.createScaledBitmap(this, 320, (height * 320 / width).coerceAtLeast(1), true)
        } else {
            this
        }
        return ByteArrayOutputStream().use { output ->
            scaled.compress(Bitmap.CompressFormat.JPEG, 75, output)
            if (scaled !== this) scaled.recycle()
            output.toByteArray()
        }.also { recycle() }
    }

    fun emitEngineFallback(sessionId: String) {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        if (session.id != sessionId) return
        emit(player, session, mapOf("type" to "engineFallback"))
    }

    fun position(): Long = exoPlayer?.currentPosition ?: 0
    fun duration(): Long = (exoPlayer?.duration ?: 0).coerceAtLeast(0)
    fun retry() {
        cancelNetworkRetry()
        retryTask?.let(retryHandler::removeCallbacks)
        retryTask = null
        retryAttempts = 0
        val player = exoPlayer ?: return
        if (mediaSessionEnabled) {
            appContext?.let { context ->
                reportContext?.let { PlaybackService.start(context, player, it) }
            }
        }
        player.prepare()
        player.play()
    }

    fun recoverAfterResume() {
        resumeRecoveryTask?.let(retryHandler::removeCallbacks)
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        val task = object : Runnable {
            override fun run() {
                if (!isCurrentSession(player, session) || resumeRecoveryTask !== this) return
                resumeRecoveryTask = null
                val bufferedAheadMs = player.bufferedPosition - player.currentPosition
                if (player.playbackState != Player.STATE_BUFFERING ||
                    !player.playWhenReady ||
                    player.isCurrentMediaItemLive ||
                    player.playerError != null ||
                    bufferedAheadMs < RESUME_RECOVERY_MIN_BUFFER_MS
                ) return
                val positionMs = player.currentPosition
                Log.w(
                    TAG,
                    "resume_wedge_recovery session=${session.id} positionMs=$positionMs " +
                        "bufferedAheadMs=$bufferedAheadMs",
                )
                emit(
                    player,
                    session,
                    mapOf("type" to "retrying", "category" to "resume_stall"),
                )
                player.prepare()
                if (positionMs > 0) player.seekTo(positionMs)
                player.playWhenReady = true
            }
        }
        resumeRecoveryTask = task
        retryHandler.postDelayed(task, RESUME_RECOVERY_DELAY_MS)
    }

    fun setSpeed(speed: Double) {
        desiredSpeed = speed.toFloat().coerceIn(0.25f, 8.0f)
        exoPlayer?.playbackParameters = PlaybackParameters(desiredSpeed)
    }

    fun setSeekMode(mode: String) {
        desiredSeekMode = mode
        exoPlayer?.setSeekParameters(
            if (desiredSeekMode == "fast") {
                SeekParameters.CLOSEST_SYNC
            } else {
                SeekParameters.EXACT
            },
        )
    }

    fun setResizeMode(mode: String) {
        desiredResizeMode = mode
        playerView?.resizeMode = resizeModeFor(desiredResizeMode)
    }

    fun setSubtitleStyle(
        scale: Float,
        bold: Boolean,
        bottomPadding: Float,
        topPadding: Float,
        backgroundColor: Int,
        backgroundOpacity: Float,
        delayMilliseconds: Long,
        color: Int,
        opacity: Float,
        outlineSize: Float,
        shadowOffset: Float,
        fontPath: String?,
    ) {
        setSubtitleDelay(delayMilliseconds)
        libass?.setFontScale(scale.coerceIn(.5f, 2f))
        libass?.setCustomFontPath(fontPath)
        appContext?.let { context ->
            subtitleTypeface = coveSubtitleTypeface(
                context,
                subtitleFallbackFontAsset,
                fontPath,
            )
        }
        playerView?.subtitleView?.apply {
            applyCoveSubtitleStyle(
                scale,
                bold,
                bottomPadding,
                topPadding,
                backgroundColor,
                backgroundOpacity,
                color,
                opacity,
                outlineSize,
                shadowOffset,
                subtitleTypeface,
            )
        }
    }

    private fun applyPendingSubtitleRestore(player: ExoPlayer, tracks: Tracks) {
        val id = pendingSubtitleRestoreId ?: return
        val matches = tracks.groups.flatMap { group ->
            if (group.type != C.TRACK_TYPE_TEXT) emptyList()
            else (0 until group.length).mapNotNull { index ->
                if (group.isTrackSupported(index) &&
                    group.getTrackFormat(index).id?.substringAfter(':') == id) {
                    group to index
                } else null
            }
        }
        if (matches.size != 1) return
        val (group, index) = matches.single()
        pendingSubtitleRestoreId = null
        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
            .clearOverridesOfType(C.TRACK_TYPE_TEXT)
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
            .addOverride(TrackSelectionOverride(group.mediaTrackGroup, index))
            .build()
    }

    fun cancelPendingSubtitleSelection(
        expectedSessionId: String?, restoreTrackId: String?, restore: Boolean,
    ): Boolean {
        if (expectedSessionId == null || activeSession?.id != expectedSessionId) return false
        val generation = ++subtitleRestoreGeneration
        pendingSidecarSelection = null
        pendingSubtitleRestoreId = if (restore) restoreTrackId else null
        if (restore) {
            val player = exoPlayer ?: return false
            initialTrackSelections += C.TRACK_TYPE_TEXT
            player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .build()
            applyPendingSubtitleRestore(player, player.currentTracks)
            if (restoreTrackId != null && pendingSubtitleRestoreId == restoreTrackId) {
                val session = activeSession
                retryHandler.postDelayed({
                    if (activeSession == session && subtitleRestoreGeneration == generation &&
                        pendingSubtitleRestoreId == restoreTrackId) {
                        pendingSubtitleRestoreId = null
                        emitCurrent(mapOf("type" to "subtitleRestoreError"))
                    }
                }, 5_000L)
            }
        }
        return true
    }

    fun addSubtitle(
        url: String,
        label: String,
        codec: String?,
        selectedByDefault: Boolean,
        automatic: Boolean = false,
    ): Boolean {
        val player = exoPlayer ?: return false
        val current = playbackMediaItem ?: player.currentMediaItem ?: return false
        val sourceBuilder = playbackSourceBuilder ?: return false
        if (url.isBlank()) return false
        val uri = Uri.parse(url)
        val existing = subtitleConfigurations.firstOrNull { it.uri == uri }
        if (existing != null && !failedSubtitleUris.remove(uri)) {
            if (selectedByDefault) {
                val id = existing.id ?: return false
                val group = player.currentTracks.groups.firstOrNull { trackGroup ->
                    trackGroup.type == C.TRACK_TYPE_TEXT && trackGroup.length == 1 &&
                        trackGroup.getTrackFormat(0).id?.substringAfter(':') == id
                } ?: return false
                pendingSidecarSelection = null
                initialTrackSelections += C.TRACK_TYPE_TEXT
                player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                    .addOverride(TrackSelectionOverride(group.mediaTrackGroup, 0))
                    .build()
                emitCurrentTracks()
            }
            return true
        }
        val subtitle = (existing?.buildUpon() ?: MediaItem.SubtitleConfiguration.Builder(uri)
            .setId("sidecar-${subtitleConfigurations.size}")
            .setLabel(label.ifBlank { "外挂字幕" })
            .setMimeType(codec?.let(::subtitleMimeType) ?: subtitleMimeTypeForUrl(url)))
            .setSelectionFlags(if (selectedByDefault && !automatic) C.SELECTION_FLAG_DEFAULT else 0)
            .build()
        val positionMs = player.currentPosition
        val playWhenReady = player.playWhenReady
        val updatedConfigurations = if (existing == null) {
            subtitleConfigurations + subtitle
        } else {
            subtitleConfigurations.map { if (it.uri == uri) subtitle else it }
        }
        subtitleConfigurations = updatedConfigurations
        val updated = current.buildUpon()
            .setSubtitleConfigurations(updatedConfigurations)
            .build()
        playbackMediaItem = updated
        if (selectedByDefault) {
            initialTrackSelections += C.TRACK_TYPE_TEXT
            pendingSidecarSelection = subtitle.id
            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                .build()
        }
        player.setMediaSource(sourceBuilder(updated), positionMs)
        player.prepare()
        player.playWhenReady = playWhenReady
        return true
    }

    private fun resizeModeFor(mode: String): Int = when (mode) {
            "fill" -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
            "original" -> AspectRatioFrameLayout.RESIZE_MODE_FIXED_WIDTH
            "stretch" -> AspectRatioFrameLayout.RESIZE_MODE_FILL
            else -> AspectRatioFrameLayout.RESIZE_MODE_FIT
    }

    fun selectTrack(type: String, groupIndex: Int, trackIndex: Int, trackId: String? = null): Boolean {
        val trackType = when (type) {
            "audio" -> C.TRACK_TYPE_AUDIO
            "subtitle" -> C.TRACK_TYPE_TEXT
            else -> return false
        }
        val player = exoPlayer ?: return false
        val parameters = player.trackSelectionParameters
        val builder = parameters.buildUpon().clearOverridesOfType(trackType)
        if (groupIndex >= 0 && trackIndex >= 0) {
            val selection = if (trackType == C.TRACK_TYPE_TEXT && trackId != null) {
                val matches = player.currentTracks.groups.flatMap { group ->
                    if (group.type != trackType) emptyList()
                    else (0 until group.length).mapNotNull { index ->
                        if (group.isTrackSupported(index) &&
                            group.getTrackFormat(index).id?.substringAfter(':') == trackId) {
                            group to index
                        } else null
                    }
                }
                if (matches.size != 1) return false
                matches.single()
            } else {
                val group = player.currentTracks.groups.getOrNull(groupIndex) ?: return false
                if (group.type != trackType || trackIndex >= group.length ||
                    !group.isTrackSupported(trackIndex)) return false
                group to trackIndex
            }
            builder
                .setTrackTypeDisabled(trackType, false)
                .addOverride(TrackSelectionOverride(selection.first.mediaTrackGroup, selection.second))
        } else {
            if (groupIndex != -1 || trackIndex != -1) return false
            builder.setTrackTypeDisabled(trackType, true)
        }
        if (trackType == C.TRACK_TYPE_TEXT) {
            pendingSidecarSelection = null
            pendingSubtitleRestoreId = null
        }
        initialTrackSelections += trackType
        player.trackSelectionParameters = builder.build()
        emitCurrentTracks()
        return true
    }

    private val initialTrackSelections = mutableSetOf<Int>()

    private fun applyInitialTrackSelection(
        player: ExoPlayer,
        trackType: Int,
        requestedStreamIndex: Int?,
        streams: List<ReportableMediaStream>?,
        initiallyDisabled: Boolean = false,
    ) {
        if (initialTrackSelections.contains(trackType)) return
        if (initiallyDisabled) {
            initialTrackSelections += trackType
            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .clearOverridesOfType(trackType)
                .setTrackTypeDisabled(trackType, true)
                .build()
            return
        }
        val groups = player.currentTracks.groups
            .filter {
                it.type == trackType && it.length > 0 &&
                    (trackType != C.TRACK_TYPE_TEXT || it.isSupported &&
                        player.trackSelectionParameters.overrides[it.mediaTrackGroup]?.trackIndices?.isEmpty() != true)
            }
        if (groups.isEmpty()) return
        if (requestedStreamIndex == null) {
            if (trackType != C.TRACK_TYPE_TEXT) return
            initialTrackSelections += trackType
            if (groups.any { it.isSelected }) return
            player.trackSelectionParameters = player.trackSelectionParameters
                .buildUpon()
                .clearOverridesOfType(trackType)
                .setTrackTypeDisabled(trackType, false)
                .addOverride(TrackSelectionOverride(groups.first().mediaTrackGroup, 0))
                .build()
            return
        }
        val requested = streams?.firstOrNull { it.index == requestedStreamIndex } ?: return
        val match = groups.asSequence()
            .flatMap { group ->
                (0 until group.length).asSequence().map { index ->
                    Triple(group, index, group.getTrackFormat(index))
                }
            }
            .firstOrNull { (_, _, format) ->
                requested.label?.equals(format.label, ignoreCase = true) == true
            }
            ?: groups.asSequence()
                .flatMap { group ->
                    (0 until group.length).asSequence().map { index ->
                        Triple(group, index, group.getTrackFormat(index))
                    }
                }
                .firstOrNull { (_, _, format) ->
                    requested.language?.equals(format.language, ignoreCase = true) == true
                }
            ?: return
        initialTrackSelections += trackType
        val parameters = player.trackSelectionParameters
        player.trackSelectionParameters = parameters.buildUpon()
            .clearOverridesOfType(trackType)
            .setTrackTypeDisabled(trackType, false)
            .addOverride(TrackSelectionOverride(match.first.mediaTrackGroup, match.second))
            .build()
    }

    fun attachView(view: PlayerView, subtitleScale: Float) {
        playerView = view
        view.resizeMode = resizeModeFor(desiredResizeMode)
        libass?.attach(view, subtitleScale.coerceIn(.5f, 2f))
    }

    fun detachView(view: PlayerView) {
        if (playerView === view) {
            libass?.detach()
            playerView = null
        }
    }

    fun release(expectedItemId: String? = null, expectedSessionId: String? = null) {
        if (expectedItemId != null && expectedItemId != itemId) return
        if (expectedSessionId != null && expectedSessionId != activeSession?.id) {
            cancelPreload(expectedSessionId)
            return
        }
        cancelPreload()
        frameExportCancellationListener?.invoke()
        thumbnailSession += 1
        activeSession = null
        cancelNetworkRetry()
        retryTask?.let(retryHandler::removeCallbacks)
        retryTask = null
        resumeRecoveryTask?.let(retryHandler::removeCallbacks)
        resumeRecoveryTask = null
        snapshotTask?.let(snapshotHandler::removeCallbacks)
        snapshotTask = null
        retryAttempts = 0
        videoDecoderName = null
        audioDecoderName = null
        droppedVideoFrames = 0L
        val player = exoPlayer
        val shouldClearStreamingCache =
            clearCacheAfterPlayback && player?.playbackState == Player.STATE_ENDED
        appContext?.let { PlaybackService.stop(it, player) }
        libass?.detach()
        playerView?.player = null
        player?.release()
        libass?.release()
        libass = null
        releaseMusicSoundEffects()
        musicIsMusic = false
        exoPlayer = null
        activeStreamingCache = false
        thumbnailCache.evictAll()
        val pendingThumbnails = synchronized(thumbnailRequests) {
            thumbnailRequests.values.flatten().also { thumbnailRequests.clear() }
        }
        pendingThumbnails.forEach { it.success(null) }
        thumbnailUrl = null
        thumbnailHeaders = emptyMap()
        subtitleConfigurations = emptyList()
        failedSubtitleUris.clear()
        pendingSidecarSelection = null
        pendingSubtitleRestoreId = null
        playbackMediaItem = null
        playbackSourceBuilder = null
        embeddedSubtitleOffsetSource = null
        sidecarSubtitleOffsetSources = emptyList()
        manualSubtitleOffsetUs = 0L
        hlsSubtitleOffsetUs = 0L
        offlineOnly = false
        clearCacheAfterPlayback = false
        val cacheContext = appContext
        if (shouldClearStreamingCache && cacheContext != null &&
            streamingCacheClearPending.compareAndSet(false, true)
        ) {
            streamingCache.invalidateSources()
            scheduleStreamingCacheClear(cacheContext) { error ->
                if (error != null) {
                    Log.w(TAG, "Could not clear streaming cache after playback", error)
                }
            }
        }
        playerView = null
        appContext = null
        itemId = null
        reportContext = null
        subtitleTypeface = null
    }

    override fun onListen(arguments: Any?, eventSink: EventChannel.EventSink?) {
        events = eventSink
        if (musicSoundUnavailable) emitCurrent(mapOf("type" to "musicSoundError"))
        emitCurrent(mapOf("type" to "pip", "active" to pictureInPicture))
        emitPlaybackSnapshot()
        emitCurrentTracks()
    }

    fun emitPictureInPictureState(active: Boolean) {
        pictureInPicture = active
        emitCurrent(mapOf("type" to "pip", "active" to active))
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }

    private fun emitPlaybackSnapshot() {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        emitPlaybackSnapshot(player, session)
    }

    private fun emitCurrentTracks() {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        emitTracks(player, session, player.currentTracks)
    }

    private fun startPlaybackSnapshots(player: ExoPlayer, session: PlayerSession) {
        val task = object : Runnable {
            override fun run() {
                if (!isCurrentSession(player, session)) {
                    if (snapshotTask === this) snapshotTask = null
                    return
                }
                emitPlaybackSnapshot(player, session)
                snapshotHandler.postDelayed(this, PLAYBACK_SNAPSHOT_INTERVAL_MS)
            }
        }
        snapshotTask = task
        snapshotHandler.post(task)
    }

    private fun hasDefaultNetwork(context: Context): Boolean {
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        return manager.activeNetwork != null
    }

    private fun waitForNetworkRetry(
        context: Context,
        player: ExoPlayer,
        session: PlayerSession,
    ) {
        cancelNetworkRetry()
        val manager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val callback = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (networkRetryCallback !== this || !isCurrentSession(player, session)) return
                cancelNetworkRetry()
                scheduleRetry(player, session, delayMs = 0)
            }
        }
        networkRetryManager = manager
        networkRetryCallback = callback
        manager.registerDefaultNetworkCallback(callback, retryHandler)
        // 局域网服务器不要求公网验证；未收到网络恢复通知时仍按原有次数重试。
        scheduleRetry(player, session, delayMs = NETWORK_WAIT_TIMEOUT_MS)
    }

    private fun cancelNetworkRetry() {
        val manager = networkRetryManager
        val callback = networkRetryCallback
        networkRetryManager = null
        networkRetryCallback = null
        if (manager != null && callback != null) {
            runCatching { manager.unregisterNetworkCallback(callback) }
        }
    }

    private fun scheduleRetry(
        player: ExoPlayer,
        session: PlayerSession,
        delayMs: Long = RETRY_DELAY_MS,
    ) {
        retryTask?.let(retryHandler::removeCallbacks)
        val task = object : Runnable {
            override fun run() {
                if (!isCurrentSession(player, session) || retryTask !== this) return
                retryTask = null
                cancelNetworkRetry()
                player.prepare()
            }
        }
        retryTask = task
        retryHandler.postDelayed(task, delayMs)
    }

    private fun emitPlaybackSnapshot(player: ExoPlayer, session: PlayerSession) {
        val duration = player.duration.takeIf { it != C.TIME_UNSET }?.coerceAtLeast(0) ?: 0
        val videoFormat = player.videoFormat
        val audioFormat = player.audioFormat
        emit(
            player,
            session,
            mapOf(
                "type" to "snapshot",
                "positionMs" to player.currentPosition,
                "durationMs" to duration,
                "bufferedPositionMs" to player.bufferedPosition,
                "canSeek" to canSeek(player),
                "isPlaying" to player.isPlaying,
                "isBuffering" to (player.playbackState == Player.STATE_BUFFERING),
                "videoCodec" to codecLabel(videoFormat),
                "audioCodec" to codecLabel(audioFormat),
                "videoWidth" to videoFormat?.width?.takeIf { it > 0 },
                "videoHeight" to videoFormat?.height?.takeIf { it > 0 },
                "videoBitrate" to videoFormat?.bitrate?.takeIf { it > 0 },
                "videoHdrFormat" to hdrFormatLabel(videoFormat),
                "videoColorSpace" to colorSpaceLabel(videoFormat),
                "videoColorRange" to colorRangeLabel(videoFormat),
                "videoColorTransfer" to colorTransferLabel(videoFormat),
                "videoFrameRate" to videoFormat?.frameRate?.takeIf { it > 0f }?.toDouble(),
                "videoDecoder" to videoDecoderName,
                "audioDecoder" to audioDecoderName,
                "droppedFrames" to droppedVideoFrames,
                "audioSampleRate" to audioFormat?.sampleRate?.takeIf { it > 0 },
                "audioChannels" to audioFormat?.channelCount?.takeIf { it > 0 },
                "audioBitrate" to audioFormat?.bitrate?.takeIf { it > 0 },
            ),
        )
    }

    private fun codecLabel(format: Format?): String? {
        val values = listOfNotNull(
            format?.codecs?.takeIf { it.isNotBlank() },
            format?.sampleMimeType?.takeIf { it.isNotBlank() },
        )
        return values.joinToString(" / ").takeIf { it.isNotEmpty() }
    }

    private fun hdrFormatLabel(format: Format?): String? {
        if (format == null) return null
        if (format.sampleMimeType == MimeTypes.VIDEO_DOLBY_VISION ||
            MimeTypes.isDolbyVisionCodec(format.codecs, null)
        ) {
            return "Dolby Vision"
        }
        val colorInfo = format.colorInfo ?: return null
        return when (colorInfo.colorTransfer) {
            C.COLOR_TRANSFER_ST2084 -> "PQ"
            C.COLOR_TRANSFER_HLG -> "HLG"
            C.COLOR_TRANSFER_SDR -> "SDR"
            else -> null
        }
    }

    private fun colorSpaceLabel(format: Format?): String? {
        return when (format?.colorInfo?.colorSpace) {
            C.COLOR_SPACE_BT601 -> "BT.601"
            C.COLOR_SPACE_BT709 -> "BT.709"
            C.COLOR_SPACE_BT2020 -> "BT.2020"
            else -> null
        }
    }

    private fun colorRangeLabel(format: Format?): String? {
        return when (format?.colorInfo?.colorRange) {
            C.COLOR_RANGE_FULL -> "Full"
            C.COLOR_RANGE_LIMITED -> "Limited"
            else -> null
        }
    }

    private fun colorTransferLabel(format: Format?): String? {
        return when (format?.colorInfo?.colorTransfer) {
            C.COLOR_TRANSFER_SDR -> "SDR"
            C.COLOR_TRANSFER_ST2084 -> "PQ"
            C.COLOR_TRANSFER_HLG -> "HLG"
            else -> null
        }
    }

    private fun emitPlaybackInfo(player: ExoPlayer, session: PlayerSession) {
        val duration = player.duration.takeIf { it != C.TIME_UNSET }?.coerceAtLeast(0) ?: 0
        emit(
            player,
            session,
            mapOf(
                "type" to "playbackInfo",
                "durationMs" to duration,
                "positionMs" to player.currentPosition,
                "canSeek" to canSeek(player),
            ),
        )
    }

    private fun emitState(player: ExoPlayer, session: PlayerSession, state: Int) {
        val value = when (state) {
            Player.STATE_READY -> "ready"
            Player.STATE_ENDED -> "completed"
            Player.STATE_BUFFERING -> "buffering"
            else -> "idle"
        }
        emit(player, session, mapOf("type" to "state", "value" to value))
    }

    private fun canSeek(player: ExoPlayer): Boolean {
        if (player.isCurrentMediaItemSeekable) return true
        val duration = player.duration
        return duration != C.TIME_UNSET && duration > 0 && !player.isCurrentMediaItemDynamic
    }

    private fun emitTracks(player: ExoPlayer, session: PlayerSession, tracks: Tracks) {
        val audio = mutableListOf<Map<String, Any?>>()
        val subtitles = mutableListOf<Map<String, Any?>>()
        tracks.groups.forEachIndexed { groupIndex, group ->
            val destination = when (group.type) {
                C.TRACK_TYPE_AUDIO -> audio
                C.TRACK_TYPE_TEXT -> subtitles
                else -> return@forEachIndexed
            }
            for (trackIndex in 0 until group.length) {
                val format = group.getTrackFormat(trackIndex)
                destination += mapOf(
                    "groupIndex" to groupIndex,
                    "trackIndex" to trackIndex,
                    "id" to format.id?.substringAfter(':'),
                    "label" to (format.label ?: format.language ?: "轨道 ${trackIndex + 1}"),
                    "language" to format.language,
                    "selected" to group.isTrackSelected(trackIndex),
                )
            }
        }
        emit(
            player,
            session,
            mapOf("type" to "tracks", "audio" to audio, "subtitles" to subtitles),
        )
    }

    private fun emitCurrent(event: Map<String, Any?>) {
        val player = exoPlayer ?: return
        val session = activeSession ?: return
        emit(player, session, event)
    }

    private fun emit(player: ExoPlayer, session: PlayerSession, event: Map<String, Any?>) {
        if (!isCurrentSession(player, session)) return
        events?.success(event + ("sessionId" to session.id))
    }

    private fun isCurrentSession(player: ExoPlayer, session: PlayerSession): Boolean =
        exoPlayer === player && activeSession == session

    private data class PlayerSession(
        val id: String,
        val generation: Long,
        val startedAtElapsedMs: Long = SystemClock.elapsedRealtime(),
    )

    private fun classifyError(error: PlaybackException): PlayerError {
        if (hasSubtitleCause(error)) {
            return PlayerError(
                "subtitle",
                "subtitle",
                "字幕加载失败，请关闭当前字幕或选择其他字幕。",
                false,
            )
        }
        val responseCode = findHttpResponseCode(error)
        val sourceStage = if (reportContext?.playMethod == "Transcode") {
            "server-transcode"
        } else {
            "source-open"
        }
        return when (responseCode) {
            401 -> PlayerError("authentication", "source-open", "播放被服务器拒绝：登录凭据已失效，请重新登录。", false)
            403 -> PlayerError("forbidden", "source-open", "播放被服务器拒绝：当前账户没有此媒体的访问权限。", false)
            404, 410 -> PlayerError("stream_expired", sourceStage, "播放地址已失效，正在重新协商。", false)
            429 -> PlayerError("server_busy", sourceStage, "服务器请求过于频繁。", true)
            in 500..599 -> if (reportContext?.playMethod == "Transcode") {
                PlayerError("transcode", "server-transcode", "服务器转码失败，请调整字幕或播放质量后重试。", true)
            } else {
                PlayerError("server_unavailable", "source-open", "服务器暂时不可用。", true)
            }
            else -> when {
                hasNetworkCause(error) -> PlayerError("network", sourceStage, "网络连接中断，无法继续播放。", true)
                error.errorCode == PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED ->
                    PlayerError("decoder_resources_reclaimed", "decoder", "系统回收了解码资源，请稍后重试。", false)
                error.errorCode == PlaybackException.ERROR_CODE_DECODER_QUERY_FAILED ->
                    PlayerError("decoder", "decoder", "设备无法查询解码器，请尝试切换播放内核或重试。", false)
                error.errorCode == PlaybackException.ERROR_CODE_DECODER_INIT_FAILED ||
                    error.errorCode == PlaybackException.ERROR_CODE_DECODING_FAILED ||
                    error.errorCode == PlaybackException.ERROR_CODE_DECODING_FORMAT_EXCEEDS_CAPABILITIES ||
                    error.errorCode == PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED ||
                    hasDecoderCause(error) ->
                    PlayerError("decoder", "decoder", "设备无法解码当前音视频，请尝试切换播放内核或较低的播放质量。", false)
                else -> PlayerError("unknown", sourceStage, "播放失败，请重试。", false)
            }
        }
    }

    private fun hasDecoderCause(error: Throwable): Boolean {
        var cause: Throwable? = error
        while (cause != null) {
            val className = cause.javaClass.simpleName.lowercase()
            val message = cause.message?.lowercase().orEmpty()
            if (
                className.contains("decoder") ||
                className.contains("mediacodec") ||
                message.contains("decoder") ||
                message.contains("mediacodec") ||
                message.contains("codec") &&
                    (message.contains("unsupported") ||
                        message.contains("init") ||
                        message.contains("decode"))
            ) return true
            cause = cause.cause
        }
        return false
    }

    private fun hasSubtitleCause(error: Throwable): Boolean {
        if (error is ExoPlaybackException && error.type == ExoPlaybackException.TYPE_RENDERER) {
            if (MimeTypes.getTrackType(error.rendererFormat?.sampleMimeType) == C.TRACK_TYPE_TEXT ||
                error.rendererName == "TextRenderer" || error.rendererName == "AssRenderer"
            ) return true
        }
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is SidecarSubtitleException) return true
            cause = cause.cause
        }
        return false
    }

    private fun recoverFromDecoderFailure(
        context: Context,
        player: ExoPlayer,
        session: PlayerSession,
        error: PlaybackException,
        excludedDecoders: MutableSet<String>,
    ): Boolean {
        if (decoderRetryAttempts >= MAX_DECODER_RETRIES) return false
        when (error.errorCode) {
            PlaybackException.ERROR_CODE_DECODING_RESOURCES_RECLAIMED -> {
                if (retriedReclaimedDecoder) return false
                retriedReclaimedDecoder = true
            }
            PlaybackException.ERROR_CODE_DECODING_FAILED -> {
                val rendererError = error as? ExoPlaybackException ?: return false
                if (rendererError.type != ExoPlaybackException.TYPE_RENDERER) return false
                val format = rendererError.rendererFormat ?: return false
                val failedCodec =
                    (rendererError.rendererException as? MediaCodecDecoderException)?.codecInfo
                        ?: return false
                val hasAlternative = runCatching {
                    MediaCodecSelector.DEFAULT.getDecoderInfos(failedCodec.mimeType, failedCodec.secure, false)
                        .any { candidate ->
                            candidate.name != failedCodec.name && candidate.name !in excludedDecoders &&
                                candidate.isFormatSupported(context, format)
                        }
                }.getOrDefault(false)
                if (!hasAlternative || !excludedDecoders.add(failedCodec.name)) return false
            }
            else -> return false
        }

        decoderRetryAttempts += 1
        emit(
            player,
            session,
            mapOf(
                "type" to "retrying",
                "attempt" to decoderRetryAttempts,
                "category" to "decoder",
                "stage" to "decoder",
                "delayMs" to RETRY_DELAY_MS,
            ),
        )
        // prepare() 沿用同一播放器的媒体、位置、轨道选择和 playWhenReady。
        scheduleRetry(player, session)
        return true
    }

    private fun recoverFromSubtitleFailure(
        player: ExoPlayer,
        session: PlayerSession,
        error: PlaybackException,
    ): Boolean {
        var cause: Throwable? = error
        var failedUri: Uri? = null
        while (cause != null) {
            if (cause is SidecarSubtitleException) {
                failedUri = cause.subtitleUri
                break
            }
            cause = cause.cause
        }
        val position = player.currentPosition
        val playWhenReady = player.playWhenReady
        if (failedUri != null) {
            val item = playbackMediaItem ?: return false
            val sourceBuilder = playbackSourceBuilder ?: return false
            if (!failedSubtitleUris.add(failedUri)) return false
            val selectedId = pendingSidecarSelection ?: player.currentTracks.groups
                .firstOrNull { it.type == C.TRACK_TYPE_TEXT && it.isSelected }
                ?.let { group ->
                    (0 until group.length).firstOrNull { group.isTrackSelected(it) }
                        ?.let { group.getTrackFormat(it).id?.substringAfter(':') }
                }
            pendingSidecarSelection = subtitleConfigurations
                .firstOrNull { it.id == selectedId && it.uri !in failedSubtitleUris }?.id
            // 加载/解析失败的外挂源必须移出合并源；只禁用文字渲染不能解除准备阶段的错误。
            player.setMediaSource(sourceBuilder(item), position)
        } else {
            val failedFormat = (error as? ExoPlaybackException)?.rendererFormat ?: return false
            val group = player.currentTracks.groups.firstOrNull { group ->
                group.type == C.TRACK_TYPE_TEXT && (0 until group.length).any {
                    group.getTrackFormat(it) == failedFormat
                }
            } ?: return false
            val parameters = player.trackSelectionParameters
            if (parameters.overrides[group.mediaTrackGroup]?.trackIndices?.isEmpty() == true) return false
            // 空 override 只排除故障字幕组，保留用户后来选择的其他字幕和字幕开关。
            player.trackSelectionParameters = parameters.buildUpon()
                .addOverride(TrackSelectionOverride(group.mediaTrackGroup, emptyList()))
                .build()
        }
        player.prepare()
        if (position > 0) player.seekTo(position)
        player.playWhenReady = playWhenReady
        val message = if (isOversizedAssFailure(error)) {
            "当前 ASS 字幕超过 EXO 的解析上限，已停用该字幕；可选择其他字幕或切换至 MPV。"
        } else {
            "EXO 字幕加载失败，已停用出错字幕；可重新选择或加载字幕。"
        }
        emit(
            player,
            session,
            mapOf(
                "type" to "subtitleError",
                "message" to message,
            ),
        )
        return true
    }

    private fun isOversizedAssFailure(error: Throwable): Boolean {
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is SubtitleTooLargeException) return true
            cause = cause.cause
        }
        return false
    }

    private fun findHttpResponseCode(error: Throwable): Int? {
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is HttpDataSource.InvalidResponseCodeException) return cause.responseCode
            cause = cause.cause
        }
        return null
    }

    private fun hasNetworkCause(error: Throwable): Boolean {
        var cause: Throwable? = error
        while (cause != null) {
            if (cause is UnknownHostException || cause is SocketException || cause is InterruptedIOException) return true
            val errorCode = when (cause) {
                is DataSourceException -> cause.reason
                is PlaybackException -> cause.errorCode
                else -> null
            }
            if (errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED ||
                errorCode == PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT
            ) return true
            cause = cause.cause
        }
        return false
    }

    private fun causeTypes(error: Throwable): String {
        val parts = mutableListOf<String>()
        var cause: Throwable? = error
        while (cause != null && parts.size < 8) {
            parts += cause::class.java.name
            cause = cause.cause
        }
        return parts.joinToString(" <- ")
    }

    private fun playbackStateName(state: Int): String = when (state) {
        Player.STATE_IDLE -> "IDLE"
        Player.STATE_BUFFERING -> "BUFFERING"
        Player.STATE_READY -> "READY"
        Player.STATE_ENDED -> "ENDED"
        else -> state.toString()
    }

    private fun subtitleMimeType(codec: String): String? = when (codec.lowercase()) {
        "srt", "subrip" -> "application/x-subrip"
        "vtt", "webvtt" -> "text/vtt"
        "ass", "ssa" -> "text/x-ssa"
        "ttml", "dfxp" -> "application/ttml+xml"
        "pgs", "sup", "pgssub", "hdmv_pgs_subtitle" -> "application/pgs"
        else -> null
    }

    private fun subtitleMimeTypeForUrl(url: String): String? {
        val path = runCatching { android.net.Uri.parse(url).path.orEmpty() }
            .getOrDefault("")
        return subtitleMimeType(path.substringAfterLast('.', ""))
    }

    private fun isHlsSource(url: String, mimeType: String?): Boolean {
        val normalizedMime = mimeType?.trim()?.lowercase()
        if (normalizedMime == "application/x-mpegurl" ||
            normalizedMime == "application/vnd.apple.mpegurl" ||
            normalizedMime == "audio/mpegurl") {
            return true
        }
        val uri = Uri.parse(url)
        val path = uri.path.orEmpty()
        if (path.endsWith(".m3u8", ignoreCase = true) ||
            path.endsWith(".m3u", ignoreCase = true)) return true
        return uri.queryParameterNames.any { name ->
            val value = uri.getQueryParameter(name)?.lowercase().orEmpty()
            name.equals("format", ignoreCase = true) &&
                value in setOf("hls", "m3u8", "mpegurl")
        }
    }

    private fun isDashSource(url: String, mimeType: String?): Boolean {
        val normalizedMime = mimeType?.trim()?.lowercase()
        if (normalizedMime == "application/dash+xml") return true
        val uri = Uri.parse(url)
        if (uri.path.orEmpty().endsWith(".mpd", ignoreCase = true)) return true
        return uri.queryParameterNames.any { name ->
            val value = uri.getQueryParameter(name)?.lowercase().orEmpty()
            name.equals("format", ignoreCase = true) &&
                value in setOf("dash", "mpd", "mpeg-dash")
        }
    }

    private data class PlayerError(
        val category: String,
        val stage: String,
        val message: String,
        val retryable: Boolean,
    )

    companion object {
        private val instance = Media3Player()

        fun shared(): Media3Player = instance

        private const val MAX_NETWORK_RETRIES = 2
        private const val MAX_DECODER_RETRIES = 2
        private const val MAX_BACK_BUFFER_MS = 30_000
        private const val RETRY_DELAY_MS = 1_500L
        private const val NETWORK_WAIT_TIMEOUT_MS = 30_000L
        private const val PLAYBACK_SNAPSHOT_INTERVAL_MS = 500L
        private const val RESUME_RECOVERY_DELAY_MS = 3_000L
        private const val RESUME_RECOVERY_MIN_BUFFER_MS = 10_000L
        private const val TAG = "CoveMedia3"
    }
}
