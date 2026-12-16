package com.coveplayer.app

import android.content.Context
import android.os.Handler
import androidx.media3.decoder.ffmpeg.FfmpegAudioRenderer
import androidx.media3.decoder.ffmpeg.FfmpegLibrary
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.Renderer
import androidx.media3.exoplayer.audio.AudioRendererEventListener
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.mediacodec.MediaCodecSelector
import androidx.media3.common.util.UnstableApi
import java.util.ArrayList

/**
 * 在系统 MediaCodec 之外提供 Media3 FFmpeg 音频回退。
 *
 * 只手动加入音频扩展，避免该 AAR 内实验性视频渲染器改变 Cove 现有的视频路径。
 */
@UnstableApi
internal class Media3FfmpegRenderersFactory(
    context: Context,
    private val audioDecoderPreference: String,
) : DefaultRenderersFactory(context) {
    override fun buildAudioRenderers(
        context: Context,
        extensionRendererMode: Int,
        mediaCodecSelector: MediaCodecSelector,
        enableDecoderFallback: Boolean,
        audioSink: AudioSink,
        eventHandler: Handler,
        eventListener: AudioRendererEventListener,
        out: ArrayList<Renderer>,
    ) {
        val ffmpegAvailable = FfmpegLibrary.isAvailable()
        val preferSoftware = audioDecoderPreference == "preferSoftware"
        if (ffmpegAvailable && preferSoftware) {
            out.add(FfmpegAudioRenderer(eventHandler, eventListener, audioSink))
        }

        // 禁止父类自动插入 AAR 中的其他扩展，保留 Cove 当前的视频渲染顺序。
        super.buildAudioRenderers(
            context,
            EXTENSION_RENDERER_MODE_OFF,
            mediaCodecSelector,
            enableDecoderFallback,
            audioSink,
            eventHandler,
            eventListener,
            out,
        )

        if (ffmpegAvailable && !preferSoftware) {
            out.add(FfmpegAudioRenderer(eventHandler, eventListener, audioSink))
        }
    }
}
