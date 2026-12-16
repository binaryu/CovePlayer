package com.coveplayer.app

import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.Consumer
import androidx.media3.extractor.text.CuesWithTiming
import androidx.media3.extractor.text.DefaultSubtitleParserFactory
import androidx.media3.extractor.text.SubtitleParser
import androidx.media3.extractor.text.ssa.SsaParser
import java.io.ByteArrayOutputStream

/** Preserves Cove's ASS parsing behavior while retaining Media3's built-in parsers. */
internal object CoveSubtitleParserFactory : SubtitleParser.Factory {
    private val defaultFactory = DefaultSubtitleParserFactory()

    override fun supportsFormat(format: Format): Boolean =
        isAss(format) || isPgs(format) || defaultFactory.supportsFormat(format)

    override fun getCueReplacementBehavior(format: Format): Int =
        when {
            isAss(format) -> SsaParser.CUE_REPLACEMENT_BEHAVIOR
            isPgs(format) -> CoveSupSubtitleParser.CUE_REPLACEMENT_BEHAVIOR
            else -> defaultFactory.getCueReplacementBehavior(format)
        }

    override fun create(format: Format): SubtitleParser =
        when {
            isAss(format) -> CoveAssSubtitleParser(format.initializationData)
            isPgs(format) -> CoveSupSubtitleParser()
            else -> defaultFactory.create(format)
        }

    private fun isAss(format: Format): Boolean =
        format.sampleMimeType == MimeTypes.TEXT_SSA || format.sampleMimeType == "text/x-ass"

    private fun isPgs(format: Format): Boolean =
        format.sampleMimeType == MimeTypes.APPLICATION_PGS ||
            format.sampleMimeType == "application/pgs"
}

/** Keeps the complete sample stream for one subtitle track instance. Media3
 * may reset a parser when a track is reselected; rebuilding from the cached
 * bytes preserves the ASS header and previously received events. */
private class CoveAssSubtitleParser(
    initializationData: List<ByteArray>,
) : SubtitleParser {
    private val header = initializationData.map { it.copyOf() }
    private val samples = ByteArrayOutputStream()
    private var delegate: SubtitleParser = SsaParser(header)

    @Synchronized
    override fun parse(
        data: ByteArray,
        offset: Int,
        length: Int,
        outputOptions: SubtitleParser.OutputOptions,
        output: Consumer<CuesWithTiming>,
    ) {
        samples.write(data, offset, length)
        delegate.parse(data, offset, length, outputOptions, output)
    }

    @Synchronized
    override fun reset() {
        delegate = SsaParser(header)
        val cached = samples.toByteArray()
        if (cached.isNotEmpty()) {
            samples.reset()
            delegate.parse(
                cached,
                0,
                cached.size,
                SubtitleParser.OutputOptions.allCues(),
                Consumer { },
            )
            samples.write(cached)
        }
    }

    override fun getCueReplacementBehavior(): Int =
        SsaParser.CUE_REPLACEMENT_BEHAVIOR
}
