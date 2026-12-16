package com.coveplayer.app

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.StreamKey
import androidx.media3.common.util.TimestampAdjuster
import androidx.media3.common.util.UnstableApi
import androidx.media3.decoder.DecoderInputBuffer
import androidx.media3.exoplayer.FormatHolder
import androidx.media3.exoplayer.LoadingInfo
import androidx.media3.exoplayer.SeekParameters
import androidx.media3.exoplayer.analytics.PlayerId
import androidx.media3.exoplayer.hls.HlsExtractorFactory
import androidx.media3.exoplayer.hls.HlsMediaChunkExtractor
import androidx.media3.exoplayer.source.MediaPeriod
import androidx.media3.exoplayer.source.MediaSource
import androidx.media3.exoplayer.source.SampleStream
import androidx.media3.exoplayer.source.TrackGroupArray
import androidx.media3.exoplayer.source.WrappingMediaSource
import androidx.media3.exoplayer.trackselection.ExoTrackSelection
import androidx.media3.exoplayer.upstream.Allocator
import androidx.media3.extractor.ExtractorInput
import androidx.media3.extractor.ExtractorOutput
import java.io.IOException

internal class SidecarSubtitleException(
    val subtitleUri: Uri,
    cause: IOException,
) : IOException("External subtitle loading failed", cause)

@UnstableApi
internal class SubtitleOffsetMediaSource(
    child: MediaSource,
    initialOffsetUs: Long,
    private val textTracksOnly: Boolean,
    private val subtitleUri: Uri? = null,
) : WrappingMediaSource(child) {
    private val periods = mutableListOf<SubtitleOffsetMediaPeriod>()

    @Volatile
    var offsetUs: Long = initialOffsetUs
        private set

    fun updateOffsetUs(value: Long) {
        offsetUs = value
        periods.forEach { it.updateOffsetUs(value) }
    }

    override fun maybeThrowSourceInfoRefreshError() {
        try {
            super.maybeThrowSourceInfoRefreshError()
        } catch (error: IOException) {
            throw subtitleUri?.let { SidecarSubtitleException(it, error) } ?: error
        }
    }

    override fun createPeriod(
        id: MediaSource.MediaPeriodId,
        allocator: Allocator,
        startPositionUs: Long,
    ): MediaPeriod {
        val value = offsetUs
        val childStartUs = if (textTracksOnly) startPositionUs else startPositionUs - value
        return SubtitleOffsetMediaPeriod(
            super.createPeriod(id, allocator, childStartUs),
            value,
            textTracksOnly,
            subtitleUri,
        ).also(periods::add)
    }

    override fun releasePeriod(mediaPeriod: MediaPeriod) {
        val period = mediaPeriod as SubtitleOffsetMediaPeriod
        periods.remove(period)
        super.releasePeriod(period.child)
    }
}

@UnstableApi
private class SubtitleOffsetMediaPeriod(
    val child: MediaPeriod,
    initialOffsetUs: Long,
    private val textTracksOnly: Boolean,
    private val subtitleUri: Uri?,
) : MediaPeriod, MediaPeriod.Callback {
    @Volatile
    private var offsetUs = initialOffsetUs
    private var callback: MediaPeriod.Callback? = null

    fun updateOffsetUs(value: Long) {
        offsetUs = value
    }

    private fun childPosition(positionUs: Long): Long =
        if (textTracksOnly || positionUs == C.TIME_END_OF_SOURCE) positionUs else positionUs - offsetUs

    private fun parentPosition(positionUs: Long): Long =
        if (textTracksOnly || positionUs == C.TIME_UNSET || positionUs == C.TIME_END_OF_SOURCE) {
            positionUs
        } else {
            positionUs + offsetUs
        }

    override fun prepare(callback: MediaPeriod.Callback, positionUs: Long) {
        this.callback = callback
        child.prepare(this, childPosition(positionUs))
    }

    override fun maybeThrowPrepareError() {
        try {
            child.maybeThrowPrepareError()
        } catch (error: IOException) {
            throw subtitleUri?.let { SidecarSubtitleException(it, error) } ?: error
        }
    }
    override fun getTrackGroups(): TrackGroupArray = child.trackGroups
    override fun getStreamKeys(trackSelections: List<ExoTrackSelection>): List<StreamKey> =
        child.getStreamKeys(trackSelections)

    override fun selectTracks(
        selections: Array<out ExoTrackSelection?>,
        mayRetainStreamFlags: BooleanArray,
        streams: Array<SampleStream?>,
        streamResetFlags: BooleanArray,
        positionUs: Long,
    ): Long {
        val childStreams = arrayOfNulls<SampleStream>(streams.size)
        for (index in streams.indices) {
            childStreams[index] = (streams[index] as? OffsetSampleStream)?.child ?: streams[index]
        }
        val selectedPositionUs = child.selectTracks(
            selections,
            mayRetainStreamFlags,
            childStreams,
            streamResetFlags,
            childPosition(positionUs),
        )
        for (index in streams.indices) {
            val childStream = childStreams[index]
            val current = streams[index] as? OffsetSampleStream
            val isText = selections[index]?.selectedFormat?.sampleMimeType?.let {
                androidx.media3.common.MimeTypes.getTrackType(it) == C.TRACK_TYPE_TEXT
            } == true
            streams[index] = when {
                childStream == null -> null
                textTracksOnly && !isText -> childStream
                current?.child === childStream -> current
                else -> OffsetSampleStream(childStream, subtitleUri) { offsetUs }
            }
        }
        return parentPosition(selectedPositionUs)
    }

    override fun discardBuffer(positionUs: Long, toKeyframe: Boolean) =
        child.discardBuffer(childPosition(positionUs), toKeyframe)

    override fun readDiscontinuity(): Long = parentPosition(child.readDiscontinuity())
    override fun seekToUs(positionUs: Long): Long = parentPosition(child.seekToUs(childPosition(positionUs)))
    override fun getAdjustedSeekPositionUs(positionUs: Long, seekParameters: SeekParameters): Long =
        parentPosition(child.getAdjustedSeekPositionUs(childPosition(positionUs), seekParameters))

    override fun getBufferedPositionUs(): Long = parentPosition(child.bufferedPositionUs)
    override fun getNextLoadPositionUs(): Long = parentPosition(child.nextLoadPositionUs)
    override fun continueLoading(loadingInfo: LoadingInfo): Boolean =
        child.continueLoading(
            if (textTracksOnly) loadingInfo else loadingInfo.buildUpon()
                .setPlaybackPositionUs(childPosition(loadingInfo.playbackPositionUs))
                .build(),
        )

    override fun isLoading(): Boolean = child.isLoading
    override fun reevaluateBuffer(positionUs: Long) = child.reevaluateBuffer(childPosition(positionUs))
    override fun setEndPositionUs(endPositionUs: Long): Long =
        parentPosition(child.setEndPositionUs(childPosition(endPositionUs)))

    override fun onPrepared(mediaPeriod: MediaPeriod) {
        callback?.onPrepared(this)
    }

    override fun onContinueLoadingRequested(source: MediaPeriod) {
        callback?.onContinueLoadingRequested(this)
    }
}

@UnstableApi
private class OffsetSampleStream(
    val child: SampleStream,
    private val subtitleUri: Uri?,
    private val offsetUs: () -> Long,
) : SampleStream {
    override fun isReady(): Boolean = child.isReady
    override fun maybeThrowError() {
        try {
            child.maybeThrowError()
        } catch (error: IOException) {
            throw subtitleUri?.let { SidecarSubtitleException(it, error) } ?: error
        }
    }

    override fun readData(
        formatHolder: FormatHolder,
        buffer: DecoderInputBuffer,
        readFlags: Int,
    ): Int {
        val result = child.readData(formatHolder, buffer, readFlags)
        if (result == C.RESULT_BUFFER_READ && !buffer.isEndOfStream && buffer.timeUs != C.TIME_UNSET) {
            buffer.timeUs += offsetUs()
        }
        return result
    }

    override fun skipData(positionUs: Long): Int = child.skipData(positionUs - offsetUs())
    override fun getFlags(): Int = child.flags
}

@UnstableApi
internal class HlsTimestampObserver(
    private val delegate: HlsExtractorFactory,
    private val onOffsetChanged: (Long) -> Unit,
) : HlsExtractorFactory {
    @Volatile
    private var lastOffsetUs = C.TIME_UNSET

    override fun createExtractor(
        uri: Uri,
        format: Format,
        muxedCaptionFormats: List<Format>?,
        timestampAdjuster: TimestampAdjuster,
        responseHeaders: Map<String, List<String>>,
        sniffingExtractorInput: ExtractorInput,
        playerId: PlayerId,
    ): HlsMediaChunkExtractor {
        val extractor = delegate.createExtractor(
            uri,
            format,
            muxedCaptionFormats,
            timestampAdjuster,
            responseHeaders,
            sniffingExtractorInput,
            playerId,
        )
        return ObservingExtractor(extractor, timestampAdjuster)
    }

    private inner class ObservingExtractor(
        private val delegate: HlsMediaChunkExtractor,
        private val timestampAdjuster: TimestampAdjuster,
    ) : HlsMediaChunkExtractor {
        override fun init(extractorOutput: ExtractorOutput) = delegate.init(extractorOutput)

        override fun read(extractorInput: ExtractorInput): Boolean {
            val result = delegate.read(extractorInput)
            if (timestampAdjuster.isInitialized) {
                val value = timestampAdjuster.timestampOffsetUs
                if (value != lastOffsetUs) {
                    lastOffsetUs = value
                    onOffsetChanged(value)
                }
            }
            return result
        }

        override fun isPackedAudioExtractor(): Boolean = delegate.isPackedAudioExtractor
        override fun isReusable(): Boolean = delegate.isReusable
        override fun recreate(): HlsMediaChunkExtractor =
            ObservingExtractor(delegate.recreate(), timestampAdjuster)

        override fun onTruncatedSegmentParsed() = delegate.onTruncatedSegmentParsed()
    }
}
