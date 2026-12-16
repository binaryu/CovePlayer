package com.coveplayer.app

import android.content.ContentResolver
import android.content.Context
import android.net.Uri
import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import android.os.Build
import android.os.storage.StorageManager
import android.provider.DocumentsContract
import android.system.Os
import java.io.ByteArrayOutputStream
import java.io.File

/** Small SAF boundary for user-selected local media folders. */
object DocumentTreeBrowser {
    private const val externalStorageAuthority = "com.android.externalstorage.documents"

    private val projection = arrayOf(
        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        DocumentsContract.Document.COLUMN_MIME_TYPE,
        DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        DocumentsContract.Document.COLUMN_SIZE,
    )

    fun canRead(resolver: ContentResolver, treeUri: String): Boolean = runCatching {
        val tree = Uri.parse(treeUri)
        require(tree.scheme == ContentResolver.SCHEME_CONTENT)
        document(resolver, treeUri, null)
        true
    }.getOrDefault(false)

    fun siblingsForOpenedVideo(context: Context, uri: Uri): Map<String, Any?>? {
        val resolver = context.contentResolver
        if (DocumentsContract.isTreeUri(uri)) {
            val siblings = runCatching {
                val parentId = DocumentsContract.findDocumentPath(resolver, uri)
                    ?.path?.dropLast(1)?.lastOrNull() ?: return@runCatching null
                val parent = DocumentsContract.buildDocumentUriUsingTree(uri, parentId)
                mapOf("treeUri" to uri.toString(), "files" to list(resolver, uri.toString(), parent.toString()))
            }.getOrNull()
            if (siblings != null) return siblings
        }

        val file = runCatching {
            resolver.openFileDescriptor(uri, "r")?.use { descriptor ->
                File(Os.readlink("/proc/self/fd/${descriptor.fd}")).takeIf { it.isAbsolute && it.isFile }
            }
        }.getOrNull()
        val documentId = when {
            uri.authority == externalStorageAuthority && DocumentsContract.isDocumentUri(context, uri) ->
                DocumentsContract.getDocumentId(uri)
            file != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> {
                val volume = context.getSystemService(StorageManager::class.java)?.getStorageVolume(file)
                val directory = volume?.directory
                val volumeId = if (volume?.isPrimary == true) "primary" else volume?.uuid
                if (directory != null && volumeId != null && file.toPath().startsWith(directory.toPath())) {
                    "$volumeId:${file.relativeTo(directory).invariantSeparatorsPath}"
                } else null
            }
            else -> null
        }
        if (documentId != null) {
            val separator = documentId.indexOf(':')
            if (separator >= 0) {
                val relativeParent = documentId.substring(separator + 1).substringBeforeLast('/', "")
                val parentId = documentId.substring(0, separator + 1) + relativeParent
                for (permission in resolver.persistedUriPermissions) {
                    val tree = permission.uri
                    if (!permission.isReadPermission || tree.authority != externalStorageAuthority ||
                        !DocumentsContract.isTreeUri(tree)
                    ) continue
                    val siblings = runCatching {
                        val parent = DocumentsContract.buildDocumentUriUsingTree(tree, parentId)
                        list(resolver, tree.toString(), parent.toString())
                    }.getOrNull()
                    if (siblings != null) return mapOf("treeUri" to tree.toString(), "files" to siblings)
                }
            }
        }
        val files = file?.parentFile?.listFiles()?.filter { it.isFile && it.canRead() } ?: return null
        return mapOf("files" to files.map { mapOf("uri" to Uri.fromFile(it).toString(), "name" to it.name) })
    }

    fun list(
        resolver: ContentResolver,
        treeUri: String,
        parentUri: String?,
    ): List<Map<String, Any?>> {
        val tree = Uri.parse(treeUri)
        val parent = parentUri?.let(Uri::parse)
            ?: DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree),
            )
        requireOwned(resolver, tree, parent)
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree,
            DocumentsContract.getDocumentId(parent),
        )
        return resolver.query(children, projection, null, null, null)?.use { cursor ->
            buildList {
                while (cursor.moveToNext()) add(row(tree, cursor))
            }
        } ?: emptyList()
    }

    fun document(
        resolver: ContentResolver,
        treeUri: String,
        documentUri: String?,
    ): Map<String, Any?> {
        val tree = Uri.parse(treeUri)
        val document = documentUri?.let(Uri::parse)
            ?: DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree),
            )
        requireOwned(resolver, tree, document)
        return resolver.query(document, projection, null, null, null)?.use { cursor ->
            if (!cursor.moveToFirst()) error("The selected local media document is unavailable.")
            row(tree, cursor)
        } ?: error("The selected local media document is unavailable.")
    }

    fun readBytes(
        resolver: ContentResolver,
        treeUri: String,
        documentUri: String,
        maxBytes: Int,
    ): ByteArray {
        require(maxBytes > 0)
        val tree = Uri.parse(treeUri)
        val document = Uri.parse(documentUri)
        requireOwned(resolver, tree, document)
        return resolver.openInputStream(document)?.use { input ->
            val output = ByteArrayOutputStream()
            val buffer = ByteArray(8192)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                if (output.size() + count > maxBytes) {
                    error("The subtitle file is too large.")
                }
                output.write(buffer, 0, count)
            }
            output.toByteArray()
        } ?: error("The subtitle file is unavailable.")
    }

    fun videoThumbnail(
        resolver: ContentResolver,
        uriValue: String,
        treeUri: String?,
    ): ByteArray? {
        val uri = Uri.parse(uriValue)
        if (treeUri != null) {
            requireOwned(resolver, Uri.parse(treeUri), uri)
        } else {
            require(uri.scheme == ContentResolver.SCHEME_FILE || uri.authority == "media")
        }
        val retriever = MediaMetadataRetriever()
        try {
            return resolver.openAssetFileDescriptor(uri, "r")?.use { descriptor ->
                retriever.setDataSource(
                    descriptor.fileDescriptor,
                    descriptor.startOffset,
                    descriptor.length.takeIf { it >= 0L } ?: Long.MAX_VALUE,
                )
                val firstFrame = retriever.getFrameAtTime(
                    1_000_000L,
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
                )
                var selectedFrame = firstFrame
                if (firstFrame == null || isBlackOrSolid(firstFrame)) {
                    val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                        ?.toLongOrNull()
                    if (durationMs != null && durationMs > 0) {
                        val alternate = retriever.getFrameAtTime(
                            durationMs * 1_000L / 3,
                            MediaMetadataRetriever.OPTION_CLOSEST,
                        )
                        if (alternate != null) {
                            if (firstFrame != null && isBlackOrSolid(alternate)) {
                                alternate.recycle()
                            } else {
                                firstFrame?.recycle()
                                selectedFrame = alternate
                            }
                        }
                    }
                }
                val frame = selectedFrame ?: return@use null
                val scaled = if (frame.width > 320 || frame.height > 320) {
                    val factor = 320f / maxOf(frame.width, frame.height)
                    Bitmap.createScaledBitmap(
                        frame,
                        (frame.width * factor).toInt().coerceAtLeast(1),
                        (frame.height * factor).toInt().coerceAtLeast(1),
                        true,
                    ).also { frame.recycle() }
                } else frame
                ByteArrayOutputStream().use { output ->
                    scaled.compress(Bitmap.CompressFormat.JPEG, 75, output)
                    scaled.recycle()
                    output.toByteArray()
                }
            }
        } finally {
            retriever.release()
        }
    }

    private fun isBlackOrSolid(frame: Bitmap): Boolean {
        val gridSize = 8
        val blackLevel = 24
        val solidTolerance = 12
        val darkest = intArrayOf(255, 255, 255)
        val brightest = IntArray(3)
        val channels = IntArray(3)
        for (row in 0 until gridSize) {
            val y = (2 * row + 1) * frame.height / (2 * gridSize)
            for (column in 0 until gridSize) {
                val x = (2 * column + 1) * frame.width / (2 * gridSize)
                val pixel = frame.getPixel(x, y)
                channels[0] = Color.red(pixel)
                channels[1] = Color.green(pixel)
                channels[2] = Color.blue(pixel)
                for (channel in channels.indices) {
                    darkest[channel] = minOf(darkest[channel], channels[channel])
                    brightest[channel] = maxOf(brightest[channel], channels[channel])
                }
            }
        }
        return brightest.all { it <= blackLevel } ||
            channels.indices.all { brightest[it] - darkest[it] <= solidTolerance }
    }

    private fun requireOwned(resolver: ContentResolver, tree: Uri, document: Uri) {
        require(tree.scheme == ContentResolver.SCHEME_CONTENT)
        require(document.scheme == ContentResolver.SCHEME_CONTENT)
        require(tree.authority == document.authority)
        val root = DocumentsContract.buildDocumentUriUsingTree(
            tree,
            DocumentsContract.getTreeDocumentId(tree),
        )
        if (DocumentsContract.getDocumentId(root) == DocumentsContract.getDocumentId(document)) {
            return
        }
        require(DocumentsContract.isChildDocument(resolver, root, document))
    }

    private fun row(tree: Uri, cursor: android.database.Cursor): Map<String, Any?> {
        val id = cursor.getString(0)
        val mimeType = cursor.getString(2)
        return mapOf(
            "uri" to DocumentsContract.buildDocumentUriUsingTree(tree, id).toString(),
            "name" to (cursor.getString(1) ?: "Local media"),
            "identity" to AndroidLocalMedia.documentIdentity(tree, id),
            "mimeType" to mimeType,
            "isDirectory" to (mimeType == DocumentsContract.Document.MIME_TYPE_DIR),
            "lastModified" to cursor.getLong(3).takeIf { it > 0 },
            "size" to cursor.getLong(4).takeIf { it >= 0 },
        )
    }
}
