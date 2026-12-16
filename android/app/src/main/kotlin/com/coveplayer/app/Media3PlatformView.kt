package com.coveplayer.app

import android.content.Context
import androidx.media3.common.util.UnstableApi
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import androidx.media3.ui.PlayerView

@UnstableApi
internal class Media3ViewFactory(
    private val media3Player: Media3Player,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val parameters = args as? Map<*, *> ?: emptyMap<String, Any>()
        val url = parameters["url"] as? String ?: ""
        val itemId = parameters["itemId"] as? String ?: ""
        val sessionId = parameters["sessionId"] as? String ?: ""
        val sourceMimeType = parameters["sourceMimeType"] as? String
        val title = parameters["title"] as? String ?: "未命名媒体"
        val subtitle = parameters["subtitle"] as? String
        val artworkUri = parameters["artworkUri"] as? String
        val reportContext = (parameters["reportContext"] as? Map<*, *>)?.let {
            PlaybackReportContext(
                serverUrl = it["serverUrl"] as? String ?: "",
                isEmby = it["isEmby"] as? Boolean ?: false,
                token = it["token"] as? String ?: "",
                deviceId = it["deviceId"] as? String ?: "",
                itemId = it["itemId"] as? String ?: itemId,
                mediaSourceId = it["mediaSourceId"] as? String ?: "",
                playSessionId = it["playSessionId"] as? String ?: "",
                playMethod = it["playMethod"] as? String ?: "DirectStream",
                liveStreamId = it["liveStreamId"] as? String ?: "",
                audioStreams = it.reportableMediaStreams("audioStreams"),
                subtitleStreams = it.reportableMediaStreams("subtitleStreams"),
            )
        }
        val startPositionMs = (parameters["startPositionMs"] as? Number)?.toLong() ?: 0L
        val bufferPreset = parameters["bufferPreset"] as? String ?: "balanced"
        val startupBufferSeconds = (parameters["startupBufferSeconds"] as? Number)?.toInt() ?: 0
        val hlsPrefetchEnabled = parameters["hlsPrefetchEnabled"] as? Boolean ?: false
        val videoDecoderPreference =
            parameters["videoDecoderPreference"] as? String ?: "automatic"
        val audioDecoderPreference =
            parameters["audioDecoderPreference"] as? String ?: "automatic"
        val mediaSessionEnabled = parameters["mediaSessionEnabled"] as? Boolean ?: true
        val exoLibassEnabled = parameters["exoLibassEnabled"] as? Boolean ?: true
        val streamingCacheSizeBytes =
            (parameters["streamingCacheSizeBytes"] as? Number)?.toLong() ?: 0L
        val clearCacheAfterPlayback =
            parameters["clearCacheAfterPlayback"] as? Boolean ?: false
        val bufferTimeLimitSeconds =
            (parameters["bufferTimeLimitSeconds"] as? Number)?.toInt() ?: 60
        val bufferByteLimit =
            (parameters["bufferByteLimit"] as? Number)?.toInt() ?: 64 * 1024 * 1024
        val audioOutputMode = parameters["audioOutputMode"] as? String ?: "automatic"
        val subtitleScale = (parameters["subtitleScale"] as? Number)?.toFloat() ?: 1f
        val subtitleBold = parameters["subtitleBold"] as? Boolean ?: false
        val subtitleBottomPadding = (parameters["subtitleBottomPadding"] as? Number)?.toFloat() ?: .08f
        val subtitleTopPadding = (parameters["subtitleTopPadding"] as? Number)?.toFloat() ?: .05f
        val subtitleBackgroundColor = (parameters["subtitleBackgroundColor"] as? Number)?.toInt() ?: -16777216
        val subtitleBackgroundOpacity = (parameters["subtitleBackgroundOpacity"] as? Number)?.toFloat() ?: 0f
        val subtitleDelayMilliseconds =
            (parameters["subtitleDelayMilliseconds"] as? Number)?.toLong() ?: 0L
        val subtitleColor = (parameters["subtitleColor"] as? Number)?.toInt() ?: -1
        val subtitleOpacity = (parameters["subtitleOpacity"] as? Number)?.toFloat() ?: 1f
        val subtitleOutlineSize = (parameters["subtitleOutlineSize"] as? Number)?.toFloat() ?: 2.5f
        val subtitleShadowOffset = (parameters["subtitleShadowOffset"] as? Number)?.toFloat() ?: 1f
        val subtitlePolicy = NativeSubtitlePlaybackPolicy.from(parameters["subtitlePolicy"])
        val musicSoundEnabled = parameters["musicSoundEnabled"] as? Boolean ?: false
        val isMusic = parameters["isMusic"] as? Boolean ?: false
        val isLive = parameters["isLive"] as? Boolean ?: false
        val musicBandGains = (parameters["musicBandGains"] as? List<*>)
            ?.map { (it as? Number)?.toInt() ?: 0 } ?: listOf(0, 0, 0, 0, 0)
        val musicBassBoost = (parameters["musicBassBoost"] as? Number)?.toInt() ?: 0
        val musicSpatialAudio = parameters["musicSpatialAudio"] as? Boolean ?: false
        val musicChannelMode = parameters["musicChannelMode"] as? String ?: "stereo"
        val musicBalance = (parameters["musicBalance"] as? Number)?.toInt() ?: 0
        val musicPreampDb = (parameters["musicPreampDb"] as? Number)?.toInt() ?: 0
        val musicSkipSilence = parameters["musicSkipSilence"] as? Boolean ?: false
        val initialSpeed = (parameters["initialSpeed"] as? Number)?.toDouble() ?: 1.0
        val initialResizeMode = parameters["initialResizeMode"] as? String ?: "fit"
        val initialSeekMode = parameters["initialSeekMode"] as? String ?: "precise"
        val initialAudioStreamIndex = (parameters["initialAudioStreamIndex"] as? Number)?.toInt()
        val initialSubtitleStreamIndex = (parameters["initialSubtitleStreamIndex"] as? Number)?.toInt()
        val initialSubtitleDisabled = parameters["initialSubtitleDisabled"] as? Boolean ?: false
        val requestedEngine = parameters["engine"] as? String ?: "automatic"
        val rawHeaders = (parameters["headers"] as? Map<*, *>)
            ?.mapNotNull { (key, value) ->
                val header = key as? String ?: return@mapNotNull null
                val headerValue = value as? String ?: return@mapNotNull null
                header to headerValue
            }
            ?.toMap()
            ?: emptyMap()
        val headers = CoveNetworkPolicy.withUserAgent(rawHeaders)
        val rawMediaHeaders = (parameters["mediaHeaders"] as? Map<*, *>)
            ?.mapNotNull { (key, value) ->
                val header = key as? String ?: return@mapNotNull null
                val headerValue = value as? String ?: return@mapNotNull null
                header to headerValue
            }
            ?.toMap()
            ?: headers
        val mediaHeaders = CoveNetworkPolicy.withUserAgent(rawMediaHeaders)
        val ignoreInvalidCertificates =
            parameters["ignoreInvalidCertificates"] as? Boolean ?: false
        val mediaProxyRoute = CoveMediaProxyRoute.fromMap(parameters["mediaProxyRoute"] as? Map<*, *>)
        val subtitles = (parameters["externalSubtitles"] as? List<*>)
            ?.mapNotNull { value ->
                val subtitle = value as? Map<*, *> ?: return@mapNotNull null
                val subtitleUrl = subtitle["url"] as? String ?: return@mapNotNull null
                ExternalSubtitle(
                    subtitleUrl,
                    subtitle["label"] as? String ?: "外挂字幕",
                    subtitle["codec"] as? String,
                    subtitle["selectedByDefault"] as? Boolean ?: false,
                )
            }
            ?: emptyList()
        return Media3PlatformView(
            context,
            media3Player,
            sessionId,
            url,
            sourceMimeType,
            itemId,
            title,
            subtitle,
            artworkUri,
            reportContext,
            headers,
            mediaHeaders,
            ignoreInvalidCertificates,
            mediaProxyRoute,
            subtitles,
            subtitlePolicy,
            startPositionMs,
            bufferPreset,
            startupBufferSeconds,
            hlsPrefetchEnabled,
            videoDecoderPreference,
            audioDecoderPreference,
            mediaSessionEnabled,
            exoLibassEnabled,
            streamingCacheSizeBytes,
            clearCacheAfterPlayback,
            bufferTimeLimitSeconds,
            bufferByteLimit,
            audioOutputMode,
            musicSoundEnabled,
            isMusic,
            musicBandGains,
            musicBassBoost,
            musicSpatialAudio,
            musicChannelMode,
            musicBalance,
            musicPreampDb,
            musicSkipSilence,
            subtitleScale,
            subtitleBold,
            subtitleBottomPadding,
            subtitleTopPadding,
            subtitleBackgroundColor,
            subtitleBackgroundOpacity,
            subtitleDelayMilliseconds,
            subtitleColor,
            subtitleOpacity,
            subtitleOutlineSize,
            subtitleShadowOffset,
            initialSpeed,
            initialResizeMode,
            initialSeekMode,
            initialAudioStreamIndex,
            initialSubtitleStreamIndex,
            initialSubtitleDisabled,
            parameters["offlineCacheKey"] as? String,
            parameters["streamingCacheScopeKey"] as? String,
            parameters["offlineOnly"] as? Boolean ?: false,
            requestedEngine == "mpv",
            isLive,
        )
    }
}

private fun Map<*, *>.reportableMediaStreams(key: String): List<ReportableMediaStream> =
    (this[key] as? List<*>)?.mapNotNull { value ->
        val stream = value as? Map<*, *> ?: return@mapNotNull null
        val index = (stream["index"] as? Number)?.toInt() ?: return@mapNotNull null
        ReportableMediaStream(
            index = index,
            label = stream["label"] as? String,
            language = stream["language"] as? String,
        )
    } ?: emptyList()

@UnstableApi
internal class Media3PlatformView(
    context: Context,
    private val media3Player: Media3Player,
    sessionId: String,
    url: String,
    sourceMimeType: String?,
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
    subtitleScale: Float,
    subtitleBold: Boolean,
    subtitleBottomPadding: Float,
    subtitleTopPadding: Float,
    subtitleBackgroundColor: Int,
    subtitleBackgroundOpacity: Float,
    subtitleDelayMilliseconds: Long,
    subtitleColor: Int,
    subtitleOpacity: Float,
    subtitleOutlineSize: Float,
    subtitleShadowOffset: Float,
    initialSpeed: Double,
    initialResizeMode: String,
    initialSeekMode: String,
    initialAudioStreamIndex: Int?,
    initialSubtitleStreamIndex: Int?,
    initialSubtitleDisabled: Boolean,
    offlineCacheKey: String?,
    streamingCacheScopeKey: String?,
    offlineOnly: Boolean,
    emitEngineFallback: Boolean,
    isLive: Boolean,
) : PlatformView {
    private val playerView = PlayerView(context).apply {
        useController = false
        setKeepContentOnPlayerReset(true)
        subtitleView?.apply {
            applyCoveSubtitleStyle(
                subtitleScale,
                subtitleBold,
                subtitleBottomPadding,
                subtitleTopPadding,
                subtitleBackgroundColor,
                subtitleBackgroundOpacity,
                subtitleColor,
                subtitleOpacity,
                subtitleOutlineSize,
                subtitleShadowOffset,
                coveSubtitleTypeface(
                    context,
                    subtitlePolicy.fallbackFontAsset,
                    subtitlePolicy.customFontPath,
                ),
            )
        }
        player = media3Player.prepare(
            context,
            sessionId,
            url,
            itemId,
            title,
            subtitle,
            artworkUri,
            reportContext,
            headers,
            mediaHeaders,
            ignoreInvalidCertificates,
            mediaProxyRoute,
            subtitles,
            subtitlePolicy,
            startPositionMs,
            bufferPreset,
            startupBufferSeconds,
            hlsPrefetchEnabled,
            videoDecoderPreference,
            audioDecoderPreference,
            mediaSessionEnabled,
            exoLibassEnabled,
            streamingCacheSizeBytes,
            clearCacheAfterPlayback,
            bufferTimeLimitSeconds,
            bufferByteLimit,
            audioOutputMode,
            musicSoundEnabled,
            isMusic,
            musicBandGains,
            musicBassBoost,
            musicSpatialAudio,
            musicChannelMode,
            musicBalance,
            musicPreampDb,
            musicSkipSilence,
            subtitleDelayMilliseconds,
            offlineCacheKey,
            streamingCacheScopeKey,
            offlineOnly,
            initialSpeed,
            initialResizeMode,
            initialSeekMode,
            initialAudioStreamIndex,
            initialSubtitleStreamIndex,
            initialSubtitleDisabled,
            isLive = isLive,
            sourceMimeType = sourceMimeType,
        )
    }

    init {
        media3Player.attachView(playerView, subtitleScale)
        if (emitEngineFallback) media3Player.emitEngineFallback(sessionId)
    }

    override fun getView() = playerView
    override fun dispose() = media3Player.detachView(playerView)
}
