package com.coveplayer.app

import android.graphics.Bitmap
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.text.pgs.PgsParser
import java.io.ByteArrayOutputStream

/** Decodes timestamped Blu-ray SUP records into independently timed image cues. */
internal object SecondaryPgsDecoder {
    private const val maxInputBytes = 8 * 1024 * 1024
    private const val maxOutputBytes = 64 * 1024 * 1024
    private const val maxFrames = 20000

    fun decode(data: ByteArray): List<Map<String, Any>> {
        require(data.isNotEmpty() && data.size <= maxInputBytes) { "PGS file size is invalid" }
        val parser = PgsParser()
        val frames = mutableListOf<Map<String, Any>>()
        val segments = ByteArrayOutputStream()
        var offset = 0
        var frameTimeMs = 0L
        var outputBytes = 0L
        while (offset + 13 <= data.size) {
            require(data[offset] == 'P'.code.toByte() && data[offset + 1] == 'G'.code.toByte()) {
                "Expected a timestamped SUP record"
            }
            val pts = readUnsignedInt(data, offset + 2)
            val type = data[offset + 10].toInt() and 0xff
            val sectionLength = readUnsignedShort(data, offset + 11)
            val next = offset + 13 + sectionLength
            require(next <= data.size) { "Truncated SUP record" }
            if (segments.size() == 0) frameTimeMs = pts / 90L
            segments.write(data, offset + 10, 3 + sectionLength)
            if (type == 0x80) {
                val images = mutableListOf<Map<String, Any>>()
                val sample = segments.toByteArray()
                parser.parse(sample, 0, sample.size, SubtitleParser.OutputOptions.allCues()) { output ->
                    for (cue in output.cues) {
                        val bitmap = cue.bitmap ?: continue
                        val png = ByteArrayOutputStream()
                        check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, png)) {
                            "Could not encode a PGS image"
                        }
                        outputBytes += png.size().toLong()
                        require(outputBytes <= maxOutputBytes) { "PGS images exceed the memory limit" }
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
                }
                frames += mapOf("timeMs" to frameTimeMs, "images" to images)
                require(frames.size <= maxFrames) { "Too many PGS frames" }
                segments.reset()
            }
            offset = next
        }
        require(offset == data.size && segments.size() == 0 && frames.isNotEmpty()) {
            "Incomplete or empty SUP subtitles"
        }
        require(frames.zipWithNext().all { (a, b) ->
            (a["timeMs"] as Long) <= (b["timeMs"] as Long)
        }) { "SUP timestamps are not ordered" }
        require(frames.any { (it["images"] as List<*>).isNotEmpty() }) {
            "SUP contains no readable images"
        }
        return frames
    }

    private fun readUnsignedShort(data: ByteArray, offset: Int): Int =
        ((data[offset].toInt() and 0xff) shl 8) or (data[offset + 1].toInt() and 0xff)

    private fun readUnsignedInt(data: ByteArray, offset: Int): Long =
        ((readUnsignedShort(data, offset).toLong() shl 16) or
            readUnsignedShort(data, offset + 2).toLong()) and 0xffffffffL
}
