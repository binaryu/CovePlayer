package com.coveplayer.app

import android.content.Context
import android.content.Intent
import android.net.Uri

internal object AndroidLocalMediaRequest {
    @Suppress("DEPRECATION")
    fun read(context: Context, request: Intent, token: Int?): Map<String, Any?> {
        val extras = request.extras
        fun uris(key: String): List<Uri> = when (val value = extras?.get(key)) {
            is Uri -> listOf(value)
            is Array<*> -> value.filterIsInstance<Uri>()
            is List<*> -> value.filterIsInstance<Uri>()
            else -> emptyList()
        }
        val shared = request.action != Intent.ACTION_VIEW
        val supplied = uris(if (shared) Intent.EXTRA_STREAM else "video_list")
        val initial = request.data
        val names = extras?.getStringArray("video_list.name")
        val title = extras?.get("title") as? String
        val items = supplied.mapIndexed { index, uri ->
            uri to if (names == null) title.takeIf { uri == initial } else names.getOrNull(index)
        }.toMutableList()
        if (shared && items.isEmpty()) {
            request.clipData?.let { clips ->
                for (index in 0 until clips.itemCount) {
                    clips.getItemAt(index).uri?.let { items.add(it to null) }
                }
            }
        }
        if (initial != null && !shared && items.none { it.first == initial }) {
            items.add(0, initial to title)
        }
        require(items.isNotEmpty())
        val start = items.indexOfFirst { it.first == initial }.coerceAtLeast(0)
        val selected = items[start].first
        if (request.type == null && selected.scheme == "content") {
            require(context.contentResolver.getType(selected)?.startsWith("video/", ignoreCase = true) == true)
        }
        val enabled = uris("subs.enable").toSet()
        val labels = extras?.getStringArray("subs.name")
        val filenames = extras?.getStringArray("subs.filename")
        val subtitles = uris("subs").mapIndexed { index, uri ->
            val entry = AndroidLocalMedia.entry(context, uri)
            mapOf(
                "uri" to uri.toString(),
                "label" to labels?.getOrNull(index),
                "filename" to (filenames?.getOrNull(index) ?: entry["name"]),
                "selected" to (uri in enabled),
            )
        }
        val headers = extras?.getStringArray("headers").orEmpty().asList().chunked(2)
            .filter { it.size == 2 && it[0].matches(Regex("[!#\$%&'*+.^_`|~0-9A-Za-z-]+")) &&
                it[1].all { char -> char == '\t' || char.code in 32..126 } }
            .associate { it[0] to it[1] }
        return mapOf(
            "items" to items.map { (uri, name) -> AndroidLocalMedia.entry(context, uri, name) },
            "start" to start,
            "position" to (extras?.get("position") as? Int)?.takeIf { it >= 0 },
            "explicit" to (shared || extras?.get("video_list_is_explicit") == true),
            "subtitles" to subtitles,
            "headers" to headers,
            "token" to token,
        )
    }
}
