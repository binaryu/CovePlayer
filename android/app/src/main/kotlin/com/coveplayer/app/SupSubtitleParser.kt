package com.coveplayer.app

import androidx.media3.common.C
import androidx.media3.common.util.Consumer
import androidx.media3.extractor.text.CuesWithTiming
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.text.pgs.PgsParser
import java.io.ByteArrayOutputStream

/** Unwraps Blu-ray SUP packets and delegates bitmap decoding to Media3. */
internal class CoveSupSubtitleParser : SubtitleParser {
    private enum class InputMode { unknown, rawPgs, sup }

    private var inputMode = InputMode.unknown
    private var pending = ByteArray(0)
    private var displaySet = ByteArrayOutputStream()
    private var displaySetTimeUs = C.TIME_UNSET
    private var delegate = PgsParser()

    override fun parse(
        data: ByteArray,
        offset: Int,
        length: Int,
        outputOptions: SubtitleParser.OutputOptions,
        output: Consumer<CuesWithTiming>,
    ) {
        if (length <= 0) return
        pending += data.copyOfRange(offset, offset + length)
        if (inputMode == InputMode.unknown) {
            if (pending.size < 2) return
            inputMode = if (pending[0] == SUP_MAGIC_P && pending[1] == SUP_MAGIC_G) {
                InputMode.sup
            } else {
                InputMode.rawPgs
            }
        }
        if (inputMode == InputMode.rawPgs) {
            val sample = pending
            pending = ByteArray(0)
            delegate.parse(sample, 0, sample.size, outputOptions, output)
            return
        }
        parseSupPackets(outputOptions, output)
    }

    private fun parseSupPackets(
        outputOptions: SubtitleParser.OutputOptions,
        output: Consumer<CuesWithTiming>,
    ) {
        var position = 0
        while (pending.size - position >= SUP_HEADER_SIZE) {
            if (pending[position] != SUP_MAGIC_P || pending[position + 1] != SUP_MAGIC_G) {
                position += 1
                continue
            }
            val payloadLength =
                ((pending[position + 11].toInt() and 0xff) shl 8) or
                    (pending[position + 12].toInt() and 0xff)
            val packetEnd = position + SUP_HEADER_SIZE + payloadLength
            if (packetEnd > pending.size) break
            val presentationTimeUs = ptsToMicroseconds(readUnsignedInt(pending, position + 2))
            if (displaySetTimeUs == C.TIME_UNSET) displaySetTimeUs = presentationTimeUs
            val segmentType = pending[position + 10].toInt() and 0xff
            displaySet.write(segmentType)
            displaySet.write(payloadLength ushr 8)
            displaySet.write(payloadLength and 0xff)
            displaySet.write(pending, position + SUP_HEADER_SIZE, payloadLength)
            position = packetEnd
            if (segmentType == END_SEGMENT_TYPE) emitDisplaySet(outputOptions, output)
        }
        if (position > 0) pending = pending.copyOfRange(position, pending.size)
    }

    private fun emitDisplaySet(
        outputOptions: SubtitleParser.OutputOptions,
        output: Consumer<CuesWithTiming>,
    ) {
        val sample = displaySet.toByteArray()
        val startTimeUs = displaySetTimeUs
        displaySet = ByteArrayOutputStream()
        displaySetTimeUs = C.TIME_UNSET
        if (sample.isEmpty() || startTimeUs == C.TIME_UNSET) return
        delegate.parse(
            sample,
            0,
            sample.size,
            SubtitleParser.OutputOptions.allCues(),
            Consumer { cues ->
                if (outputOptions.outputAllCues || startTimeUs >= outputOptions.startTimeUs) {
                    output.accept(CuesWithTiming(cues.cues, startTimeUs, C.TIME_UNSET))
                }
            },
        )
    }

    override fun reset() {
        inputMode = InputMode.unknown
        pending = ByteArray(0)
        displaySet = ByteArrayOutputStream()
        displaySetTimeUs = C.TIME_UNSET
        delegate = PgsParser()
    }

    override fun getCueReplacementBehavior(): Int = CUE_REPLACEMENT_BEHAVIOR

    private fun readUnsignedInt(bytes: ByteArray, offset: Int): Long =
        ((bytes[offset].toLong() and 0xff) shl 24) or
            ((bytes[offset + 1].toLong() and 0xff) shl 16) or
            ((bytes[offset + 2].toLong() and 0xff) shl 8) or
            (bytes[offset + 3].toLong() and 0xff)

    private fun ptsToMicroseconds(pts: Long): Long = pts * C.MICROS_PER_SECOND / 90_000L

    companion object {
        const val CUE_REPLACEMENT_BEHAVIOR = PgsParser.CUE_REPLACEMENT_BEHAVIOR
        private const val SUP_HEADER_SIZE = 13
        private const val END_SEGMENT_TYPE = 0x80
        private const val SUP_MAGIC_P: Byte = 0x50
        private const val SUP_MAGIC_G: Byte = 0x47
    }
}
