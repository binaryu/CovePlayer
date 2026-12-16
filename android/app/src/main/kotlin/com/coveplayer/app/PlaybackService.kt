package com.coveplayer.app

import android.app.PendingIntent
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import org.json.JSONObject

class PlaybackService : MediaSessionService() {
    private var session: MediaSession? = null
    private var reporter: PlaybackReporter? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        refreshSession()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        refreshSession()
        return super.onStartCommand(intent, flags, startId)
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? = session

    override fun onDestroy() {
        reporter?.stop(reportStopped = true)
        reporter = null
        releaseSession()
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun refreshSession() {
        val player = activePlayer ?: run {
            stopSelf()
            return
        }
        if (session?.player !== player) {
            releaseSession()
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            val sessionActivity = launchIntent?.let {
                PendingIntent.getActivity(
                    this,
                    0,
                    it,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
            }
            val builder = MediaSession.Builder(this, player)
            if (sessionActivity != null) builder.setSessionActivity(sessionActivity)
            session = builder.build()
            addSession(session!!)
        }
        val context = activeContext ?: run {
            reporter?.stop(reportStopped = true)
            reporter = null
            return
        }
        if (reporter?.context != context ||
            reporter?.player !== player ||
            reporter?.isStopped == true
        ) {
            reporter?.stop(reportStopped = true)
            reporter = PlaybackReporter(player, context).also { it.start() }
        }
    }

    private fun releaseSession() {
        session?.let {
            removeSession(it)
            it.release()
        }
        session = null
    }

    /** Ends the current report before the player is released by MainActivity. */
    private fun stopPlayback(expectedPlayer: Player?) {
        if (expectedPlayer != null && activePlayer !== expectedPlayer) return
        reporter?.stop(reportStopped = true)
        reporter = null
        releaseSession()
        stopSelf()
    }

    private class PlaybackReporter(
        val player: Player,
        val context: PlaybackReportContext,
    ) : Player.Listener {
        private val handler = Handler(Looper.getMainLooper())
        private var started = false
        private var stopped = false
        val isStopped: Boolean
            get() = stopped
        private val executor = Executors.newSingleThreadExecutor()
        private val progressTask = object : Runnable {
            override fun run() {
                report("/Progress", isPaused = !player.isPlaying)
                handler.postDelayed(this, PROGRESS_INTERVAL_MS)
            }
        }

        fun start() {
            player.addListener(this)
            if (player.playbackState == Player.STATE_READY) reportStart()
        }

        fun stop(reportStopped: Boolean) {
            handler.removeCallbacks(progressTask)
            player.removeListener(this)
            if (reportStopped) reportStopped()
            executor.shutdown()
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            if (playbackState == Player.STATE_READY) reportStart()
            if (playbackState == Player.STATE_ENDED) reportStopped()
        }

        private fun reportStart() {
            if (started) return
            started = true
            report("")
            handler.postDelayed(progressTask, PROGRESS_INTERVAL_MS)
        }

        private fun reportStopped() {
            if (!started || stopped) return
            stopped = true
            handler.removeCallbacks(progressTask)
            report("/Stopped")
        }

        private fun report(endpoint: String, isPaused: Boolean? = null) {
            if (!started || stopped && endpoint != "/Stopped") return
            val positionTicks = player.currentPosition.coerceAtLeast(0) * 10_000
            val body = JSONObject().apply {
                put("ItemId", context.itemId)
                if (context.mediaSourceId.isNotEmpty()) put("MediaSourceId", context.mediaSourceId)
                if (context.playSessionId.isNotEmpty()) put("PlaySessionId", context.playSessionId)
                if (context.liveStreamId.isNotEmpty()) put("LiveStreamId", context.liveStreamId)
                put("PositionTicks", positionTicks)
                if (endpoint != "/Stopped") put("PlayMethod", context.playMethod)
                if (endpoint.isEmpty()) put("CanSeek", player.isCurrentMediaItemSeekable)
                if (endpoint == "/Progress") put("EventName", "timeupdate")
                selectedStreamIndex(C.TRACK_TYPE_AUDIO, context.audioStreams)?.let {
                    put("AudioStreamIndex", it)
                }
                selectedStreamIndex(C.TRACK_TYPE_TEXT, context.subtitleStreams)?.let {
                    put("SubtitleStreamIndex", it)
                }
                if (isPaused != null) put("IsPaused", isPaused)
            }.toString()
            executor.execute {
                repeat(MAX_REPORT_ATTEMPTS) { attempt ->
                    var result: Result<Int>? = null
                    for ((index, url) in reportUrls(context).withIndex()) {
                        val candidate = postReport(url, endpoint, body)
                        result = candidate
                        val code = candidate.getOrNull()
                        if (code != null && code in 200..299) return@execute
                        if (index == 0 && reportUrls(context).size > 1 &&
                            (code == null || code in ROUTE_FALLBACK_CODES)
                        ) {
                            continue
                        }
                        break
                    }
                    val code = result?.getOrNull()
                    val retryable = code == null || code == 429 || code >= 500
                    if (!retryable || attempt == MAX_REPORT_ATTEMPTS - 1) {
                        Log.w(
                            TAG,
                            "Playback report $endpoint failed: ${code ?: result?.exceptionOrNull()?.javaClass?.simpleName}",
                        )
                        return@execute
                    }
                    Thread.sleep(REPORT_RETRY_DELAY_MS * (attempt + 1))
                }
            }
        }

        private fun reportUrls(context: PlaybackReportContext): List<String> {
            val root = context.serverUrl.trimEnd('/')
            if (!context.isEmby || root.lowercase().endsWith("/emby")) return listOf(root)
            return listOf(root, "$root/emby")
        }

        private fun postReport(url: String, endpoint: String, body: String): Result<Int> = runCatching {
            val connection = (URL("$url/Sessions/Playing$endpoint").openConnection() as HttpURLConnection)
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = REQUEST_TIMEOUT_MS
                connection.readTimeout = REQUEST_TIMEOUT_MS
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.setRequestProperty("User-Agent", CoveNetworkPolicy.USER_AGENT)
                connection.setRequestProperty("X-Emby-Token", context.token)
                connection.setRequestProperty(
                    "X-Emby-Authorization",
                    "MediaBrowser Client=\"CovePlayer\", Device=\"Android\", DeviceId=\"${context.deviceId}\", Version=\"0.1.0\"",
                )
                connection.outputStream.bufferedWriter().use { it.write(body) }
                connection.responseCode
            } finally {
                connection.disconnect()
            }
        }

        private fun selectedStreamIndex(
            trackType: Int,
            streams: List<ReportableMediaStream>,
        ): Int? {
            val format = player.currentTracks.groups
                .firstOrNull { it.type == trackType }
                ?.let { group ->
                    (0 until group.length)
                        .firstOrNull(group::isTrackSelected)
                        ?.let(group::getTrackFormat)
                }
                ?: return null
            return streams.firstOrNull { stream ->
                stream.language == format.language ||
                    (!stream.label.isNullOrBlank() && stream.label == format.label)
            }?.index
        }

        private companion object {
            const val PROGRESS_INTERVAL_MS = 5_000L
            const val REQUEST_TIMEOUT_MS = 10_000
            const val MAX_REPORT_ATTEMPTS = 3
            const val REPORT_RETRY_DELAY_MS = 1_000L
            const val TAG = "CovePlayer"
            val ROUTE_FALLBACK_CODES = setOf(301, 302, 307, 308, 404, 405, 501)
        }
    }

    companion object {
        private var activePlayer: Player? = null
        private var activeContext: PlaybackReportContext? = null
        private var instance: PlaybackService? = null

        fun intent(context: android.content.Context) = Intent(context, PlaybackService::class.java)

        fun start(
            context: android.content.Context,
            player: Player,
            reportContext: PlaybackReportContext? = null,
        ) {
            activePlayer = player
            activeContext = reportContext
            context.startService(intent(context))
        }

        fun stop(context: android.content.Context, player: Player? = null) {
            if (player != null && activePlayer !== player) return
            val service = instance
            service?.stopPlayback(player)
            activePlayer = null
            activeContext = null
            if (service == null) context.stopService(intent(context))
        }
    }
}

data class ReportableMediaStream(
    val index: Int,
    val label: String?,
    val language: String?,
)

data class PlaybackReportContext(
    val serverUrl: String,
    val isEmby: Boolean,
    val token: String,
    val deviceId: String,
    val itemId: String,
    val mediaSourceId: String,
    val playSessionId: String,
    val playMethod: String,
    val liveStreamId: String,
    val audioStreams: List<ReportableMediaStream>,
    val subtitleStreams: List<ReportableMediaStream>,
)
