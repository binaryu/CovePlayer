package com.coveplayer.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.Uri
import android.os.Looper
import android.os.Build
import android.util.Log
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.common.SimpleBasePlayer
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.FutureCallback
import com.google.common.util.concurrent.ListenableFuture
import com.google.common.util.concurrent.MoreExecutors
import com.google.common.util.concurrent.SettableFuture
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** 只向系统发布 Flutter 内核的状态，服务器进度仍由 Dart 上报。 */
internal class NativePlaybackBridge(
    private val context: Context,
    messenger: BinaryMessenger,
    private val enterPip: () -> Boolean,
    private val exportImage: (ByteArray, MethodChannel.Result) -> Unit,
) {
    private val channel = MethodChannel(messenger, CovePlatformChannels.nativePlayback)
    private val audioManager = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var player: SessionPlayer? = null
    private var sessionId: String? = null
    private var hasFocus = false
    private var resumeAfterFocus = false
    private var receiverRegistered = false
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(android.media.AudioAttributes.Builder()
            .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
            .setContentType(android.media.AudioAttributes.CONTENT_TYPE_MOVIE).build())
        .setOnAudioFocusChangeListener { change ->
            if (player == null) return@setOnAudioFocusChangeListener
            when (change) {
                AudioManager.AUDIOFOCUS_GAIN -> {
                    hasFocus = true
                    if (resumeAfterFocus) dispatchCommand("play")
                    resumeAfterFocus = false
                }
                AudioManager.AUDIOFOCUS_LOSS, AudioManager.AUDIOFOCUS_LOSS_TRANSIENT,
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                    hasFocus = false
                    resumeAfterFocus = change != AudioManager.AUDIOFOCUS_LOSS &&
                        (resumeAfterFocus || player?.isPlaying == true)
                    dispatchCommand("pause", automatic = true)
                }
            }
        }.build()
    private val noisyReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == AudioManager.ACTION_AUDIO_BECOMING_NOISY) {
                resumeAfterFocus = false
                dispatchCommand("pause")
            }
        }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "attach" -> {
                        releaseSession()
                        sessionId = call.argument<String>("sessionId")
                        val metadata = MediaMetadata.Builder()
                            .setTitle(call.argument<String>("title"))
                            .setSubtitle(call.argument<String>("subtitle"))
                            .setArtworkUri(call.argument<String>("artworkUri")?.let(Uri::parse))
                            .build()
                        player = SessionPlayer(metadata)
                        if (call.argument<Boolean>("mediaSessionEnabled") == true) {
                            PlaybackService.start(context, player!!)
                        }
                        val filter = IntentFilter(AudioManager.ACTION_AUDIO_BECOMING_NOISY)
                        if (Build.VERSION.SDK_INT >= 33) {
                            context.registerReceiver(noisyReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
                        } else {
                            context.registerReceiver(noisyReceiver, filter)
                        }
                        receiverRegistered = true
                        val granted = requestFocus()
                        if (!granted) releaseSession()
                        result.success(granted)
                    }
                    "snapshot" -> {
                        if (call.argument<String>("sessionId") == sessionId) {
                            player?.update(call.arguments as Map<*, *>)
                        }
                        result.success(null)
                    }
                    "requestFocus" -> result.success(
                        call.argument<String>("sessionId") == sessionId && player != null && requestFocus())
                    "pauseRequested" -> {
                        if (call.argument<String>("sessionId") == sessionId) resumeAfterFocus = false
                        result.success(null)
                    }
                    "enterPip" -> result.success(
                        call.argument<String>("sessionId") == sessionId && player != null && enterPip())
                    "exportImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) result.error("image", "Missing image data", null)
                        else exportImage(bytes, result)
                    }
                    "detach" -> {
                        if (call.argument<String>("sessionId") == sessionId) releaseSession()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("native_playback", error.message, null)
            }
        }
    }

    private fun requestFocus(): Boolean {
        if (hasFocus) return true
        hasFocus = audioManager.requestAudioFocus(focus) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        return hasFocus
    }

    private fun command(command: String, positionMs: Long? = null, automatic: Boolean = false): ListenableFuture<Void> {
        val id = sessionId ?: return Futures.immediateFailedFuture(IllegalStateException("No active playback session"))
        val completion = SettableFuture.create<Void>()
        channel.invokeMethod("command", mapOf(
            "sessionId" to id, "command" to command, "positionMs" to positionMs, "automatic" to automatic,
        ), object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (sessionId == id) completion.set(null) else completion.cancel(false)
            }
            override fun error(code: String, message: String?, details: Any?) {
                completion.setException(IllegalStateException("Native playback command failed: $code"))
            }
            override fun notImplemented() {
                completion.setException(UnsupportedOperationException("Native playback command is unavailable"))
            }
        })
        return completion
    }

    private fun dispatchCommand(command: String, automatic: Boolean = false) {
        Futures.addCallback(command(command, automatic = automatic), object : FutureCallback<Void> {
            override fun onSuccess(result: Void?) {}
            override fun onFailure(error: Throwable) {
                Log.e("CoveNativePlayback", "System command failed: $command", error)
            }
        }, MoreExecutors.directExecutor())
    }

    fun onPictureInPictureChanged(enabled: Boolean) {
        val id = sessionId ?: return
        channel.invokeMethod("pip", mapOf("sessionId" to id, "enabled" to enabled))
    }

    private fun releaseSession() {
        val previous = player
        player = null
        sessionId = null
        if (previous != null) {
            PlaybackService.stop(context, previous)
            previous.release()
        }
        if (receiverRegistered) {
            context.unregisterReceiver(noisyReceiver)
            receiverRegistered = false
        }
        audioManager.abandonAudioFocusRequest(focus)
        hasFocus = false
        resumeAfterFocus = false
    }

    fun release() {
        releaseSession()
        channel.setMethodCallHandler(null)
    }

    private inner class SessionPlayer(private val metadata: MediaMetadata) : SimpleBasePlayer(Looper.getMainLooper()) {
        private var values: Map<*, *> = emptyMap<Any, Any>()

        fun update(snapshot: Map<*, *>) { values = snapshot; invalidateState() }

        override fun getState(): State {
            val duration = (values["durationMs"] as? Number)?.toLong() ?: 0L
            val position = (values["positionMs"] as? Number)?.toLong() ?: 0L
            val item = MediaItemData.Builder(sessionId ?: "mdk")
                .setMediaItem(MediaItem.Builder().setMediaMetadata(metadata).build())
                .setMediaMetadata(metadata)
                .setIsSeekable(duration > 0)
                .setDurationUs(if (duration > 0) duration * 1000 else C.TIME_UNSET)
                .build()
            return State.Builder()
                .setAvailableCommands(Player.Commands.Builder().addAll(
                    Player.COMMAND_PLAY_PAUSE, Player.COMMAND_STOP,
                    Player.COMMAND_SEEK_IN_CURRENT_MEDIA_ITEM,
                    Player.COMMAND_GET_CURRENT_MEDIA_ITEM, Player.COMMAND_GET_TIMELINE,
                    Player.COMMAND_GET_METADATA).build())
                .setPlaylist(listOf(item))
                .setCurrentMediaItemIndex(0)
                .setContentPositionMs(position)
                .setContentBufferedPositionMs { (values["bufferedPositionMs"] as? Number)?.toLong() ?: position }
                .setPlayWhenReady(values["playing"] == true, Player.PLAY_WHEN_READY_CHANGE_REASON_USER_REQUEST)
                .setPlaybackState(if (values["buffering"] == true) Player.STATE_BUFFERING else Player.STATE_READY)
                .build()
        }

        override fun handleSetPlayWhenReady(playWhenReady: Boolean): ListenableFuture<*> {
            resumeAfterFocus = false
            return command(if (playWhenReady) "play" else "pause")
        }

        override fun handleSeek(mediaItemIndex: Int, positionMs: Long, seekCommand: Int): ListenableFuture<*> {
            return command("seekTo", positionMs)
        }

        override fun handleStop(): ListenableFuture<*> {
            return command("stop")
        }
    }
}
