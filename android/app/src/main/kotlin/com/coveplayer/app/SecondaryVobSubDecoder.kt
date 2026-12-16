package com.coveplayer.app

import android.graphics.Bitmap
import androidx.media3.common.C
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.text.vobsub.VobsubParser
import java.io.ByteArrayOutputStream

internal object SecondaryVobSubDecoder {
    internal const val maximumDataBytes = 32 * 1024 * 1024
    private const val maximumIndexBytes = 8 * 1024 * 1024
    private const val maximumOutputBytes = 64 * 1024 * 1024
    private const val maximumFrames = 20000
    private const val maximumScanBytes = 1024 * 1024

    private val idPattern = Regex("^\\s*id:\\s*(.*?)\\s*,\\s*index:\\s*(\\d+)\\s*$", RegexOption.IGNORE_CASE)
    private val timestampPattern = Regex(
        "^\\s*timestamp:\\s*(\\d+):(\\d+):(\\d+):(\\d+),\\s*filepos:\\s*([0-9a-f]+)",
        RegexOption.IGNORE_CASE,
    )

    private data class Track(val index: Int, val label: String)
    private data class Entry(val trackIndex: Int, val timeMs: Long, val filePosition: Int)
    private data class Index(val tracks: List<Track>, val entries: List<Entry>)

    fun listTracks(indexBytes: ByteArray): List<Map<String, Any>> =
        parseIndex(indexBytes).tracks.map {
            mapOf("index" to it.index, "label" to it.label)
        }

    fun decode(
        indexBytes: ByteArray,
        data: ByteArray,
        trackIndex: Int,
    ): List<Map<String, Any>> {
        require(indexBytes.isNotEmpty() && indexBytes.size <= maximumIndexBytes) {
            "VobSub IDX 文件大小无效"
        }
        require(data.isNotEmpty() && data.size <= maximumDataBytes) {
            "VobSub SUB 文件超过 32 MB 限制"
        }
        val index = parseIndex(indexBytes)
        require(index.tracks.any { it.index == trackIndex }) { "VobSub 字幕语言已失效" }
        val entries = index.entries.filter { it.trackIndex == trackIndex }
        require(entries.isNotEmpty()) { "VobSub 索引没有该语言的时间记录" }

        val parser = VobsubParser(listOf(indexBytes))
        val frames = mutableListOf<Map<String, Any>>()
        var outputBytes = 0L
        for (entry in entries) {
            val spu = extractSpu(data, entry.filePosition, trackIndex)
            parser.parse(
                spu,
                0,
                spu.size,
                SubtitleParser.OutputOptions.allCues(),
            ) { timing ->
                val relativeStartUs =
                    if (timing.startTimeUs == C.TIME_UNSET) 0L else timing.startTimeUs
                val startMs = entry.timeMs + relativeStartUs / 1000L
                val images = mutableListOf<Map<String, Any>>()
                for (cue in timing.cues) {
                    val bitmap = cue.bitmap ?: continue
                    val png = ByteArrayOutputStream()
                    check(bitmap.compress(Bitmap.CompressFormat.PNG, 100, png)) {
                        "无法编码 VobSub 图像"
                    }
                    outputBytes += png.size().toLong()
                    require(outputBytes <= maximumOutputBytes) {
                        "VobSub 图像超过内存限制"
                    }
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
                if (images.isNotEmpty()) {
                    frames += mapOf("timeMs" to startMs, "images" to images)
                    if (timing.durationUs != C.TIME_UNSET && timing.durationUs > 0) {
                        frames += mapOf(
                            "timeMs" to entry.timeMs +
                                (relativeStartUs + timing.durationUs) / 1000L,
                            "images" to emptyList<Map<String, Any>>(),
                        )
                    }
                }
                require(frames.size <= maximumFrames) { "VobSub 字幕帧过多" }
            }
        }
        require(frames.any { (it["images"] as List<*>).isNotEmpty() }) {
            "VobSub 没有可解码的图像"
        }
        return frames.sortedBy { it["timeMs"] as Long }
    }

    private fun parseIndex(data: ByteArray): Index {
        require(data.isNotEmpty() && data.size <= maximumIndexBytes) {
            "VobSub IDX 文件大小无效"
        }
        val text = data.toString(Charsets.UTF_8).removePrefix("\uFEFF")
        val tracks = linkedMapOf<Int, Track>()
        val entries = mutableListOf<Entry>()
        var currentTrackIndex: Int? = null
        for (line in text.lineSequence()) {
            val idMatch = idPattern.matchEntire(line)
            if (idMatch != null) {
                val trackIndex = idMatch.groupValues[2].toIntOrNull()
                    ?: throw IllegalArgumentException("VobSub 语言编号无效")
                require(trackIndex in 0..31) { "VobSub 语言编号超出范围" }
                val language = idMatch.groupValues[1].trim()
                tracks.putIfAbsent(
                    trackIndex,
                    Track(trackIndex, language.ifEmpty { "字幕轨道 ${trackIndex + 1}" }),
                )
                currentTrackIndex = trackIndex
                continue
            }
            val timestampMatch = timestampPattern.matchEntire(line) ?: continue
            val trackIndex = currentTrackIndex ?: continue
            val hours = timestampMatch.groupValues[1].toLong()
            val minutes = timestampMatch.groupValues[2].toLong()
            val seconds = timestampMatch.groupValues[3].toLong()
            val milliseconds = timestampMatch.groupValues[4].toLong()
            val filePosition = timestampMatch.groupValues[5].toLong(16)
            require(filePosition <= Int.MAX_VALUE) { "VobSub 文件位置超出范围" }
            entries += Entry(
                trackIndex = trackIndex,
                timeMs = (((hours * 60 + minutes) * 60 + seconds) * 1000) + milliseconds,
                filePosition = filePosition.toInt(),
            )
        }
        require(tracks.isNotEmpty() && entries.isNotEmpty()) {
            "VobSub IDX 缺少语言或时间记录"
        }
        return Index(tracks.values.toList(), entries)
    }

    private fun extractSpu(data: ByteArray, startOffset: Int, trackIndex: Int): ByteArray {
        require(startOffset in data.indices) { "VobSub 文件位置无效" }
        val scanLimit = minOf(data.size, startOffset + maximumScanBytes)
        val spu = ByteArrayOutputStream()
        var expectedSize = -1
        var position = startOffset
        while (position < scanLimit) {
            val startCode = findStartCode(data, position, scanLimit)
            if (startCode < 0) break
            if (startCode + 4 > scanLimit) break
            val streamId = data[startCode + 3].toInt() and 0xff
            if (streamId == 0xba) {
                position = packHeaderEnd(data, startCode, scanLimit)
                continue
            }
            if (streamId == 0xb9) {
                position = startCode + 4
                continue
            }
            if (startCode + 6 > scanLimit) break
            val packetLength = readUnsignedShort(data, startCode + 4)
            if (streamId == 0xbb) {
                position = startCode + 6 + packetLength
                continue
            }
            if (packetLength == 0) {
                position = startCode + 6
                continue
            }
            val packetEnd = startCode + 6 + packetLength
            require(packetEnd <= data.size) { "VobSub PES 数据不完整" }
            if (streamId == 0xbd) {
                val payloadStart = pesPayloadStart(data, startCode, packetEnd)
                if (payloadStart < packetEnd &&
                    (data[payloadStart].toInt() and 0xff) == 0x20 + trackIndex
                ) {
                    val fragmentStart = payloadStart + 1
                    if (expectedSize < 0 && packetEnd - fragmentStart >= 2) {
                        expectedSize = readUnsignedShort(data, fragmentStart)
                        require(expectedSize in 4..0xffff) { "VobSub SPU 大小无效" }
                    }
                    if (expectedSize > 0 && fragmentStart < packetEnd) {
                        val count = minOf(expectedSize - spu.size(), packetEnd - fragmentStart)
                        if (count > 0) spu.write(data, fragmentStart, count)
                        if (spu.size() == expectedSize) return spu.toByteArray()
                    }
                }
            }
            position = packetEnd
        }
        throw IllegalArgumentException("无法从 VobSub SUB 中提取完整 SPU 数据")
    }

    private fun pesPayloadStart(data: ByteArray, packetStart: Int, packetEnd: Int): Int {
        if (packetStart + 9 > packetEnd) return packetEnd
        if (data[packetStart + 6].toInt() and 0xc0 == 0x80) {
            return minOf(packetEnd, packetStart + 9 + (data[packetStart + 8].toInt() and 0xff))
        }
        var position = packetStart + 6
        while (position < packetEnd && data[position].toInt() and 0xff == 0xff) position++
        if (position + 1 < packetEnd && data[position].toInt() and 0xc0 == 0x40) {
            position += 2
        }
        if (position >= packetEnd) return packetEnd
        when (data[position].toInt() and 0xf0) {
            0x20 -> position += 5
            0x30 -> position += 10
            else -> if (data[position].toInt() and 0xff == 0x0f) position++
        }
        return minOf(position, packetEnd)
    }

    private fun packHeaderEnd(data: ByteArray, position: Int, limit: Int): Int {
        if (position + 5 > limit) return limit
        return when (data[position + 4].toInt() and 0xc0) {
            0x40 -> {
                if (position + 14 > limit) limit
                else position + 14 + (data[position + 13].toInt() and 0x07)
            }
            else -> position + 12
        }
    }

    private fun findStartCode(data: ByteArray, start: Int, limit: Int): Int {
        for (position in start until limit - 3) {
            if (data[position] == 0.toByte() &&
                data[position + 1] == 0.toByte() &&
                data[position + 2] == 1.toByte()
            ) {
                return position
            }
        }
        return -1
    }

    private fun readUnsignedShort(data: ByteArray, offset: Int): Int =
        ((data[offset].toInt() and 0xff) shl 8) or (data[offset + 1].toInt() and 0xff)
}
