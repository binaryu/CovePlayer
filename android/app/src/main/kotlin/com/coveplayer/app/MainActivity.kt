package com.coveplayer.app

import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.PictureInPictureParams
import android.content.DialogInterface
import android.content.Intent
import android.content.Context
import android.content.ComponentName
import android.content.IntentFilter
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import android.media.AudioManager
import android.media.MediaMetadataRetriever
import android.media.MediaCodecList
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.TrafficStats
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import android.util.Rational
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
import androidx.media3.common.Player
import androidx.media3.common.PlaybackException
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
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
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.InterruptedIOException
import java.io.IOException
import java.io.InputStream
import java.net.ConnectException
import java.net.UnknownHostException
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.Future
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicReference
import android.util.LruCache
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

internal enum class FrameExportStatus(val wireValue: String) {
    READY("ready"),
    UNSUPPORTED("unsupported"),
    FAILED("failed"),
}

internal data class DecodedFrameExport(
    val status: FrameExportStatus,
    val bitmap: Bitmap? = null,
)

private data class PendingFrameExport(
    val bitmap: Bitmap,
)

private class SubtitleContentRead(val result: MethodChannel.Result) {
    val signal = CancellationSignal()
    val stream = AtomicReference<InputStream?>(null)
    val canceled = AtomicBoolean(false)
    val completed = AtomicBoolean(false)
    @Volatile var task: Future<*>? = null
}

private data class CastPlaybackRequest(
    val requestId: String,
    val url: String,
    val title: String,
    val subtitle: String?,
    val artworkUrl: String?,
    val startPositionMs: Long,
)

internal data class NativeSubtitlePlaybackPolicy(
    val maximumSubtitleBytes: Long,
    val fallbackFontAsset: String,
    val customFontPath: String?,
) {
    companion object {
        fun from(raw: Any?): NativeSubtitlePlaybackPolicy {
            val values = raw as? Map<*, *>
                ?: error("Missing subtitle playback policy.")
            val maximumSubtitleBytes = (values["maximumSubtitleBytes"] as? Number)
                ?.toLong()
                ?.takeIf { it > 0L }
                ?: error("Invalid subtitle byte limit.")
            val fallbackFontAsset = values["fallbackFontAsset"] as? String
                ?: error("Missing subtitle fallback font asset.")
            require(
                fallbackFontAsset.startsWith("assets/fonts/") &&
                    !fallbackFontAsset.contains("..") &&
                    !fallbackFontAsset.contains('\\') &&
                    fallbackFontAsset.endsWith(".ttf", ignoreCase = true),
            ) { "Invalid subtitle fallback font asset." }
            return NativeSubtitlePlaybackPolicy(
                maximumSubtitleBytes,
                fallbackFontAsset,
                (values["customFontPath"] as? String)?.takeIf { it.isNotBlank() },
            )
        }
    }
}

/** Media3 exposes one edge type rather than separate outline/shadow metrics. */
internal fun androidx.media3.ui.SubtitleView.applyCoveSubtitleStyle(
    scale: Float,
    bold: Boolean,
    bottomPadding: Float,
    topPadding: Float,
    backgroundColor: Int,
    backgroundOpacity: Float,
    color: Int,
    opacity: Float,
    outlineSize: Float,
    shadowOffset: Float,
    typeface: Typeface? = null,
) {
    val boundedOpacity = opacity.coerceIn(0f, 1f)
    val foreground = Color.argb(
        (Color.alpha(color) * boundedOpacity).toInt().coerceIn(0, 255),
        Color.red(color),
        Color.green(color),
        Color.blue(color),
    )
    val edgeType = when {
        outlineSize > 0.01f -> CaptionStyleCompat.EDGE_TYPE_OUTLINE
        shadowOffset > 0.01f -> CaptionStyleCompat.EDGE_TYPE_DROP_SHADOW
        else -> CaptionStyleCompat.EDGE_TYPE_NONE
    }
    val edgeColor = Color.argb(
        (255 * boundedOpacity).toInt().coerceIn(0, 255),
        0,
        0,
        0,
    )
    setFractionalTextSize(scale.coerceIn(.5f, 2f) * .053f)
    setBottomPaddingFraction(bottomPadding.coerceIn(0f, 1f))
    val topPx = (resources.displayMetrics.heightPixels * topPadding.coerceIn(0f, .3f)).toInt()
    setPadding(paddingLeft, topPx, paddingRight, paddingBottom)
    setStyle(
        CaptionStyleCompat(
            foreground,
            Color.argb(
                (Color.alpha(backgroundColor) * backgroundOpacity.coerceIn(0f, 1f)).toInt().coerceIn(0, 255),
                Color.red(backgroundColor),
                Color.green(backgroundColor),
                Color.blue(backgroundColor),
            ),
            Color.TRANSPARENT,
            edgeType,
            edgeColor,
            Typeface.create(typeface, if (bold) Typeface.BOLD else Typeface.NORMAL),
        ),
    )
}

internal fun coveSubtitleTypeface(
    context: Context,
    assetPath: String,
    customFontPath: String? = null,
): Typeface? = customFontPath
    ?.let { path -> runCatching { Typeface.createFromFile(path) }.getOrNull() }
    ?: runCatching {
        Typeface.createFromAsset(
            context.assets,
            "flutter_assets/$assetPath",
        )
    }.getOrNull()

@UnstableApi
class MainActivity : FlutterFragmentActivity() {
    private var widgetRuntimes = emptyList<ForwardRuntime>()
    private companion object {
        const val frameDocumentRequestCode = 7421
        const val documentTreeRequestCode = 7422
        const val textDocumentRequestCode = 7423
    }

    private lateinit var media3Player: Media3Player
    private lateinit var nativePlayback: NativePlaybackBridge
    private lateinit var offlineDownloads: OfflineDownloadManager
    private var frameExportInProgress = false
    private var pendingFrameExport: PendingFrameExport? = null
    private var activeFrameExportResult: MethodChannel.Result? = null
    private var frameExportGeneration = 0L
    private var pendingDocumentTreeResult: MethodChannel.Result? = null
    private val localThumbnailExecutor = Executors.newSingleThreadExecutor()
    private val secondarySubtitleExecutor = Executors.newSingleThreadExecutor()
    private val subtitleContentExecutor = ThreadPoolExecutor(
        2, 2, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(4),
    )
    private val subtitleContentCancelExecutor = ThreadPoolExecutor(
        2, 2, 0L, TimeUnit.MILLISECONDS, ArrayBlockingQueue(8),
    )
    private val subtitleContentReads = ConcurrentHashMap<String, SubtitleContentRead>()
    private val embeddedSubtitlePlayer by lazy { SecondaryEmbeddedSubtitlePlayer(this) }
    private var pendingTextDocumentResult: MethodChannel.Result? = null
    private var pendingTextDocumentContent: String? = null
    private var serverTransferLinkChannel: MethodChannel? = null
    private var pendingServerTransferLink: String? = null
    private var mediaOpenChannel: MethodChannel? = null
    private var pendingMediaOpen: Intent? = null
    private var pendingVideoPicker: MethodChannel.Result? = null
    private var pendingVideoPermission: MethodChannel.Result? = null
    private var mediaResultToken: Int? = null
    private var nextMediaResultToken = 0
    private val mediaOpenExecutor = Executors.newSingleThreadExecutor()
    private var deviceStatusLastRxBytes: Long? = null
    private var deviceStatusLastSampleMs: Long? = null
    private var castContext: CastContext? = null
    private var dlnaMulticastLock: WifiManager.MulticastLock? = null
    private var castRouter: MediaRouter? = null
    private var castUnavailable = false
    private var castEventSink: EventChannel.EventSink? = null
    private var lastCastEvent: Map<String, Any?>? = null
    private var pendingCastPlayback: CastPlaybackRequest? = null
    private var castPlaybackAwaitingSelection: CastPlaybackRequest? = null
    private var activeCastPlayback: CastPlaybackRequest? = null
    private val castRouteSelector = MediaRouteSelector.Builder()
        .addControlCategory(
            CastMediaControlIntent.categoryForCast(
                CastMediaControlIntent.DEFAULT_MEDIA_RECEIVER_APPLICATION_ID,
            ),
        )
        .build()
    private val castRouteCallback = object : MediaRouter.Callback() {
        override fun onRouteSelected(
            router: MediaRouter,
            route: MediaRouter.RouteInfo,
            reason: Int,
        ) {
            pendingCastPlayback = castPlaybackAwaitingSelection
            castPlaybackAwaitingSelection = null
            pendingCastPlayback?.let { emitCastEvent("connecting", it) }
        }
    }
    private val castSessionListener = object : SessionManagerListener<CastSession> {
        override fun onSessionStarting(session: CastSession) = Unit

        override fun onSessionStarted(session: CastSession, sessionId: String) {
            val request = pendingCastPlayback ?: activeCastPlayback ?: return
            pendingCastPlayback = request
            emitCastEvent("connected", request)
            loadPendingCastPlayback(session)
        }

        override fun onSessionStartFailed(session: CastSession, error: Int) {
            (pendingCastPlayback ?: activeCastPlayback)?.let {
                emitCastEvent("connect_failed", it, error)
            }
            pendingCastPlayback = null
        }

        override fun onSessionEnding(session: CastSession) = Unit

        override fun onSessionEnded(session: CastSession, error: Int) {
            activeCastPlayback?.let { emitCastEvent("disconnected", it, error) }
            pendingCastPlayback = null
        }

        override fun onSessionResuming(session: CastSession, sessionId: String) = Unit

        override fun onSessionResumed(session: CastSession, wasSuspended: Boolean) {
            val request = activeCastPlayback ?: return
            pendingCastPlayback = request
            emitCastEvent("connected", request)
            loadPendingCastPlayback(session)
        }

        override fun onSessionResumeFailed(session: CastSession, error: Int) {
            activeCastPlayback?.let { emitCastEvent("resume_failed", it, error) }
            pendingCastPlayback = null
        }

        override fun onSessionSuspended(session: CastSession, reason: Int) {
            activeCastPlayback?.let { emitCastEvent("reconnecting", it, reason) }
        }
    }

    // Process death can skip PlayerPage.dispose and leave the task's last
    // SENSOR_LANDSCAPE request attached to the next Activity instance.
    override fun onCreate(savedInstanceState: Bundle?) {
        restoreBrowseOrientation()
        pendingMediaOpen = if (savedInstanceState == null) mediaOpenRequest(intent) else {
            @Suppress("DEPRECATION")
            savedInstanceState.getParcelable("pendingMediaOpen")
        }
        intent.putExtra("enable-impeller", getSharedPreferences("cove_rendering", MODE_PRIVATE)
            .getBoolean("impeller_enabled", true))
        super.onCreate(savedInstanceState)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putParcelable("pendingMediaOpen", pendingMediaOpen)
    }

    override fun getInitialRoute(): String? =
        if (mediaOpenRequest(intent) != null) "/" else super.getInitialRoute()

    private fun mediaOpenRequest(intent: Intent): Intent? {
        val mimeType = intent.type
        if (mimeType != null && !mimeType.startsWith("video/", ignoreCase = true)) return null
        return when (intent.action) {
            Intent.ACTION_VIEW -> intent.takeIf {
                it.data?.scheme in setOf("content", "http", "https")
            }
            Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE -> intent.takeIf {
                mimeType?.startsWith("video/", ignoreCase = true) == true
            }
            else -> null
        }
    }

    private fun videoPermissions(): Array<String> = when {
        Build.VERSION.SDK_INT >= 34 ->
            arrayOf("android.permission.READ_MEDIA_VIDEO", "android.permission.READ_MEDIA_VISUAL_USER_SELECTED")
        Build.VERSION.SDK_INT >= 33 -> arrayOf("android.permission.READ_MEDIA_VIDEO")
        else -> arrayOf("android.permission.READ_EXTERNAL_STORAGE")
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 7426) {
            val result = pendingVideoPermission
            pendingVideoPermission = null
            result?.success(videoAccess())
        }
    }

    private fun videoAccess(): String {
        val permissions = videoPermissions()
        return when {
            ContextCompat.checkSelfPermission(this, permissions.first()) == PackageManager.PERMISSION_GRANTED -> "full"
            permissions.getOrNull(1)?.let {
                ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
            } == true -> "partial"
            else -> "denied"
        }
    }

    override fun onNewIntent(intent: Intent) {
        val video = mediaOpenRequest(intent)
        if (video != null) {
            pendingMediaOpen = video
            mediaOpenChannel?.invokeMethod("pendingChanged", null)
            return
        }
        val uri = intent.data
        if (uri?.scheme == "coveplayer-transfer" && uri.host == "send") {
            setIntent(intent)
            val link = uri.toString()
            val channel = serverTransferLinkChannel
            if (channel == null) pendingServerTransferLink = link
            else channel.invokeMethod("open", link)
            return
        }
        super.onNewIntent(intent)
    }

    private fun restoreBrowseOrientation() {
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7425) {
            val result = pendingVideoPicker ?: return
            pendingVideoPicker = null
            if (resultCode != Activity.RESULT_OK || data == null) {
                result.success(null)
            } else {
                val clips = data.clipData
                val uris = if (clips == null) listOfNotNull(data.data)
                    else (0 until clips.itemCount).mapNotNull { clips.getItemAt(it).uri }
                mediaOpenExecutor.execute {
                    runCatching {
                        uris.map { uri ->
                            if (data.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION != 0) {
                                contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            AndroidLocalMedia.entry(this, uri)
                        }
                    }.fold(
                        onSuccess = { result.success(it) },
                        onFailure = { result.error("media_unavailable", null, null) },
                    )
                }
            }
            return
        }
        if (requestCode == documentTreeRequestCode) {
            val result = pendingDocumentTreeResult ?: return
            pendingDocumentTreeResult = null
            val treeUri = data?.data
            if (resultCode != Activity.RESULT_OK || treeUri == null) {
                result.success(null)
            } else {
                try {
                    contentResolver.takePersistableUriPermission(
                        treeUri,
                        data.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION),
                    )
                    result.success(treeUri.toString())
                } catch (error: SecurityException) {
                    result.error("permission", "Unable to retain local media folder access.", null)
                }
            }
            return
        }
        if (requestCode == textDocumentRequestCode) {
            val result = pendingTextDocumentResult ?: return
            val content = pendingTextDocumentContent.orEmpty()
            pendingTextDocumentResult = null
            pendingTextDocumentContent = null
            val uri = data?.data
            val status = if (resultCode != Activity.RESULT_OK || uri == null) {
                "cancelled"
            } else {
                runCatching {
                    contentResolver.openOutputStream(uri, "wt")?.use { output ->
                        output.write(content.toByteArray(Charsets.UTF_8))
                    } ?: error("Unable to open report export destination.")
                    "saved"
                }.getOrDefault("failed")
            }
            result.success(status)
            return
        }
        if (requestCode != frameDocumentRequestCode) return
        val pending = pendingFrameExport ?: return
        pendingFrameExport = null
        val uri = data?.data
        val status = if (resultCode != Activity.RESULT_OK || uri == null) {
            "cancelled"
        } else {
            runCatching {
                contentResolver.openOutputStream(uri, "w")?.use { output ->
                    check(pending.bitmap.compress(Bitmap.CompressFormat.PNG, 100, output))
                } ?: error("Unable to open export destination.")
                "saved"
            }.getOrDefault("failed")
        }
        pending.bitmap.recycle()
        finishFrameExport(status)
    }

    @Suppress("DEPRECATION")
    private fun launchFrameDocument(filename: String) {
        val documentIntent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/png")
            .putExtra(Intent.EXTRA_TITLE, filename)
        startActivityForResult(documentIntent, frameDocumentRequestCode)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        media3Player = Media3Player.shared()
        media3Player.setFrameExportCancellationListener(::cancelFrameExport)
        offlineDownloads = OfflineDownloadManager.shared(applicationContext)
        media3Player.setOfflineCache(offlineDownloads.cache())
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        widgetRuntimes = listOf("external", "tmdb", "douban", "bangumi").map {
            ForwardRuntime(this, messenger, "cove/forward/$it")
        }
        MethodChannel(messenger, CovePlatformChannels.generalAppearance).setMethodCallHandler { call, result ->
            when (call.method) {
                "setImpeller" -> {
                    val enabled = call.arguments as? Boolean
                    if (enabled == null) result.error("invalid_argument", "Expected a boolean", null)
                    else {
                        getSharedPreferences("cove_rendering", MODE_PRIVATE).edit()
                            .putBoolean("impeller_enabled", enabled).apply()
                        result.success(null)
                    }
                }
                "setMediaHttp2" -> {
                    val enabled = call.arguments as? Boolean
                    if (enabled == null) result.error("invalid_argument", "Expected a boolean", null)
                    else {
                        getSharedPreferences("cove_rendering", MODE_PRIVATE).edit()
                            .putBoolean("media_http2_enabled", enabled).apply()
                        result.success(null)
                    }
                }
                "setIcon" -> {
                    val icon = call.arguments as? String
                    val aliases = mapOf(
                        "default" to "LauncherDefault", "mint" to "LauncherMint",
                        "coral" to "LauncherCoral", "violet" to "LauncherViolet",
                        "dusk" to "LauncherDusk", "amber" to "LauncherAmber",
                    )
                    if (icon !in aliases) result.error("invalid_icon", "Unknown launcher icon", null)
                    else try {
                        for ((id, component) in aliases) {
                            packageManager.setComponentEnabledSetting(
                                ComponentName(this, "$packageName.$component"),
                                if (id == icon) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                                else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                PackageManager.DONT_KILL_APP,
                            )
                        }
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("icon_failed", error.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
        nativePlayback = NativePlaybackBridge(this, messenger, ::enterPip, ::exportRenderedFrame)
        registerDeviceCapabilitiesChannel(messenger)
        registerOrientationChannel(messenger)
        registerDeviceStatusChannel(messenger)
        registerCrashDiagnosticsChannel(messenger)
        registerDocumentExportChannel(messenger)
        registerExternalPlayerChannel(messenger)
        registerCastChannels(messenger)
        registerDlnaMulticastChannel(messenger)
        registerDocumentTreeChannel(messenger)
        registerServerTransferLinkChannel(messenger)
        registerMediaOpenChannel(messenger)
        registerOfflineDownloadChannels(messenger)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            CovePlatformChannels.danmakuSurfaceView,
            SurfaceDanmakuViewFactory(messenger),
        )
        registerMedia3Channels(flutterEngine, messenger)
    }

    private var autoPictureInPicture = false

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (autoPictureInPicture && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !isInPictureInPictureMode) {
            enterPip()
        }
    }

    private fun registerMediaOpenChannel(messenger: BinaryMessenger) {
        mediaOpenChannel = MethodChannel(messenger, CovePlatformChannels.androidMediaOpen).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePendingVideo" -> {
                        val request = pendingMediaOpen
                        pendingMediaOpen = null
                        if (request == null) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        val token = if (callingActivity != null &&
                            runCatching { request.getBooleanExtra("return_result", false) }.getOrDefault(false)
                        ) ++nextMediaResultToken else null
                        mediaResultToken = token
                        mediaOpenExecutor.execute {
                            runCatching { AndroidLocalMediaRequest.read(this, request, token) }.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error("media_unavailable", null, token)
                                },
                            )
                        }
                    }
                    "videoDetails" -> {
                        val value = call.argument<String>("uri")
                            ?: return@setMethodCallHandler result.error("invalid", null, null)
                        mediaOpenExecutor.execute {
                            runCatching {
                                val uri = Uri.parse(value)
                                val entry = AndroidLocalMedia.entry(this, uri)
                                entry + mapOf("siblings" to runCatching {
                                    DocumentTreeBrowser.siblingsForOpenedVideo(this, uri)
                                }.getOrNull())
                            }.fold(
                                onSuccess = { result.success(it) },
                                onFailure = { result.error("media_unavailable", null, null) },
                            )
                        }
                    }
                    "pickVideos" -> {
                        if (pendingVideoPicker != null) {
                            result.error("busy", null, null)
                            return@setMethodCallHandler
                        }
                        val picker = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("video/*")
                            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                        pendingVideoPicker = result
                        try {
                            startActivityForResult(picker, 7425)
                        } catch (_: android.content.ActivityNotFoundException) {
                            pendingVideoPicker = null
                            result.error("unavailable", null, null)
                        }
                    }
                    "videoAccess" -> result.success(videoAccess())
                    "requestVideoAccess" -> {
                        val permissions = videoPermissions()
                        if (pendingVideoPermission != null) {
                            result.error("busy", null, null)
                        } else if (videoAccess() == "full") {
                            result.success("full")
                        } else {
                            pendingVideoPermission = result
                            ActivityCompat.requestPermissions(this, permissions, 7426)
                        }
                    }
                    "listVideos" -> mediaOpenExecutor.execute {
                        runCatching { AndroidLocalMedia.videos(this) }.fold(
                            onSuccess = { result.success(it) },
                            onFailure = { result.error("media_unavailable", null, null) },
                        )
                    }
                    "finishVideo" -> {
                        val token = call.argument<Int>("token")
                        if (token != null && token == mediaResultToken && pendingMediaOpen == null) {
                            mediaResultToken = null
                            val finished = call.argument<Boolean>("completed") == true
                            val payload = Intent("com.mxtech.intent.result.VIEW").apply {
                                data = call.argument<String>("uri")?.let(Uri::parse)
                                putExtra("end_by", if (finished) "playback_completion" else "user")
                                if (!finished) {
                                    for (field in listOf("position", "duration")) {
                                        call.argument<Number>(field)?.let {
                                            putExtra(field, it.toLong().coerceIn(0L, Int.MAX_VALUE.toLong()).toInt())
                                        }
                                    }
                                }
                            }
                            val resultCode = when (call.argument<String>("status")) {
                                "ready" -> Activity.RESULT_OK
                                "failed" -> Activity.RESULT_FIRST_USER
                                else -> Activity.RESULT_CANCELED
                            }
                            setResult(resultCode, payload)
                            finish()
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun registerServerTransferLinkChannel(messenger: BinaryMessenger) {
        serverTransferLinkChannel = MethodChannel(messenger, CovePlatformChannels.serverTransferLink).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePendingLink" -> {
                        val link = pendingServerTransferLink
                        pendingServerTransferLink = null
                        result.success(link)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun registerDlnaMulticastChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.dlnaMulticast)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "acquire" -> {
                        if (dlnaMulticastLock?.isHeld != true) {
                            val wifi = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
                            dlnaMulticastLock = wifi.createMulticastLock("cove-dlna-discovery").apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                        }
                        result.success(null)
                    }
                    "release" -> {
                        dlnaMulticastLock?.takeIf { it.isHeld }?.release()
                        dlnaMulticastLock = null
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerDeviceCapabilitiesChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.deviceCapabilities)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTelevision" -> result.success(
                        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK) ||
                            packageManager.hasSystemFeature(PackageManager.FEATURE_TELEVISION),
                    )
                    "memoryInfo" -> {
                        val activityManager =
                            getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                        val memoryInfo = ActivityManager.MemoryInfo()
                        activityManager.getMemoryInfo(memoryInfo)
                        result.success(
                            mapOf(
                                "isLowRamDevice" to activityManager.isLowRamDevice,
                                "totalMemoryBytes" to memoryInfo.totalMem,
                            ),
                        )
                    }
                    "mediaCodecs" -> result.success(deviceMediaCodecs())
                    "setHighestRefreshRate" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        applyHighestRefreshRate(enabled)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun applyHighestRefreshRate(enabled: Boolean) {
        val attributes = window.attributes
        if (!enabled || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            attributes.preferredDisplayModeId = 0
            window.attributes = attributes
            return
        }
        val current = windowManager.defaultDisplay.mode
        val modes = windowManager.defaultDisplay.supportedModes
        val sameResolution = modes.filter {
            it.physicalWidth == current.physicalWidth &&
                it.physicalHeight == current.physicalHeight
        }
        val selected = (sameResolution.ifEmpty { modes.toList() })
            .maxByOrNull { it.refreshRate }
        attributes.preferredDisplayModeId = selected?.modeId ?: 0
        window.attributes = attributes
    }

    private fun deviceMediaCodecs(): Map<String, List<String>> {
        val video = linkedSetOf<String>()
        val audio = linkedSetOf<String>()
        MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
            .asSequence()
            .filterNot { it.isEncoder }
            .flatMap { it.supportedTypes.asSequence() }
            .forEach { mime ->
                when (mime.lowercase(Locale.US)) {
                    "video/avc" -> video += "h264"
                    "video/hevc" -> video += "hevc"
                    "video/av01" -> video += "av1"
                    "video/x-vnd.on2.vp9" -> video += "vp9"
                    "video/x-vnd.on2.vp8" -> video += "vp8"
                    "video/mp4v-es" -> video += "mpeg4"
                    "video/mpeg2" -> video += "mpeg2video"
                    "audio/mp4a-latm" -> audio += "aac"
                    "audio/mpeg" -> audio += "mp3"
                    "audio/opus" -> audio += "opus"
                    "audio/flac" -> audio += "flac"
                    "audio/vorbis" -> audio += "vorbis"
                    "audio/ac3" -> audio += "ac3"
                    "audio/eac3", "audio/eac3-joc" -> audio += "eac3"
                }
            }
        return mapOf("video" to video.toList(), "audio" to audio.toList())
    }

    private fun registerOrientationChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.deviceOrientation)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isAutoRotateEnabled" -> result.success(
                        Settings.System.getInt(
                            contentResolver,
                            Settings.System.ACCELEROMETER_ROTATION,
                            0,
                        ) == 1,
                    )
                    "setSensorLandscapeOrientation" -> {
                        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        result.success(null)
                    }
                    "restoreBrowseOrientation" -> {
                        restoreBrowseOrientation()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerDeviceStatusChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.playerDeviceStatus)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "read" -> result.success(playerDeviceStatus())
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerCrashDiagnosticsChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.crashDiagnostics)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "previousAbnormalExit" -> result.success(previousAbnormalExit())
                    "exportReport" -> exportTextDocument(
                        call, result, "text/plain", "CovePlayer-crash-reports.txt",
                    )
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerDocumentExportChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.documentExport)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "exportJson" -> exportTextDocument(call, result, "application/json", "CovePlayer-preferences.json")
                    else -> result.notImplemented()
                }
            }
    }

    private fun cancelSubtitleContentRead(request: SubtitleContentRead) {
        request.canceled.set(true)
        request.task?.cancel(true)
        subtitleContentExecutor.purge()
        if (request.completed.compareAndSet(false, true)) {
            request.result.error("subtitle_read_canceled", "字幕读取已取消", null)
        }
        try {
            subtitleContentCancelExecutor.execute { runCatching { request.signal.cancel() } }
            subtitleContentCancelExecutor.execute { runCatching { request.stream.getAndSet(null)?.close() } }
        } catch (_: RejectedExecutionException) {
            // 已取消的请求不会再交付结果；系统资源在提供方返回后释放。
        }
    }

    private fun registerExternalPlayerChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.externalPlayer)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openVideo" -> {
                        val url = call.argument<String>("url")?.trim()
                        result.success(url?.let(::openExternalVideoPlayer) ?: false)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerCastChannels(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.castControl)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> result.success(startCastPlayback(call))
                    else -> result.notImplemented()
                }
            }
        EventChannel(messenger, CovePlatformChannels.castEvents)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    castEventSink = events
                    lastCastEvent?.let(events::success)
                }

                override fun onCancel(arguments: Any?) {
                    castEventSink = null
                }
            })
    }

    private fun registerDocumentTreeChannel(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.documentTree)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> {
                        if (pendingDocumentTreeResult != null) {
                            result.error("busy", "A local media folder picker is already open.", null)
                        } else {
                            pendingDocumentTreeResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                                .addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                                .addFlags(Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
                            try {
                                startActivityForResult(intent, documentTreeRequestCode)
                            } catch (error: Exception) {
                                pendingDocumentTreeResult = null
                                result.error("unavailable", "Unable to open the local media folder picker.", null)
                            }
                        }
                    }
                    "canRead" -> result.success(
                        call.argument<String>("treeUri")?.let {
                            DocumentTreeBrowser.canRead(contentResolver, it)
                        } ?: false,
                    )
                    "list" -> {
                        try {
                            result.success(
                                DocumentTreeBrowser.list(
                                    contentResolver,
                                    call.argument<String>("treeUri") ?: error("Missing tree URI."),
                                    call.argument<String>("parentUri"),
                                ),
                            )
                        } catch (error: Exception) {
                            result.error("unavailable", "Unable to read the local media folder.", null)
                        }
                    }
                    "document" -> {
                        try {
                            result.success(
                                DocumentTreeBrowser.document(
                                    contentResolver,
                                    call.argument<String>("treeUri") ?: error("Missing tree URI."),
                                    call.argument<String>("documentUri"),
                                ),
                            )
                        } catch (error: Exception) {
                            result.error("unavailable", "The local media file is unavailable.", null)
                        }
                    }
                    "readBytes" -> {
                        try {
                            val maxBytes = call.argument<Number>("maxBytes")
                                ?.toLong()
                                ?.takeIf { it > 0L && it <= Int.MAX_VALUE.toLong() }
                                ?.toInt()
                                ?: error("Missing subtitle size limit.")
                            result.success(
                                DocumentTreeBrowser.readBytes(
                                    contentResolver,
                                    call.argument<String>("treeUri") ?: error("Missing tree URI."),
                                    call.argument<String>("documentUri") ?: error("Missing document URI."),
                                    maxBytes,
                                ),
                            )
                        } catch (error: Exception) {
                            result.error("unavailable", "Unable to read the subtitle file.", null)
                        }
                    }
                    "openPreviewFile" -> {
                        val uri = call.argument<String>("uri")?.let(Uri::parse)
                        if (uri?.scheme != "content") {
                            return@setMethodCallHandler result.error("invalid", "Invalid video URI.", null)
                        }
                        localThumbnailExecutor.execute {
                            val descriptor = runCatching {
                                contentResolver.openFileDescriptor(uri, "r")?.use { it.detachFd() }
                            }.getOrNull()
                            runOnUiThread {
                                if (descriptor == null) {
                                    result.error("unavailable", "Unable to open the video file.", null)
                                } else {
                                    result.success(descriptor)
                                }
                            }
                        }
                    }
                    "closePreviewFile" -> {
                        val descriptor = call.arguments as? Int
                            ?: return@setMethodCallHandler result.error("invalid", "Missing file descriptor.", null)
                        ParcelFileDescriptor.adoptFd(descriptor).close()
                        result.success(null)
                    }
                    "videoThumbnail" -> {
                        val uri = call.argument<String>("uri")
                            ?: return@setMethodCallHandler result.error("invalid", "Missing video URI.", null)
                        localThumbnailExecutor.execute {
                            val bytes = runCatching {
                                DocumentTreeBrowser.videoThumbnail(
                                    contentResolver,
                                    uri,
                                    call.argument<String>("treeUri"),
                                )
                            }.getOrNull()
                            runOnUiThread { result.success(bytes) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun registerOfflineDownloadChannels(messenger: BinaryMessenger) {
        MethodChannel(messenger, CovePlatformChannels.offlineDownloads)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enqueue" -> {
                        val id = call.argument<String>("id")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少下载标识", null)
                        val url = call.argument<String>("url")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少下载地址", null)
                        val headers = (call.argument<Map<*, *>>("headers") ?: emptyMap<Any, Any>())
                            .mapNotNull { (key, value) ->
                                val name = key as? String ?: return@mapNotNull null
                                val headerValue = value as? String ?: return@mapNotNull null
                                name to headerValue
                            }
                            .toMap()
                        val title = call.argument<String>("title") ?: id
                        val expectedBytes = call.argument<Number>("expectedBytes")?.toLong()
                        try {
                            offlineDownloads.enqueue(id, url, headers, title, expectedBytes)
                            result.success(null)
                        } catch (error: OfflineDownloadStorageException) {
                            result.error(
                                "insufficient_space",
                                "insufficient_space",
                                mapOf(
                                    "availableBytes" to error.availableBytes,
                                    "requiredBytes" to error.requiredBytes,
                                ),
                            )
                        }
                    }
                    "configure" -> {
                        offlineDownloads.configure(
                            call.argument<String>("networkPolicy"),
                            call.argument<Number>("storageReserveBytes")?.toLong(),
                        )
                        result.success(null)
                    }
                    "configureMusicCache" -> {
                        val limit = call.argument<Number>("limitBytes")?.toLong()
                            ?: return@setMethodCallHandler result.error("invalid", "缺少音乐缓存容量", null)
                        try {
                            offlineDownloads.configureMusicCache(
                                call.argument<Boolean>("enabled") == true,
                                limit,
                            )
                            result.success(null)
                        } catch (_: IllegalArgumentException) {
                            result.error("invalid", "音乐缓存容量无效", null)
                        }
                    }
                    "enqueueMusic" -> {
                        val id = call.argument<String>("id")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少歌曲标识", null)
                        val url = call.argument<String>("url")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少歌曲地址", null)
                        val headers = (call.argument<Map<*, *>>("headers") ?: emptyMap<Any, Any>())
                            .mapNotNull { (key, value) ->
                                val name = key as? String ?: return@mapNotNull null
                                val headerValue = value as? String ?: return@mapNotNull null
                                name to headerValue
                            }.toMap()
                        try {
                            offlineDownloads.enqueueMusic(
                                id,
                                url,
                                headers,
                                call.argument<String>("title") ?: id,
                                call.argument<Number>("expectedBytes")?.toLong(),
                            )
                            result.success(null)
                        } catch (_: IllegalArgumentException) {
                            result.error("unsupported_size", "歌曲大小不适合当前缓存容量", null)
                        } catch (error: OfflineDownloadStorageException) {
                            result.error("insufficient_space", "设备剩余空间不足", null)
                        } catch (_: IllegalStateException) {
                            result.error("cache_disabled", "边听边存未开启", null)
                        }
                    }
                    "pause" -> call.argument<String>("id")?.let(offlineDownloads::pause)
                        .also { result.success(null) }
                    "resume" -> call.argument<String>("id")?.let(offlineDownloads::resume)
                        .also { result.success(null) }
                    "retry" -> call.argument<String>("id")?.let(offlineDownloads::retry)
                        .also { result.success(null) }
                    "remove" -> {
                        val id = call.argument<String>("id")
                        if (id == null) {
                            result.error("invalid_download", "缺少下载任务标识", null)
                        } else {
                            offlineDownloads.remove(id) { succeeded ->
                                if (succeeded) {
                                    result.success(null)
                                } else {
                                    result.error(
                                        "remove_timeout",
                                        "下载删除未获原生确认",
                                        null,
                                    )
                                }
                            }
                        }
                    }
                    "status" -> call.argument<String>("id")?.let(offlineDownloads::status)
                        ?.let(result::success) ?: result.success(null)
                    "list" -> result.success(offlineDownloads.list())
                    "storageStatus" -> result.success(offlineDownloads.storageStatus())
                    "completedSource" -> result.success(
                        call.argument<String>("id")?.let(offlineDownloads::completedSource),
                    )
                    else -> result.notImplemented()
                }
            }
        EventChannel(messenger, CovePlatformChannels.offlineDownloadEvents)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    offlineDownloads.setDownloadListener(events::success)
                    offlineDownloads.list().forEach(events::success)
                }

                override fun onCancel(arguments: Any?) {
                    offlineDownloads.setDownloadListener(null)
                }
            })
    }

    private fun registerMedia3Channels(
        flutterEngine: FlutterEngine,
        messenger: BinaryMessenger,
    ) {
        MethodChannel(messenger, CovePlatformChannels.secondarySubtitleData)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openEmbedded" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args == null) result.error("invalid", "缺少内封字幕参数", null)
                        else embeddedSubtitlePlayer.open(args, result)
                    }
                    "syncEmbedded" -> {
                        val id = call.argument<Number>("id")?.toInt()
                        val position = call.argument<Number>("positionMs")?.toLong()
                        if (id == null || position == null) result.error("invalid", "缺少副字幕播放位置", null)
                        else {
                            embeddedSubtitlePlayer.sync(
                                id, position,
                                (call.argument<Number>("speed") ?: 1).toFloat(),
                                call.argument<Boolean>("playing") == true,
                                call.argument<Boolean>("forceSeek") == true,
                            )
                            result.success(null)
                        }
                    }
                    "closeEmbedded" -> {
                        embeddedSubtitlePlayer.close(call.argument<Number>("id")?.toInt())
                        result.success(null)
                    }
                    "decode" -> {
                        val bytes = call.arguments as? ByteArray
                        if (bytes == null) {
                            result.error("invalid", "缺少 PGS 字幕数据", null)
                            return@setMethodCallHandler
                        }
                        secondarySubtitleExecutor.execute {
                            val decoded = runCatching { SecondaryPgsDecoder.decode(bytes) }
                            Handler(Looper.getMainLooper()).post {
                                decoded.fold(
                                    onSuccess = { result.success(it) },
                                    onFailure = { result.error("pgs_decode", it.message, null) },
                                )
                            }
                        }
                    }
                    "listVobSubTracks" -> {
                        val index = call.arguments as? ByteArray
                        if (index == null) {
                            result.error("invalid", "缺少 VobSub IDX 数据", null)
                            return@setMethodCallHandler
                        }
                        secondarySubtitleExecutor.execute {
                            val tracks = runCatching {
                                SecondaryVobSubDecoder.listTracks(index)
                            }
                            Handler(Looper.getMainLooper()).post {
                                tracks.fold(
                                    onSuccess = { result.success(it) },
                                    onFailure = { result.error("vobsub_index", it.message, null) },
                                )
                            }
                        }
                    }
                    "decodeVobSub" -> {
                        val args = call.arguments as? Map<*, *>
                        val index = args?.get("index") as? ByteArray
                        val data = args?.get("data") as? ByteArray
                        val trackIndex = (args?.get("trackIndex") as? Number)?.toInt()
                        if (index == null || data == null || trackIndex == null) {
                            result.error("invalid", "缺少 VobSub 字幕数据", null)
                            return@setMethodCallHandler
                        }
                        secondarySubtitleExecutor.execute {
                            val decoded = runCatching {
                                SecondaryVobSubDecoder.decode(index, data, trackIndex)
                            }
                            Handler(Looper.getMainLooper()).post {
                                decoded.fold(
                                    onSuccess = { result.success(it) },
                                    onFailure = { result.error("vobsub_decode", it.message, null) },
                                )
                            }
                        }
                    }
                    "readContent" -> {
                        val args = call.arguments as? Map<*, *>
                        val uri = (args?.get("uri") as? String)?.let(Uri::parse)
                        if (uri?.scheme != "content") {
                            result.error("invalid", "不是 Android 内容地址", null)
                            return@setMethodCallHandler
                        }
                        val maximumBytes = (args["maximumBytes"] as? Number)?.toLong()
                            ?: (8L * 1024 * 1024)
                        if (maximumBytes !in 1..SecondaryVobSubDecoder.maximumDataBytes.toLong()) {
                            result.error("invalid", "字幕文件大小限制无效", null)
                            return@setMethodCallHandler
                        }
                        val requestId = (args["requestId"] as? String)
                            ?: java.util.UUID.randomUUID().toString()
                        if (requestId.isBlank() || requestId.length > 128) {
                            result.error("invalid", "字幕请求标识无效", null)
                            return@setMethodCallHandler
                        }
                        val request = SubtitleContentRead(result)
                        if (subtitleContentReads.putIfAbsent(requestId, request) != null) {
                            result.error("invalid", "字幕请求已存在", null)
                            return@setMethodCallHandler
                        }
                        try {
                            request.task = subtitleContentExecutor.submit {
                                val loaded = runCatching {
                                    if (request.canceled.get()) throw IOException("字幕读取已取消")
                                    val descriptor = contentResolver.openAssetFileDescriptor(
                                        uri, "r", request.signal,
                                    ) ?: throw IOException("无法打开字幕文件")
                                    descriptor.use {
                                        val stream = it.createInputStream()
                                        request.stream.set(stream)
                                        if (request.canceled.get()) throw IOException("字幕读取已取消")
                                        stream.use { input ->
                                            val output = ByteArrayOutputStream()
                                            val buffer = ByteArray(8192)
                                            while (!request.canceled.get()) {
                                                val count = input.read(buffer)
                                                if (count < 0) break
                                                if (output.size().toLong() + count > maximumBytes) {
                                                    throw IOException("字幕文件过大")
                                                }
                                                output.write(buffer, 0, count)
                                            }
                                            if (request.canceled.get()) throw IOException("字幕读取已取消")
                                            output.toByteArray()
                                        }
                                    }
                                }
                                request.stream.set(null)
                                Handler(Looper.getMainLooper()).post {
                                    subtitleContentReads.remove(requestId, request)
                                    if (request.completed.compareAndSet(false, true)) {
                                        loaded.fold(
                                            onSuccess = { request.result.success(it) },
                                            onFailure = { request.result.error("subtitle_read", "无法读取字幕内容", null) },
                                        )
                                    }
                                }
                            }
                        } catch (_: RejectedExecutionException) {
                            subtitleContentReads.remove(requestId, request)
                            request.completed.set(true)
                            result.error("subtitle_read_busy", "字幕读取繁忙，请稍后重试", null)
                        }
                    }
                    "cancelContentRead" -> {
                        val requestId = call.argument<String>("requestId")
                        val request = requestId?.let(subtitleContentReads::remove)
                        if (request != null) cancelSubtitleContentRead(request)
                        result.success(request != null)
                    }
                    else -> result.notImplemented()
                }
            }
        EventChannel(messenger, CovePlatformChannels.secondarySubtitleEvents)
            .setStreamHandler(embeddedSubtitlePlayer)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            CovePlatformChannels.media3View,
            Media3ViewFactory(media3Player),
        )
        MethodChannel(messenger, CovePlatformChannels.media3Control)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "play" -> media3Player.play().also { result.success(null) }
                    "pause" -> media3Player.pause().also { result.success(null) }
                    "seekBy" -> {
                        val offsetMs = (call.argument<Number>("offsetMs") ?: 0).toLong()
                        media3Player.seekBy(offsetMs).also { result.success(null) }
                    }
                    "seekTo" -> {
                        val positionMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                        media3Player.seekTo(positionMs).also { result.success(null) }
                    }
                    "thumbnail" -> {
                        val positionMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                        media3Player.thumbnail(positionMs.coerceAtLeast(0), result)
                    }
                    "exportFrame" -> {
                        val positionMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                        exportFrame(positionMs.coerceAtLeast(0), result)
                    }
                    "setSeekMode" -> media3Player.setSeekMode(
                        call.argument<String>("mode") ?: "precise",
                    ).also { result.success(null) }
                    "position" -> result.success(media3Player.position())
                    "duration" -> result.success(media3Player.duration())
                    "retry" -> media3Player.retry().also { result.success(null) }
                    "recoverAfterResume" -> media3Player.recoverAfterResume()
                        .also { result.success(null) }
                    "setSpeed" -> media3Player.setSpeed(
                        call.argument<Double>("speed") ?: 1.0,
                    ).also { result.success(null) }
                    "setMusicSound" -> result.success(media3Player.setMusicSoundPreferences(
                        call.argument<Boolean>("enabled") ?: false,
                        call.argument<List<Int>>("bandGains") ?: listOf(0, 0, 0, 0, 0),
                        call.argument<Int>("bassBoost") ?: 0,
                        call.argument<Boolean>("spatialAudio") ?: false,
                        call.argument<String>("channelMode") ?: "stereo",
                        call.argument<Int>("balance") ?: 0,
                        call.argument<Int>("preampDb") ?: 0,
                        call.argument<Boolean>("skipSilence") ?: false,
                    ))
                    "setResizeMode" -> media3Player.setResizeMode(
                        call.argument<String>("mode") ?: "fit",
                    ).also { result.success(null) }
                    "setSubtitleStyle" -> media3Player.setSubtitleStyle(
                        (call.argument<Number>("scale") ?: 1.0).toFloat(),
                        call.argument<Boolean>("bold") ?: false,
                        (call.argument<Number>("bottomPadding") ?: .08).toFloat(),
                        (call.argument<Number>("topPadding") ?: .05).toFloat(),
                        (call.argument<Number>("backgroundColor") ?: 0xFF000000).toInt(),
                        (call.argument<Number>("backgroundOpacity") ?: 0).toFloat(),
                        (call.argument<Number>("delayMilliseconds") ?: 0).toLong(),
                        (call.argument<Number>("color") ?: -1).toInt(),
                        (call.argument<Number>("opacity") ?: 1.0).toFloat(),
                        (call.argument<Number>("outlineSize") ?: 2.5).toFloat(),
                        (call.argument<Number>("shadowOffset") ?: 1.0).toFloat(),
                        call.argument<String>("fontPath"),
                    ).also { result.success(null) }
                    "addSubtitle" -> media3Player.addSubtitle(
                        call.argument<String>("url") ?: "",
                        call.argument<String>("label") ?: "外挂字幕",
                        call.argument<String>("codec"),
                        call.argument<Boolean>("selectedByDefault") ?: true,
                        call.argument<Boolean>("automatic") ?: false,
                    ).also { result.success(it) }
                    "cancelPendingSubtitleSelection" -> {
                        result.success(media3Player.cancelPendingSubtitleSelection(
                            call.argument<String>("sessionId"),
                            call.argument<String>("restoreTrackId"),
                            call.argument<Boolean>("restore") ?: false,
                        ))
                    }
                    "selectTrack" -> {
                        val selected = media3Player.selectTrack(
                            call.argument<String>("type") ?: "",
                            call.argument<Int>("groupIndex") ?: -1,
                            call.argument<Int>("trackIndex") ?: -1,
                            call.argument<String>("id"),
                        )
                        if (selected) result.success(null)
                        else result.error("track_selection", "Track unavailable", null)
                    }
                    "enterPip" -> enterPip().also { result.success(null) }
                    "brightness" -> result.success(windowBrightness())
                    "setBrightness" -> {
                        val value = call.argument<Double>("value")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少亮度", null)
                        setWindowBrightness(value)
                        result.success(windowBrightness())
                    }
                    "volume" -> result.success(mediaVolume())
                    "setVolume" -> {
                        val value = call.argument<Double>("value")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少音量", null)
                        setMediaVolume(value)
                        result.success(mediaVolume())
                    }
                    "requestNotifications" -> requestNotifications().also { result.success(null) }
                    "clearStreamingCache" -> {
                        media3Player.clearStreamingCache(applicationContext, result)
                    }
                    "preload" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("invalid", "缺少预加载地址", null)
                        } else {
                            val headers = (call.argument<Map<*, *>>("headers") ?: emptyMap<Any?, Any?>())
                                .mapNotNull { (key, value) ->
                                    val name = key as? String ?: return@mapNotNull null
                                    val header = value as? String ?: return@mapNotNull null
                                    name to header
                                }
                                .toMap()
                            result.success(
                                media3Player.preload(
                                    this,
                                    url,
                                    call.argument<String>("sourceMimeType"),
                                    headers,
                                    call.argument<String>("cacheScopeKey") ?: "cove",
                                    (call.argument<Number>("maximumBytes") ?: 0).toLong(),
                                    call.argument<Boolean>("ignoreInvalidCertificates") ?: false,
                                    CoveMediaProxyRoute.fromMap(call.argument<Map<*, *>>("mediaProxyRoute")),
                                    sessionId = call.argument<String>("sessionId"),
                                    attemptId = call.argument<Number>("attemptId")?.toLong(),
                                ),
                            )
                        }
                    }
                    "cancelPreload" -> {
                        val sessionId = call.argument<String>("sessionId")
                            ?: return@setMethodCallHandler result.error("invalid", "缺少播放会话", null)
                        media3Player.cancelPreload(
                            sessionId,
                            call.argument<Number>("attemptId")?.toLong(),
                        )
                        result.success(null)
                    }
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled")
                            ?: return@setMethodCallHandler result.error(
                                "invalid",
                                "缺少屏幕常亮状态",
                                null,
                            )
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    "setAutoPictureInPicture" -> {
                        autoPictureInPicture = call.argument<Boolean>("enabled")
                            ?: return@setMethodCallHandler result.error("invalid", "Missing auto PiP state", null)
                        result.success(null)
                    }
                    "stop" -> {
                        val sessionId = call.argument<String>("sessionId")
                        media3Player.release(expectedSessionId = sessionId)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        EventChannel(messenger, CovePlatformChannels.media3Events)
            .setStreamHandler(media3Player)
    }

    private fun enterPip(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            return enterPictureInPictureMode(
                PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build(),
            )
        }
        return false
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        if (::nativePlayback.isInitialized) nativePlayback.onPictureInPictureChanged(isInPictureInPictureMode)
        if (::media3Player.isInitialized) {
            media3Player.emitPictureInPictureState(isInPictureInPictureMode)
        }
    }

    private fun openExternalVideoPlayer(url: String): Boolean {
        val source = Uri.parse(url)
        if (source.scheme !in setOf("http", "https")) return false
        val playerIntent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(source, "video/*")
        return try {
            startActivity(Intent.createChooser(playerIntent, "选择播放器"))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun startCastPlayback(call: MethodCall): Boolean {
        val requestId = call.argument<String>("requestId")?.trim() ?: return false
        if (requestId.isEmpty()) return false
        val url = call.argument<String>("url")?.trim() ?: return false
        val source = Uri.parse(url)
        if (source.scheme !in setOf("http", "https")) return false
        val title = call.argument<String>("title")?.trim().orEmpty()
        if (title.isEmpty()) return false
        val request = CastPlaybackRequest(
            requestId = requestId,
            url = url,
            title = title,
            subtitle = call.argument<String>("subtitle")?.trim()?.takeIf { it.isNotEmpty() },
            artworkUrl = call.argument<String>("artworkUrl")?.trim()?.takeIf { it.isNotEmpty() },
            startPositionMs = call.argument<Number>("startPositionMs")?.toLong()?.coerceAtLeast(0) ?: 0L,
        )
        if (!ensureCastInitialized()) return false
        val initializedCastContext = castContext ?: return false
        activeCastPlayback = request
        return try {
            val session = initializedCastContext.sessionManager.currentCastSession
            if (session?.isConnected == true) {
                castPlaybackAwaitingSelection = null
                pendingCastPlayback = request
                emitCastEvent("connected", request)
                loadPendingCastPlayback(session)
                true
            } else {
                castPlaybackAwaitingSelection = request
                val hasTarget = castRouter?.routes?.any { route ->
                    !route.isDefault && route.isEnabled && route.matchesSelector(castRouteSelector)
                } == true
                emitCastEvent(if (hasTarget) "selecting" else "no_targets", request)
                showCastDeviceChooser()
                true
            }
        } catch (_: Exception) {
            castPlaybackAwaitingSelection = null
            pendingCastPlayback = null
            emitCastEvent("connect_failed", request)
            false
        }
    }

    fun onCastChooserDismissed() {
        val request = castPlaybackAwaitingSelection ?: return
        castPlaybackAwaitingSelection = null
        emitCastEvent("cancelled", request)
    }

    private fun emitCastEvent(type: String, request: CastPlaybackRequest, code: Int? = null) {
        val event = mapOf(
            "type" to type,
            "requestId" to request.requestId,
            "code" to code,
        )
        runOnUiThread {
            lastCastEvent = event
            castEventSink?.success(event)
        }
    }

    private fun ensureCastInitialized(): Boolean {
        if (castUnavailable) return false
        if (castContext != null && castRouter != null) return true
        return try {
            val initializedCastContext = CastContext.getSharedInstance(applicationContext)
            val initializedCastRouter = MediaRouter.getInstance(this)
            castContext = initializedCastContext
            castRouter = initializedCastRouter
            initializedCastContext.sessionManager.addSessionManagerListener(
                castSessionListener,
                CastSession::class.java,
            )
            initializedCastRouter.addCallback(castRouteSelector, castRouteCallback)
            true
        } catch (_: Exception) {
            releaseCastResources()
            castUnavailable = true
            false
        }
    }

    private fun releaseCastResources() {
        val initializedCastContext = castContext
        castContext = null
        if (initializedCastContext != null) {
            try {
                initializedCastContext.sessionManager.removeSessionManagerListener(
                    castSessionListener,
                    CastSession::class.java,
                )
            } catch (_: Exception) {
                // Cast is optional; cleanup failures must not terminate the activity.
            }
        }
        val initializedCastRouter = castRouter
        castRouter = null
        if (initializedCastRouter != null) {
            try {
                initializedCastRouter.removeCallback(castRouteCallback)
            } catch (_: Exception) {
                // Cast is optional; cleanup failures must not terminate the activity.
            }
        }
        pendingCastPlayback = null
        castPlaybackAwaitingSelection = null
        activeCastPlayback = null
        lastCastEvent = null
        castEventSink = null
    }

    private fun showCastDeviceChooser() {
        if (supportFragmentManager.findFragmentByTag("cove_cast_chooser") != null) return
        CoveCastChooserDialogFragment().apply {
            routeSelector = castRouteSelector
            show(supportFragmentManager, "cove_cast_chooser")
        }
    }

    private fun loadPendingCastPlayback(session: CastSession) {
        val request = pendingCastPlayback ?: activeCastPlayback ?: return
        activeCastPlayback = request
        pendingCastPlayback = null
        val metadata = MediaMetadata(MediaMetadata.MEDIA_TYPE_MOVIE).apply {
            putString(MediaMetadata.KEY_TITLE, request.title)
            request.subtitle?.let { putString(MediaMetadata.KEY_SUBTITLE, it) }
            request.artworkUrl?.let { addImage(WebImage(Uri.parse(it))) }
        }
        val media = MediaInfo.Builder(request.url)
            .setStreamType(MediaInfo.STREAM_TYPE_BUFFERED)
            .setContentType("video/mp4")
            .setMetadata(metadata)
            .build()
        val loadRequest = MediaLoadRequestData.Builder()
            .setMediaInfo(media)
            .setAutoplay(true)
            .setCurrentTime(request.startPositionMs)
            .build()
        val client = session.remoteMediaClient
        if (client == null) {
            emitCastEvent("load_failed", request)
            return
        }
        emitCastEvent("loading", request)
        client.load(loadRequest).setResultCallback { result ->
            val status = result.status
            when {
                status.isSuccess -> emitCastEvent("loaded", request)
                status.statusCode == CastStatusCodes.AUTHENTICATION_FAILED ->
                    emitCastEvent("authentication_failed", request, status.statusCode)
                else -> emitCastEvent("load_failed", request, status.statusCode)
            }
        }
    }

    private fun playerDeviceStatus(): Map<String, Any?> {
        val battery = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
        val batteryPercent = if (level >= 0 && scale > 0) {
            (level * 100) / scale
        } else {
            null
        }
        val batteryStatus = battery?.getIntExtra(BatteryManager.EXTRA_STATUS, -1) ?: -1
        val isCharging = batteryStatus == BatteryManager.BATTERY_STATUS_CHARGING ||
            batteryStatus == BatteryManager.BATTERY_STATUS_FULL

        val now = SystemClock.elapsedRealtime()
        val receivedBytes = TrafficStats.getUidRxBytes(Process.myUid())
        val previousBytes = deviceStatusLastRxBytes
        val previousSample = deviceStatusLastSampleMs
        val receiveBytesPerSecond = if (
            receivedBytes != TrafficStats.UNSUPPORTED.toLong() &&
                previousBytes != null &&
                previousSample != null &&
                now > previousSample
        ) {
            ((receivedBytes - previousBytes).coerceAtLeast(0) * 1000) /
                (now - previousSample)
        } else {
            null
        }
        if (receivedBytes != TrafficStats.UNSUPPORTED.toLong()) {
            deviceStatusLastRxBytes = receivedBytes
            deviceStatusLastSampleMs = now
        }
        val connectivity = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
        val capabilities = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
        val networkType = when {
            capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true -> "wifi"
            capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) == true -> "cellular"
            else -> "other"
        }
        return mapOf(
            "batteryPercent" to batteryPercent,
            "isCharging" to isCharging,
            "receiveBytesPerSecond" to receiveBytesPerSecond,
            "networkType" to networkType,
        )
    }

    private fun windowBrightness(): Double {
        val brightness = window.attributes.screenBrightness
        return if (brightness in 0f..1f) brightness.toDouble() else .5
    }

    private fun setWindowBrightness(value: Double) {
        window.attributes = window.attributes.apply {
            screenBrightness = value.coerceIn(.05, 1.0).toFloat()
        }
    }

    private fun mediaVolume(): Double {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val maximum = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        return if (maximum > 0) {
            audio.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / maximum
        } else {
            0.0
        }
    }

    private fun setMediaVolume(value: Double) {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val maximum = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        audio.setStreamVolume(
            AudioManager.STREAM_MUSIC,
            (value.coerceIn(0.0, 1.0) * maximum).toInt(),
            0,
        )
    }

    private fun requestNotifications() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(this, arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    private fun previousAbnormalExit(): Map<String, Any>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val latest = activityManager
            .getHistoricalProcessExitReasons(packageName, 0, 8)
            .filter { exitInfo ->
                exitInfo.reason == ApplicationExitInfo.REASON_CRASH ||
                    exitInfo.reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
                    exitInfo.reason == ApplicationExitInfo.REASON_ANR
            }
            .maxByOrNull { it.timestamp }
            ?: return null
        val reason = when (latest.reason) {
            ApplicationExitInfo.REASON_CRASH -> "crash"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "nativeCrash"
            ApplicationExitInfo.REASON_ANR -> "anr"
            else -> return null
        }
        return mapOf(
            "timestampMs" to latest.timestamp,
            "reason" to reason,
        )
    }

    override fun onDestroy() {
        widgetRuntimes.forEach { it.dispose() }
        mediaOpenChannel?.setMethodCallHandler(null)
        mediaOpenChannel = null
        mediaOpenExecutor.shutdown()
        if (::nativePlayback.isInitialized) nativePlayback.release()
        localThumbnailExecutor.shutdown()
        secondarySubtitleExecutor.shutdown()
        subtitleContentReads.values.toList().forEach(::cancelSubtitleContentRead)
        subtitleContentReads.clear()
        subtitleContentExecutor.shutdownNow()
        subtitleContentCancelExecutor.shutdown()
        if (this::media3Player.isInitialized) embeddedSubtitlePlayer.close(null)
        cancelFrameExport()
        pendingTextDocumentResult?.success("cancelled")
        pendingTextDocumentResult = null
        pendingTextDocumentContent = null
        releaseCastResources()
        dlnaMulticastLock?.takeIf { it.isHeld }?.release()
        dlnaMulticastLock = null
        if (::media3Player.isInitialized) {
            media3Player.setFrameExportCancellationListener(null)
            media3Player.release()
        }
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    private fun exportTextDocument(
        call: MethodCall,
        result: MethodChannel.Result,
        mimeType: String,
        defaultFileName: String,
    ) {
        if (pendingTextDocumentResult != null) {
            result.success("in_progress")
            return
        }
        val content = call.argument<String>("content")
        if (content == null) {
            result.success("failed")
            return
        }
        pendingTextDocumentResult = result
        pendingTextDocumentContent = content
        val filename = call.argument<String>("fileName")?.trim().orEmpty()
            .ifEmpty { defaultFileName }
        val documentIntent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mimeType)
            .putExtra(Intent.EXTRA_TITLE, filename)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        try {
            startActivityForResult(documentIntent, textDocumentRequestCode)
        } catch (error: Exception) {
            pendingTextDocumentResult = null
            pendingTextDocumentContent = null
            result.success("failed")
        }
    }

    private fun exportFrame(positionMs: Long, result: MethodChannel.Result) {
        if (frameExportInProgress) {
            result.success("in_progress")
            return
        }
        frameExportInProgress = true
        activeFrameExportResult = result
        val generation = ++frameExportGeneration
        try {
            media3Player.exportFrame(positionMs) { decoded ->
                runOnUiThread {
                    if (generation != frameExportGeneration || isFinishing || isDestroyed) {
                        decoded.bitmap?.recycle()
                        if (generation == frameExportGeneration && (isFinishing || isDestroyed)) {
                            finishFrameExport("cancelled")
                        }
                        return@runOnUiThread
                    }
                    when (decoded.status) {
                        FrameExportStatus.READY -> {
                            val bitmap = decoded.bitmap
                            if (bitmap == null) {
                                finishFrameExport("failed")
                            } else {
                                pendingFrameExport = PendingFrameExport(bitmap)
                                try {
                                    launchFrameDocument(suggestedFrameFilename())
                                } catch (error: Exception) {
                                    finishFrameExport("failed")
                                }
                            }
                        }
                        FrameExportStatus.UNSUPPORTED,
                        FrameExportStatus.FAILED,
                        -> {
                            decoded.bitmap?.recycle()
                            finishFrameExport(decoded.status.wireValue)
                        }
                    }
                }
            }
        } catch (error: Exception) {
            finishFrameExport("failed")
        }
    }

    private fun exportRenderedFrame(bytes: ByteArray, result: MethodChannel.Result) {
        if (frameExportInProgress) {
            result.success("in_progress")
            return
        }
        val bitmap = android.graphics.BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        if (bitmap == null) {
            result.success("failed")
            return
        }
        frameExportInProgress = true
        activeFrameExportResult = result
        pendingFrameExport = PendingFrameExport(bitmap)
        try {
            launchFrameDocument(suggestedFrameFilename())
        } catch (error: Exception) {
            finishFrameExport("failed")
        }
    }

    private fun suggestedFrameFilename(): String {
        val timestamp = SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US).format(Date())
        return "CovePlayer-frame-$timestamp.png"
    }

    private fun cancelFrameExport() {
        frameExportGeneration += 1
        finishFrameExport("cancelled")
    }

    private fun finishFrameExport(status: String) {
        val result = activeFrameExportResult
        activeFrameExportResult = null
        clearFrameExport()
        result?.success(status)
    }

    private fun clearFrameExport() {
        pendingFrameExport?.bitmap?.recycle()
        pendingFrameExport = null
        frameExportInProgress = false
    }
}

class CoveCastChooserDialogFragment : MediaRouteChooserDialogFragment() {
    override fun onDismiss(dialog: DialogInterface) {
        (activity as? MainActivity)?.onCastChooserDismissed()
        super.onDismiss(dialog)
    }
}
