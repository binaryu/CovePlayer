package com.coveplayer.app

import android.content.Context
import android.graphics.Bitmap
import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.cache.CacheDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.math.abs

@UnstableApi
internal class SecondaryEmbeddedSubtitlePlayer(private val context: Context) : EventChannel.StreamHandler {
    private data class Session(
        val id: Int,
        val player: ExoPlayer,
        val label: String,
        val language: String?,
        val trackId: String?,
        val groupIndex: Int?,
        val trackIndex: Int?,
        val nativeTrackIndex: Int?,
        val nativeTrackCount: Int?,
        val positionMs: Long,
        val speed: Float,
        val playing: Boolean,
        var result: MethodChannel.Result?,
        var selecting: Boolean = false,
        var currentCues: Map<String, Any>? = null,
        var needsInitialCues: Boolean = true,
    )

    private var active: Session? = null
    private var pending: Session? = null
    private var events: EventChannel.EventSink? = null
    private var undeliveredFailure: Map<String, Any>? = null

    fun open(args: Map<*, *>, result: MethodChannel.Result) {
        val id = (args["id"] as? Number)?.toInt()
        val url = args["url"] as? String
        val label = args["label"] as? String
        if (id == null || url.isNullOrBlank() || label.isNullOrBlank()) {
            result.error("invalid", "缺少内封副字幕来源或轨道", null)
            return
        }
        undeliveredFailure = null
        val headers = (args["headers"] as? Map<*, *>)?.entries?.associate { (key, value) ->
            (key as String) to (value as String)
        } ?: emptyMap()
        val route = try {
            CoveMediaProxyRoute.fromMap(args["mediaProxyRoute"] as? Map<*, *>)
        } catch (_: IllegalArgumentException) {
            result.error("invalid", "媒体代理设置无效", null)
            return
        }
        pending?.let { closeSession(it, "副字幕选择已取消") }
        try {
            val upstream = DefaultDataSource.Factory(
                context,
                PrimaryMediaHeadersDataSourceFactory(
                    url,
                    headers,
                    args["ignoreInvalidCertificates"] == true,
                    route,
                    CoveMediaHttp2.enabled(context),
                ),
            )
            val cacheKey = args["offlineCacheKey"] as? String
            val factory = if (cacheKey != null) {
                CacheDataSource.Factory()
                    .setCache(OfflineDownloadManager.shared(context).cache())
                    .setCacheKeyFactory { cacheKey }
                    .setUpstreamDataSourceFactory(
                        if (args["offlineOnly"] == true) OfflineCacheOnlyDataSourceFactory() else upstream,
                    )
                    .apply {
                        if (args["offlineOnly"] == true) setFlags(CacheDataSource.FLAG_BLOCK_ON_CACHE)
                    }
            } else {
                upstream
            }
            val player = ExoPlayer.Builder(context)
                .setMediaSourceFactory(
                    DefaultMediaSourceFactory(factory).setSubtitleParserFactory(CoveSubtitleParserFactory),
                )
                .build()
            val session = Session(
                id, player, label, args["language"] as? String, args["trackId"] as? String,
                (args["groupIndex"] as? Number)?.toInt(),
                (args["trackIndex"] as? Number)?.toInt(),
                (args["nativeTrackIndex"] as? Number)?.toInt(),
                (args["nativeTrackCount"] as? Number)?.toInt(),
                (args["positionMs"] as? Number)?.toLong() ?: 0L,
                ((args["speed"] as? Number)?.toFloat() ?: 1f).coerceIn(.25f, 8f),
                args["playing"] == true, result,
            )
            pending = session
            player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, true)
                .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, true)
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .build()
            player.addListener(object : Player.Listener {
                override fun onTracksChanged(tracks: Tracks) {
                    if (pending !== session) return
                    val candidates = tracks.groups.withIndex().flatMap { (groupIndex, group) ->
                        if (group.type != C.TRACK_TYPE_TEXT) emptyList()
                        else (0 until group.length).filter(group::isTrackSupported).map { trackIndex ->
                            Triple(groupIndex, trackIndex, group.getTrackFormat(trackIndex))
                        }
                    }
                    val byId = session.trackId?.let { id ->
                        candidates.filter { (_, _, format) ->
                            format.id?.substringAfter(':') == id &&
                                (format.label == null || format.label.equals(session.label, true)) &&
                                (session.language == null || format.language == null ||
                                    format.language.equals(session.language, true))
                        }.singleOrNull()
                    }
                    val exact = candidates.singleOrNull { (group, track, format) ->
                        group == session.groupIndex && track == session.trackIndex &&
                            candidates.size == session.nativeTrackCount &&
                            candidates.indexOfFirst { it.first == group && it.second == track } ==
                                session.nativeTrackIndex &&
                            (format.label == null || format.label.equals(session.label, true)) &&
                            (session.language == null || format.language == null ||
                                format.language.equals(session.language, true))
                    }
                    val byLabel = candidates.filter { (_, _, format) ->
                        format.label?.equals(session.label, true) == true &&
                            (session.language == null ||
                                format.language?.equals(session.language, true) == true)
                    }.singleOrNull()
                    val byLanguage = session.language?.let { language ->
                        candidates.filter { (_, _, format) ->
                            format.language?.equals(language, true) == true
                        }.singleOrNull()
                    }
                    val unnamed = candidates.singleOrNull()?.takeIf { (_, _, format) ->
                        format.label == null &&
                            (session.language == null || format.language == null ||
                                format.language.equals(session.language, true))
                    }
                    // Both readers must expose the same embedded tracks before their ordinals can be compared.
                    val byOrdinal = session.nativeTrackIndex?.let { ordinal ->
                        candidates.takeIf { it.size == session.nativeTrackCount }
                            ?.getOrNull(ordinal)
                            ?.takeIf { (_, _, format) ->
                                (format.label == null || format.label.equals(session.label, true)) &&
                                    (session.language == null || format.language == null ||
                                        format.language.equals(session.language, true))
                            }
                    }
                    val match = byId ?: exact ?: byLabel ?: byOrdinal ?: byLanguage ?: unnamed
                    if (match == null) {
                        if (player.playbackState == Player.STATE_READY) {
                            fail(session, "无法唯一识别可读取的内封副字幕轨道")
                        }
                        return
                    }
                    val group = tracks.groups[match.first]
                    if (!session.selecting) {
                        session.selecting = true
                        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
                            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                            .addOverride(TrackSelectionOverride(group.mediaTrackGroup, match.second))
                            .build()
                        return
                    }
                    if (!group.isTrackSelected(match.second)) {
                        if (player.playbackState == Player.STATE_READY) {
                            fail(session, "内封副字幕轨道未能启用")
                        }
                        return
                    }
                    session.currentCues = null
                    player.seekTo(session.positionMs.coerceAtLeast(0))
                    player.setPlaybackSpeed(session.speed)
                    player.playWhenReady = session.playing
                    active?.let { closeSession(it, null) }
                    pending = null
                    active = session
                    session.result?.success(id)
                    session.result = null
                }

                override fun onPlaybackStateChanged(state: Int) {
                    if (state == Player.STATE_READY && pending === session) {
                        onTracksChanged(player.currentTracks)
                    }
                }

                override fun onCues(cueGroup: CueGroup) {
                    if (active !== session && pending !== session) return
                    val images = mutableListOf<Map<String, Any>>()
                    val text = mutableListOf<String>()
                    for (cue in cueGroup.cues) {
                        cue.text?.toString()?.takeIf { it.isNotBlank() }?.let(text::add)
                        val bitmap = cue.bitmap ?: continue
                        val png = ByteArrayOutputStream()
                        if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, png)) continue
                        images += mapOf(
                            "bytes" to png.toByteArray(),
                            "position" to cue.position.toDouble(),
                            "line" to cue.line.toDouble(),
                            "width" to cue.size.toDouble(),
                            "height" to cue.bitmapHeight.toDouble(),
                            "positionAnchor" to cue.positionAnchor,
                            "lineAnchor" to cue.lineAnchor,
                        )
                    }
                    val cues = mapOf<String, Any>(
                        "id" to id,
                        "type" to "cues",
                        "text" to text.joinToString("\n"),
                        "images" to images,
                    )
                    session.currentCues = cues
                    if (active === session) events?.success(cues)
                }

                override fun onPlayerError(error: PlaybackException) {
                    fail(session, "内封副字幕读取失败")
                }
            })
            player.setMediaItem(MediaItem.fromUri(Uri.parse(url)))
            player.prepare()
        } catch (_: Exception) {
            pending?.takeIf { it.id == id }?.let { closeSession(it, null) }
            result.error("embedded_subtitle", "无法打开内封副字幕", null)
        }
    }

    fun sync(id: Int, positionMs: Long, speed: Float, playing: Boolean, forceSeek: Boolean) {
        val session = active?.takeIf { it.id == id } ?: return
        val player = session.player
        if (session.needsInitialCues) {
            session.needsInitialCues = false
            session.currentCues?.let { events?.success(it) }
        }
        if (forceSeek || abs(player.currentPosition - positionMs) > 750) {
            player.seekTo(positionMs.coerceAtLeast(0))
        }
        if (player.playbackParameters.speed != speed) player.setPlaybackSpeed(speed.coerceIn(.25f, 8f))
        player.playWhenReady = playing
    }

    fun close(id: Int?) {
        pending?.takeIf { id == null || it.id == id }?.let { closeSession(it, "副字幕选择已取消") }
        active?.takeIf { id == null || it.id == id }?.let { closeSession(it, null) }
    }

    private fun fail(session: Session, message: String) {
        if (pending === session) {
            session.result?.error("embedded_subtitle", message, null)
            session.result = null
        } else if (active === session) {
            val failure = mapOf<String, Any>("id" to session.id, "type" to "error", "message" to message)
            if (events == null) undeliveredFailure = failure else events?.success(failure)
        }
        closeSession(session, null)
    }

    private fun closeSession(session: Session, reason: String?) {
        if (pending === session) pending = null
        if (active === session) active = null
        if (reason != null) session.result?.error("cancelled", reason, null)
        session.result = null
        session.player.release()
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink?) {
        events = sink
        undeliveredFailure?.let { sink?.success(it) }
        undeliveredFailure = null
        active?.currentCues?.let { sink?.success(it) }
    }

    override fun onCancel(arguments: Any?) {
        events = null
    }
}
