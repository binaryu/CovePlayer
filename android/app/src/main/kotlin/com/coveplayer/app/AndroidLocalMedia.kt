package com.coveplayer.app

import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.storage.StorageManager
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.system.Os
import java.io.File
import java.util.Locale

internal object AndroidLocalMedia {
    fun videos(context: Context): List<Map<String, Any?>> {
        val resolver = context.contentResolver
        val collection = MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        val modern = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
        val columns = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.DATE_MODIFIED,
            MediaStore.Video.Media.DURATION,
            if (modern) MediaStore.Video.Media.RELATIVE_PATH else MediaStore.Video.Media.DATA,
            if (modern) MediaStore.Video.Media.VOLUME_NAME else MediaStore.Video.Media.DISPLAY_NAME,
        )
        return resolver.query(collection, columns, null, null, null)?.use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    val name = cursor.getString(1) ?: continue
                    val legacyPath = if (modern) null else cursor.getString(5)?.let(::File)
                    val legacyLocation = legacyPath?.let { storageLocation(context, it) }
                    val volume = if (modern) cursor.getString(6).orEmpty() else legacyLocation?.first.orEmpty()
                    val folder = if (modern) {
                        cursor.getString(5).orEmpty().trimEnd('/')
                    } else {
                        legacyLocation?.second ?: legacyPath?.parent.orEmpty().trim('/')
                    }
                    val uri = ContentUris.withAppendedId(
                        if (modern && volume.isNotEmpty()) MediaStore.Video.Media.getContentUri(volume)
                        else collection,
                        cursor.getLong(0),
                    )
                    add(mapOf(
                        "uri" to uri.toString(),
                        "name" to name,
                        "identity" to if (volume.isNotEmpty()) storageKey(volume, folder, legacyPath?.name ?: name) else null,
                        "folder" to folder,
                        "volume" to volume.ifEmpty { "external" }.let { if (it == "primary") "external_primary" else it },
                        "size" to cursor.getLong(2),
                        "lastModified" to cursor.getLong(3) * 1000,
                        "duration" to cursor.getLong(4),
                    ))
                }
            }
        } ?: error("Unable to read the Android video index.")
    }

    fun documentIdentity(uri: Uri, id: String): String {
        if (uri.authority == "com.android.externalstorage.documents" && ':' in id) {
            val path = id.substringAfter(':')
            return storageKey(id.substringBefore(':'), path.substringBeforeLast('/', ""), path.substringAfterLast('/'))
        }
        return "document:${uri.authority}:$id"
    }

    fun identity(context: Context, uri: Uri): String? {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return null
        val resolver = context.contentResolver
        if (DocumentsContract.isDocumentUri(context, uri)) {
            val id = DocumentsContract.getDocumentId(uri)
            if (uri.authority == "com.android.externalstorage.documents") return documentIdentity(uri, id)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && uri.authority == "media") {
            runCatching {
                resolver.query(uri, arrayOf(
                    MediaStore.MediaColumns.VOLUME_NAME,
                    MediaStore.MediaColumns.RELATIVE_PATH,
                    MediaStore.MediaColumns.DISPLAY_NAME,
                ), null, null, null)?.use { cursor ->
                    if (!cursor.moveToFirst()) return@use null
                    val volume = cursor.getString(0) ?: return@use null
                    if (volume == "external") return@use null
                    val name = cursor.getString(2) ?: return@use null
                    storageKey(volume, cursor.getString(1).orEmpty(), name)
                }
            }.getOrNull()?.let { return it }
        }
        val file = runCatching {
            resolver.openFileDescriptor(uri, "r")?.use {
                File(Os.readlink("/proc/self/fd/${it.fd}")).takeIf { path -> path.isAbsolute && path.isFile }
            }
        }.getOrNull()
        if (file != null) {
            storageLocation(context, file)?.let { (volume, folder) ->
                return storageKey(volume, folder, file.name)
            }
        }
        return if (DocumentsContract.isDocumentUri(context, uri)) {
            documentIdentity(uri, DocumentsContract.getDocumentId(uri))
        } else null
    }

    private fun storageLocation(context: Context, file: File): Pair<String, String>? {
        val volume = context.getSystemService(StorageManager::class.java)?.getStorageVolume(file) ?: return null
        val volumeId = if (volume.isPrimary) "primary" else volume.uuid ?: return null
        val directory = when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.R -> volume.directory
            volume.isPrimary -> android.os.Environment.getExternalStorageDirectory()
            else -> File("/storage", volumeId)
        } ?: return null
        if (!file.toPath().startsWith(directory.toPath())) return null
        return volumeId.lowercase(Locale.ROOT) to file.relativeTo(directory).invariantSeparatorsPath.substringBeforeLast('/', "")
    }

    fun entry(context: Context, uri: Uri, title: String? = null): Map<String, Any?> {
        val resolver = context.contentResolver
        val content = uri.scheme == ContentResolver.SCHEME_CONTENT
        require(content || ((uri.scheme == "http" || uri.scheme == "https") && !uri.host.isNullOrEmpty()))
        if (content) {
            resolver.openAssetFileDescriptor(uri, "r")?.use { }
                ?: throw java.io.FileNotFoundException()
        }
        val name = if (content) runCatching {
            resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { if (it.moveToFirst()) it.getString(0) else null }
        }.getOrNull() else null
        return mapOf(
            "uri" to uri.toString(),
            "title" to title,
            "name" to name,
            "identity" to if (content) runCatching { identity(context, uri) }.getOrNull() else null,
        )
    }

    private fun storageKey(volume: String, folder: String, name: String): String {
        val volumeId = volume.lowercase(Locale.ROOT).let { if (it == "external_primary") "primary" else it }
        val path = listOf(folder.trim('/'), name).filter { it.isNotEmpty() }.joinToString("/")
        return "storage:$volumeId:$path"
    }
}
