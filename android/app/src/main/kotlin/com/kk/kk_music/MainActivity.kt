package com.kk.kk_music

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import androidx.documentfile.provider.DocumentFile
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.RandomAccessFile
import java.util.concurrent.Executors
import kotlin.math.min

class MainActivity : AudioServiceActivity() {

    companion object {
        private const val CHANNEL = "kk_music/media_store"
        private const val REQ_PICK_TREE = 9101
        private val AUDIO_EXTENSIONS = setOf("mp3", "m4a", "aac", "flac", "wav", "ogg", "opus")
        private val LYRIC_EXTENSIONS = setOf("lrc", "txt")
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var pendingTreeResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler(::onMethodCall)
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasAudioPermission())
            "scan" -> runAsync(result) { scan(call) }
            "artwork" -> runAsync(result) { artwork(call.argument<String>("uri").orEmpty()) }
            "pickTree" -> pickTree(result)
            "scanTree" -> runAsync(result) { scanTree(call.argument<String>("uri").orEmpty()) }
            "readRange" -> runAsync(result) { readRange(call) }
            "readSiblingLyric" -> runAsync(result) { readSiblingLyric(call) }
            else -> result.notImplemented()
        }
    }

    private fun runAsync(result: MethodChannel.Result, block: () -> Any?) {
        executor.execute {
            try {
                val value = block()
                mainHandler.post { result.success(value) }
            } catch (t: Throwable) {
                mainHandler.post { result.error("KK_ERROR", t.message ?: "unknown error", null) }
            }
        }
    }

    private fun hasAudioPermission(): Boolean {
        val permission = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }
        return ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED
    }

    // ---------------------------------------------------------------- MediaStore

    private fun scan(call: MethodCall): List<Map<String, Any?>> {
        if (!hasAudioPermission()) throw SecurityException("audio permission denied")

        val minDurationMs = call.argument<Number>("minDurationMs")?.toLong() ?: 60_000L
        val sinceModified = call.argument<Number>("sinceModified")?.toLong() ?: 0L

        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.ALBUM_ARTIST,
            MediaStore.Audio.Media.TRACK,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.DATE_MODIFIED,
            MediaStore.Audio.Media.DATE_ADDED
        )

        val selection = StringBuilder()
            .append(MediaStore.Audio.Media.IS_MUSIC).append(" != 0")
            .append(" AND ").append(MediaStore.Audio.Media.DURATION).append(" >= ?")
        val args = mutableListOf(minDurationMs.toString())
        if (sinceModified > 0L) {
            selection.append(" AND ").append(MediaStore.Audio.Media.DATE_MODIFIED).append(" > ?")
            args.add(sinceModified.toString())
        }

        val collection: Uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val out = ArrayList<Map<String, Any?>>()

        contentResolver.query(
            collection,
            projection,
            selection.toString(),
            args.toTypedArray(),
            MediaStore.Audio.Media.DATE_MODIFIED + " DESC"
        )?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val titleCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val albumIdCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val albumArtistCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ARTIST)
            val trackCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TRACK)
            val yearCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.YEAR)
            val durationCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val mimeCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
            val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val modifiedCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
            val addedCol = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_ADDED)

            while (cursor.moveToNext()) {
                val id = cursor.getLong(idCol)
                val data = cursor.getString(dataCol) ?: ""
                val folder = if (data.contains('/')) data.substringBeforeLast('/') else ""
                val albumId = cursor.getLong(albumIdCol)
                out.add(
                    mapOf(
                        "id" to id,
                        "title" to (cursor.getString(titleCol) ?: ""),
                        "artist" to (cursor.getString(artistCol) ?: ""),
                        "album" to (cursor.getString(albumCol) ?: ""),
                        "albumId" to albumId.toString(),
                        "albumArtist" to (cursor.getString(albumArtistCol) ?: ""),
                        "track" to cursor.getInt(trackCol),
                        "year" to cursor.getInt(yearCol),
                        "durationMs" to cursor.getLong(durationCol),
                        "sizeBytes" to cursor.getLong(sizeCol),
                        "mimeType" to (cursor.getString(mimeCol) ?: ""),
                        "path" to data,
                        "folderPath" to folder,
                        "dateModified" to cursor.getLong(modifiedCol),
                        "dateAdded" to cursor.getLong(addedCol),
                        "uri" to ContentUris.withAppendedId(collection, id).toString(),
                        "source" to "mediastore"
                    )
                )
            }
        }
        return out
    }

    private fun artwork(uriString: String): ByteArray? {
        if (uriString.isBlank()) return null
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(this, Uri.parse(uriString))
            retriever.embeddedPicture
        } catch (_: Throwable) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }
    }

    // ---------------------------------------------------------------- SAF folders

    private fun pickTree(result: MethodChannel.Result) {
        pendingTreeResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
        }
        try {
            startActivityForResult(intent, REQ_PICK_TREE)
        } catch (t: Throwable) {
            pendingTreeResult = null
            result.error("KK_ERROR", t.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_TREE) {
            val pending = pendingTreeResult
            pendingTreeResult = null
            val uri = data?.data
            if (resultCode == Activity.RESULT_OK && uri != null) {
                try {
                    contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                    )
                } catch (_: Throwable) {
                }
                pending?.success(uri.toString())
            } else {
                pending?.success(null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun scanTree(treeUri: String): List<Map<String, Any?>> {
        if (treeUri.isBlank()) return emptyList()
        val root = DocumentFile.fromTreeUri(this, Uri.parse(treeUri)) ?: return emptyList()
        val out = ArrayList<Map<String, Any?>>()
        val stack = ArrayDeque<Pair<DocumentFile, Int>>()
        stack.addLast(root to 0)

        while (stack.isNotEmpty() && out.size < 20_000) {
            val (dir, depth) = stack.removeLast()
            if (depth > 12) continue
            val children = try {
                dir.listFiles()
            } catch (_: Throwable) {
                emptyArray()
            }
            for (file in children) {
                val name = file.name ?: continue
                if (name.startsWith(".")) continue
                if (file.isDirectory) {
                    stack.addLast(file to depth + 1)
                    continue
                }
                val ext = name.substringAfterLast('.', "").lowercase()
                if (ext !in AUDIO_EXTENSIONS) continue
                out.add(safSongToMap(file))
            }
        }
        return out
    }

    private fun safSongToMap(file: DocumentFile): Map<String, Any?> {
        val uri = file.uri
        var title = (file.name ?: "Unknown").substringBeforeLast('.')
        var artist = ""
        var album = ""
        var durationMs = 0L
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(this, uri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)
                ?.takeIf { it.isNotBlank() }?.let { title = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)
                ?.takeIf { it.isNotBlank() }?.let { artist = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)
                ?.takeIf { it.isNotBlank() }?.let { album = it }
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()?.let { durationMs = it }
        } catch (_: Throwable) {
        } finally {
            try {
                retriever.release()
            } catch (_: Throwable) {
            }
        }

        val parent = file.parentFile?.uri?.toString() ?: ""
        return mapOf(
            "id" to 0,
            "title" to title,
            "artist" to artist,
            "album" to album,
            "albumId" to "saf_${album.ifBlank { "unknown" }}",
            "albumArtist" to artist,
            "track" to 0,
            "year" to 0,
            "durationMs" to durationMs,
            "sizeBytes" to file.length(),
            "mimeType" to (file.type ?: ""),
            "path" to uri.toString(),
            "folderPath" to parent,
            "dateModified" to (file.lastModified() / 1000L),
            "dateAdded" to (file.lastModified() / 1000L),
            "uri" to uri.toString(),
            "source" to "saf"
        )
    }

    // ---------------------------------------------------------------- file helpers

    private fun readRange(call: MethodCall): ByteArray? {
        val uriString = call.argument<String>("uri").orEmpty()
        if (uriString.isBlank()) return null
        val offset = call.argument<Number>("offset")?.toLong() ?: 0L
        val length = min(call.argument<Number>("length")?.toInt() ?: 0, 8 * 1024 * 1024)
        if (length <= 0) return null

        return if (uriString.startsWith("content://")) {
            contentResolver.openInputStream(Uri.parse(uriString))?.use { input ->
                var skipped = 0L
                while (skipped < offset) {
                    val skippedNow = input.skip(offset - skipped)
                    if (skippedNow <= 0) break
                    skipped += skippedNow
                }
                val buffer = ByteArray(length)
                var read = 0
                while (read < length) {
                    val count = input.read(buffer, read, length - read)
                    if (count <= 0) break
                    read += count
                }
                if (read == length) buffer else buffer.copyOf(read)
            }
        } else {
            try {
                RandomAccessFile(uriString, "r").use { raf ->
                    raf.seek(offset)
                    val buffer = ByteArray(length)
                    val read = raf.read(buffer)
                    if (read <= 0) null else buffer.copyOf(read)
                }
            } catch (_: Throwable) {
                null
            }
        }
    }

    private fun readSiblingLyric(call: MethodCall): ByteArray? {
        val pathOrUri = call.argument<String>("path").orEmpty()
        val folderUri = call.argument<String>("folderUri").orEmpty()
        if (pathOrUri.isBlank()) return null

        if (pathOrUri.startsWith("content://")) {
            val folder = if (folderUri.isNotBlank()) {
                DocumentFile.fromTreeUri(this, Uri.parse(folderUri))
            } else {
                DocumentFile.fromSingleUri(this, Uri.parse(pathOrUri))?.parentFile
            } ?: return null
            val base = (DocumentFile.fromSingleUri(this, Uri.parse(pathOrUri))?.name ?: "")
                .substringBeforeLast('.')
            if (base.isBlank()) return null
            val candidates = try {
                folder.listFiles()
            } catch (_: Throwable) {
                emptyArray()
            }
            for (candidate in candidates) {
                val name = candidate.name ?: continue
                val lower = name.lowercase()
                if (!lower.startsWith("$base.".lowercase())) continue
                if (LYRIC_EXTENSIONS.none { lower.endsWith(".$it") }) continue
                return try {
                    contentResolver.openInputStream(candidate.uri)?.use { it.readBytes() }
                } catch (_: Throwable) {
                    null
                }
            }
            return null
        }

        val songFile = File(pathOrUri)
        val parent = songFile.parentFile ?: return null
        val base = songFile.nameWithoutExtension
        val candidates = parent.listFiles() ?: return null
        for (candidate in candidates) {
            val name = candidate.name
            val lower = name.lowercase()
            if (!lower.startsWith("$base.".lowercase())) continue
            if (LYRIC_EXTENSIONS.none { lower.endsWith(".$it") }) continue
            return try {
                candidate.readBytes()
            } catch (_: Throwable) {
                null
            }
        }
        return null
    }
}