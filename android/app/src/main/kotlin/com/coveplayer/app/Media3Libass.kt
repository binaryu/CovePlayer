package com.coveplayer.app

import android.content.Context
import android.util.Log
import android.view.ViewGroup
import android.widget.FrameLayout
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.Tracks
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.extractor.DefaultExtractorsFactory
import androidx.media3.extractor.ExtractorsFactory
import androidx.media3.extractor.mkv.MatroskaExtractor
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.ui.PlayerView
import io.github.peerless2012.ass.media.AssHandler
import io.github.peerless2012.ass.media.extractor.AssMatroskaExtractor
import io.github.peerless2012.ass.media.factory.AssRenderersFactory
import io.github.peerless2012.ass.media.parser.AssSubtitleParserFactory
import io.github.peerless2012.ass.media.type.AssRenderType
import io.github.peerless2012.ass.media.widget.AssSubtitleTextureView
import java.io.File

@UnstableApi
internal class Media3Libass(
    private val context: Context,
    private val policy: NativeSubtitlePlaybackPolicy,
) {
    private val handler = AssHandler(AssRenderType.OVERLAY_OPEN_GL)
    private val assParserFactory = AssSubtitleParserFactory(handler)
    private var overlay: AssSubtitleTextureView? = null
    private var customFontPath = policy.customFontPath
    private var selectedSidecar = false
    private var manualOffsetUs = 0L
    private var hlsOffsetUs = 0L

    @Volatile
    private var renderOffsetUs = 0L

    @Volatile
    private var fontScale = 1f

    val subtitleParserFactory: SubtitleParser.Factory = object : SubtitleParser.Factory {
        override fun supportsFormat(format: Format): Boolean =
            CoveSubtitleParserFactory.supportsFormat(format)

        override fun getCueReplacementBehavior(format: Format): Int =
            CoveSubtitleParserFactory.getCueReplacementBehavior(format)

        override fun create(format: Format): SubtitleParser {
            if (format.sampleMimeType != MimeTypes.TEXT_SSA &&
                format.sampleMimeType != "text/x-ass"
            ) {
                return CoveSubtitleParserFactory.create(format)
            }
            if (!handler.hasTracks()) {
                addFontFromAsset(policy.fallbackFontAsset)
                customFontPath?.let(::addFontFromFile)
            }
            val assFormat = if (format.sampleMimeType == MimeTypes.TEXT_SSA) format else {
                format.buildUpon().setSampleMimeType(MimeTypes.TEXT_SSA).build()
            }
            return assParserFactory.create(assFormat)
        }
    }

    fun extractorsFactory(): ExtractorsFactory {
        val defaults = DefaultExtractorsFactory().setSubtitleParserFactory(subtitleParserFactory)
        return ExtractorsFactory {
            defaults.createExtractors().apply {
                forEachIndexed { index, extractor ->
                    if (extractor is MatroskaExtractor) {
                        this[index] = AssMatroskaExtractor(subtitleParserFactory, handler)
                    }
                }
            }
        }
    }

    fun renderersFactory(delegate: RenderersFactory): RenderersFactory =
        AssRenderersFactory(handler, delegate)

    fun init(player: ExoPlayer) {
        handler.renderCallback = { it?.setFontScale(fontScale) }
        handler.init(player)
    }

    fun attach(view: PlayerView, scale: Float) {
        detach()
        setFontScale(scale)
        val subtitleView = view.subtitleView ?: return
        val texture = AssSubtitleTextureView(view.context, handler)
        subtitleView.addView(
            texture,
            FrameLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        overlay = texture
        handler.videoTimeCallback = { timeUs -> texture.requestRender(timeUs - renderOffsetUs) }
        refresh()
    }

    fun detach() {
        handler.videoTimeCallback = null
        overlay?.let { (it.parent as? ViewGroup)?.removeView(it) }
        overlay = null
    }

    fun updateTracks(tracks: Tracks) {
        selectedSidecar = tracks.groups.asSequence()
            .filter { it.type == C.TRACK_TYPE_TEXT && it.isSelected }
            .flatMap { group ->
                (0 until group.length).asSequence()
                    .filter { group.isTrackSelected(it) }
                    .map { group.getTrackFormat(it) }
            }
            .any { it.id?.substringAfterLast(':')?.startsWith("sidecar-") == true }
        updateRenderOffset()
    }

    fun setOffsets(manualUs: Long, hlsUs: Long) {
        manualOffsetUs = manualUs
        hlsOffsetUs = hlsUs
        updateRenderOffset()
    }

    fun setFontScale(scale: Float) {
        fontScale = scale
        handler.render?.setFontScale(scale)
        refresh()
    }

    fun setCustomFontPath(path: String?) {
        if (customFontPath == path) return
        customFontPath = path
        if (handler.hasTracks() && path != null) addFontFromFile(path)
    }

    private fun addFontFromFile(path: String) {
        val file = File(path)
        try {
            handler.addFont(file.name, file.readBytes())
        } catch (error: Exception) {
            Log.w("Media3Libass", "无法加载字幕字体", error)
        }
    }

    fun release() {
        detach()
        handler.renderCallback = null
        handler.release()
    }

    private fun addFontFromAsset(path: String) {
        try {
            context.assets.open("flutter_assets/$path").use {
                handler.addFont(path.substringAfterLast('/'), it.readBytes())
            }
        } catch (error: Exception) {
            Log.w("Media3Libass", "无法加载字幕默认字体", error)
        }
    }

    private fun updateRenderOffset() {
        // libass 直接读取提取阶段的原始时间，需与 Cove 的字幕采样偏移保持一致。
        renderOffsetUs = manualOffsetUs + if (selectedSidecar) hlsOffsetUs else 0L
        refresh()
    }

    private fun refresh() {
        if (handler.videoTime >= 0) {
            overlay?.requestRender(handler.videoTime - renderOffsetUs)
        }
    }
}
