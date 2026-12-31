package com.kk.kk_music

import android.Manifest
import android.app.Activity
import android.content.ContentUris
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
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
        private const val REQ_PICK_FILES = 9102
        private const val REQ_DELETE = 9103
        private val AUDIO_EXTENSIONS = setOf("mp3", "m4a", "aac", "flac", "wav", "ogg", "opus")
        private val LYRIC_EXTENSIONS = setOf("lrc", "txt")
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var pendingTreeResult: MethodChannel.Result? = null
    private var pendingFilesResult: MethodChannel.Result? = null
    private var pendingDeleteResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(::onMethodCall)
        // 永久失焦（微信语音 / 通话）后观察打断方停止播放，通知 Dart 续播
        AudioFocusResumeWatcher.attach(messenger, this)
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
            "pickTree" -> pickTree(result, call.argument<String>("initialPath"))
            "canAccessFolder" -> result.success(canAccessFolder(call.argument<String>("path").orEmpty()))
            "scanTree" -> runAsync(result) {
                scanTree(
                    call.argument<String>("uri").orEmpty(),
                    call.argument<Boolean>("resolveMediaStore") == true,
                )
            }
            "pickFiles" -> pickFiles(result)
            "deleteSong" -> {
                val uri = call.argument<String>("uri")
                val path = call.argument<String>("path")
                deleteSongs(listOf(mapOf("uri" to uri, "path" to path)), result)
            }
            "deleteSongs" -> deleteSongs(
                call.argument<List<Any?>>("items").orEmpty().mapNotNull { it as? Map<*, *> },
                result,
            )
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

    private val scanProjection = arrayOf(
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

    private fun scan(call: MethodCall): List<Map<String, Any?>> {
        if (!hasAudioPermission()) throw SecurityException("audio permission denied")

        val minDurationMs = call.argument<Number>("minDurationMs")?.toLong() ?: 60_000L
        val sinceModified = call.argument<Number>("sinceModified")?.toLong() ?: 0L

        val selection = StringBuilder()
            .append(MediaStore.Audio.Media.IS_MUSIC).append(" != 0")
            .append(" AND ").append(MediaStore.Audio.Media.DURATION).append(" >= ?")
        val args = mutableListOf(minDurationMs.toString())
        if (sinceModified > 0L) {
            selection.append(" AND ").append(MediaStore.Audio.Media.DATE_MODIFIED).append(" > ?")
            args.add(sinceModified.toString())
        }
        return queryMediaStore(selection.toString(), args.toTypedArray())
    }

    /** 查询 MediaStore 音频，并把每一行转成 Dart 侧约定的 Map。 */
    private fun queryMediaStore(selection: String, args: Array<String>): List<Map<String, Any?>> {
        val out = ArrayList<Map<String, Any?>>()
        contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            scanProjection,
            selection,
            args,
            MediaStore.Audio.Media.DATE_MODIFIED + " DESC"
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                out.add(readSongRow(cursor))
            }
        }
        return out
    }

    private fun readSongRow(cursor: Cursor): Map<String, Any?> {
        fun text(column: String) = cursor.getString(cursor.getColumnIndexOrThrow(column)) ?: ""
        fun long(column: String) = cursor.getLong(cursor.getColumnIndexOrThrow(column))
        fun int(column: String) = cursor.getInt(cursor.getColumnIndexOrThrow(column))

        val id = long(MediaStore.Audio.Media._ID)
        val data = text(MediaStore.Audio.Media.DATA)
        val folder = if (data.contains('/')) data.substringBeforeLast('/') else ""
        return mapOf(
            "id" to id,
            "title" to text(MediaStore.Audio.Media.TITLE),
            "artist" to text(MediaStore.Audio.Media.ARTIST),
            "album" to text(MediaStore.Audio.Media.ALBUM),
            "albumId" to long(MediaStore.Audio.Media.ALBUM_ID).toString(),
            "albumArtist" to text(MediaStore.Audio.Media.ALBUM_ARTIST),
            "track" to int(MediaStore.Audio.Media.TRACK),
            "year" to int(MediaStore.Audio.Media.YEAR),
            "durationMs" to long(MediaStore.Audio.Media.DURATION),
            "sizeBytes" to long(MediaStore.Audio.Media.SIZE),
            "mimeType" to text(MediaStore.Audio.Media.MIME_TYPE),
            "path" to data,
            "folderPath" to folder,
            "dateModified" to long(MediaStore.Audio.Media.DATE_MODIFIED),
            "dateAdded" to long(MediaStore.Audio.Media.DATE_ADDED),
            "uri" to ContentUris.withAppendedId(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, id).toString(),
            "source" to "mediastore"
        )
    }

    /** 按文件路径在 MediaStore 中查找（手动添加时用于避免与扫描结果重复）。 */
    private fun mediaStoreSongByPath(path: String): Map<String, Any?>? {
        if (!hasAudioPermission()) return null
        return try {
            queryMediaStore("${MediaStore.Audio.Media.DATA} = ?", arrayOf(path)).firstOrNull()
        } catch (_: Throwable) {
            null
        }
    }

    /** SAF documentId（primary:Music/a.mp3）→ 文件系统路径。 */
    private fun documentIdToPath(documentId: String): String? {
        val volume = documentId.substringBefore(':', "")
        val rel = documentId.substringAfter(':', "")
        if (volume.isEmpty()) return null
        val root = if (volume == "primary") "/storage/emulated/0" else "/storage/$volume"
        return if (rel.isBlank()) root else "$root/$rel"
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

    private fun pickTree(result: MethodChannel.Result, initialPath: String? = null) {
        pendingTreeResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
            // 尽量让选择器直接打开歌曲所在目录（Android 11+ 支持子目录提示，低版本忽略）
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !initialPath.isNullOrBlank()) {
                initialDocumentUri(initialPath)?.let { putExtra(DocumentsContract.EXTRA_INITIAL_URI, it) }
            }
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
                persistDocumentPermission(uri, prefix = true)
                pending?.success(uri.toString())
            } else {
                pending?.success(null)
            }
            return
        }
        if (requestCode == REQ_PICK_FILES) {
            val pending = pendingFilesResult
            pendingFilesResult = null
            val uris = mutableListOf<Uri>()
            data?.clipData?.let { clip ->
                for (i in 0 until clip.itemCount) {
                    clip.getItemAt(i).uri?.let(uris::add)
                }
            }
            if (uris.isEmpty()) data?.data?.let(uris::add)
            if (resultCode != Activity.RESULT_OK || uris.isEmpty() || pending == null) {
                pending?.success(emptyList<Map<String, Any?>>())
                return
            }
            for (uri in uris) persistDocumentPermission(uri)
            runAsync(pending) { uris.mapNotNull { documentToSongMap(it) } }
            return
        }
        if (requestCode == REQ_DELETE) {
            finishDelete(resultCode == Activity.RESULT_OK)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    /** 持久化文档权限：优先读写（删除需要），失败时退回只读。 */
    private fun persistDocumentPermission(uri: Uri, prefix: Boolean = false) {
        val base = if (prefix) Intent.FLAG_GRANT_PREFIX_URI_PERMISSION else 0
        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or base
            )
        } catch (_: Throwable) {
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or base
                )
            } catch (_: Throwable) {
            }
        }
    }

    /** 手动选择音频文件（可多选），返回歌曲 Map 列表。 */
    private fun pickFiles(result: MethodChannel.Result) {
        pendingFilesResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            type = "audio/*"
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
            )
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        try {
            startActivityForResult(intent, REQ_PICK_FILES)
        } catch (t: Throwable) {
            pendingFilesResult = null
            result.error("KK_ERROR", t.message, null)
        }
    }

    /** 优先解析为 MediaStore 记录（避免与扫描结果重复），否则按 SAF 文档返回。 */
    private fun documentToSongMap(uri: Uri): Map<String, Any?>? {
        val documentId = try {
            DocumentsContract.getDocumentId(uri)
        } catch (_: Throwable) {
            null
        }
        if (documentId != null) {
            val path = documentIdToPath(documentId)
            if (path != null) mediaStoreSongByPath(path)?.let { return it }
        }
        val file = DocumentFile.fromSingleUri(this, uri) ?: return null
        if (file.isDirectory || !file.exists()) return null
        val name = file.name ?: return null
        val ext = name.substringAfterLast('.', "").lowercase()
        if (ext !in AUDIO_EXTENSIONS) return null
        return safSongToMap(file, resolveMediaStore = false)
    }

    /** 待确认的批量删除：已直接删除成功的 key、失败的 key、等待系统确认的条目 */
    private var pendingDeleteDone: MutableList<String> = mutableListOf()
    private var pendingDeleteFailed: MutableList<String> = mutableListOf()
    private var pendingDeleteItems: List<Map<*, *>> = emptyList()

    /**
     * 批量删除歌曲文件，返回 {deleted: [key], failed: [key], cancelled: bool}（key 为 uri，无 uri 时为 path）。
     * - MediaStore 条目：合并成一次系统确认（createDeleteRequest，Android 11+）
     * - 其它 SAF 文档：优先按文件路径找到 MediaStore 记录走系统确认；否则 deleteDocument（需要目录写权限）
     * - 普通路径：直接删除文件
     */
    private fun deleteSongs(raw: List<Map<*, *>>, result: MethodChannel.Result) {
        if (pendingDeleteResult != null) {
            result.error("KK_BUSY", "delete in progress", null)
            return
        }
        val items = raw.map { mapOf("uri" to it["uri"] as? String, "path" to it["path"] as? String) }
        if (items.isEmpty()) {
            result.success(mapOf("deleted" to emptyList<String>(), "failed" to emptyList<String>(), "cancelled" to false))
            return
        }
        fun keyOf(item: Map<*, *>) = (item["uri"] as? String)?.takeIf { it.isNotBlank() } ?: (item["path"] as? String) ?: ""

        val mediaUris = LinkedHashMap<String, MutableList<Map<*, *>>>()
        val deleted = mutableListOf<String>()
        val failed = mutableListOf<String>()
        for (item in items) {
            val uri = item["uri"] as? String
            val path = item["path"] as? String
            when {
                uri != null && uri.startsWith("content://media/") ->
                    mediaUris.getOrPut(uri) { mutableListOf() }.add(item)
                uri != null && uri.startsWith("content://") -> {
                    val mediaUri = path?.takeIf { it.startsWith("/") }
                        ?.let { mediaStoreSongByPath(it)?.get("uri") as? String }
                    if (mediaUri != null) {
                        mediaUris.getOrPut(mediaUri) { mutableListOf() }.add(item)
                    } else {
                        val ok = try {
                            DocumentsContract.deleteDocument(contentResolver, Uri.parse(uri))
                        } catch (_: Throwable) {
                            false
                        }
                        if (ok) deleted.add(keyOf(item)) else failed.add(keyOf(item))
                    }
                }
                path != null && path.isNotBlank() -> {
                    val ok = try {
                        File(path).delete()
                    } catch (_: Throwable) {
                        false
                    }
                    if (ok) deleted.add(keyOf(item)) else failed.add(keyOf(item))
                }
                else -> failed.add(keyOf(item))
            }
        }
        if (mediaUris.isEmpty()) {
            result.success(mapOf("deleted" to deleted, "failed" to failed, "cancelled" to false))
            return
        }
        val waiting = mediaUris.values.flatten()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            var removed = 0
            for (uri in mediaUris.keys) {
                removed += try {
                    contentResolver.delete(Uri.parse(uri), null, null)
                } catch (_: Throwable) {
                    0
                }
            }
            if (removed > 0) deleted.addAll(waiting.map { keyOf(it) })
            else failed.addAll(waiting.map { keyOf(it) })
            result.success(mapOf("deleted" to deleted, "failed" to failed, "cancelled" to (removed == 0)))
            return
        }
        pendingDeleteResult = result
        pendingDeleteDone = deleted
        pendingDeleteFailed = failed
        pendingDeleteItems = waiting
        try {
            val request = MediaStore.createDeleteRequest(contentResolver, mediaUris.keys.map { Uri.parse(it) })
            startIntentSenderForResult(request.intentSender, REQ_DELETE, null, 0, 0, 0)
        } catch (t: Throwable) {
            pendingDeleteResult = null
            result.error("KK_ERROR", t.message, null)
        }
    }

    private fun finishDelete(ok: Boolean) {
        val pending = pendingDeleteResult
        val deleted = pendingDeleteDone
        val failed = pendingDeleteFailed
        val waiting = pendingDeleteItems
        pendingDeleteResult = null
        pendingDeleteDone = mutableListOf()
        pendingDeleteFailed = mutableListOf()
        pendingDeleteItems = emptyList()
        if (ok) {
            deleted.addAll(waiting.map { (it["uri"] as? String)?.takeIf { k -> k.isNotBlank() } ?: (it["path"] as? String) ?: "" })
        } else {
            failed.addAll(waiting.map { (it["uri"] as? String)?.takeIf { k -> k.isNotBlank() } ?: (it["path"] as? String) ?: "" })
        }
        pending?.success(
            mapOf(
                "deleted" to deleted.distinct(),
                "failed" to failed.distinct(),
                "cancelled" to !ok,
            )
        )
    }

    private fun scanTree(treeUri: String, resolveMediaStore: Boolean = false): List<Map<String, Any?>> {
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
                out.add(safSongToMap(file, resolveMediaStore))
            }
        }
        return out
    }

    private fun safSongToMap(file: DocumentFile, resolveMediaStore: Boolean = false): Map<String, Any?> {
        val uri = file.uri
        if (resolveMediaStore) {
            val documentId = try {
                DocumentsContract.getDocumentId(uri)
            } catch (_: Throwable) {
                null
            }
            val existing = documentId?.let { documentIdToPath(it) }?.let { mediaStoreSongByPath(it) }
            if (existing != null) return existing
        }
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

        // 1) 直接读取：Android 10 及以下，或应用自己拥有的目录
        val direct = parent.listFiles()
        if (direct != null) {
            for (candidate in direct) {
                val lower = candidate.name.lowercase()
                if (!lower.startsWith("$base.".lowercase())) continue
                if (LYRIC_EXTENSIONS.none { lower.endsWith(".$it") }) continue
                val bytes = try {
                    candidate.readBytes()
                } catch (_: Throwable) {
                    null
                }
                if (bytes != null && bytes.isNotEmpty()) return bytes
            }
        }

        // 2) Android 11+ 分区存储：.lrc 不是媒体文件，通过用户授权过的 SAF 树读取
        return readLyricThroughGrantedTree(parent.absolutePath, base)
    }

    // ---------------------------------------------------------------- shared storage paths

    /** /sdcard、/mnt/sdcard 统一成 /storage/emulated/0 */
    private fun normalizeStoragePath(path: String): String = when {
        path.startsWith("/sdcard/") || path == "/sdcard" ->
            "/storage/emulated/0" + path.removePrefix("/sdcard")
        path.startsWith("/mnt/sdcard/") || path == "/mnt/sdcard" ->
            "/storage/emulated/0" + path.removePrefix("/mnt/sdcard")
        else -> path
    }

    /** 共享存储路径 → (卷名, 卷内相对路径)。/storage/emulated/0/Music/a → ("primary", "Music/a") */
    private fun toDocumentLocation(path: String): Pair<String, String>? {
        val match = Regex("^/storage/([^/]+)(/.*)?$").find(normalizeStoragePath(path)) ?: return null
        val volume = if (match.groupValues[1] == "emulated") "primary" else match.groupValues[1]
        return volume to match.groupValues[2].trimStart('/')
    }

    private fun storageRoot(volume: String): String =
        if (volume == "primary") "/storage/emulated/0" else "/storage/$volume"

    private fun initialDocumentUri(path: String): Uri? {
        val (volume, rel) = toDocumentLocation(path) ?: return null
        val docId = if (rel.isBlank()) volume else "$volume:$rel"
        return DocumentsContract.buildDocumentUri("com.android.externalstorage.documents", docId)
    }

    /** 已持久化授权的外部存储树：treeUri to (treeDocId, 卷, 卷内目录) */
    private fun grantedStorageTrees(): List<Triple<Uri, String, Pair<String, String>>> {
        return contentResolver.persistedUriPermissions
            .filter { it.isReadPermission && it.uri.authority == "com.android.externalstorage.documents" }
            .mapNotNull { permission ->
                val treeId = try {
                    DocumentsContract.getTreeDocumentId(permission.uri)
                } catch (_: Throwable) {
                    return@mapNotNull null
                }
                val volume = treeId.substringBefore(':')
                val rel = treeId.substringAfter(':', "").trimStart('/')
                Triple(permission.uri, treeId, volume to rel)
            }
    }

    /** 目录是否已能读取 .lrc：低版本有存储权限即可；否则需要覆盖该目录的 SAF 树授权 */
    private fun canAccessFolder(path: String): Boolean {
        val (volume, rel) = toDocumentLocation(path) ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q && hasAudioPermission()) return true
        val full = normalizeStoragePath(path).trimEnd('/')
        return grantedStorageTrees().any { (_, _, base) ->
            base.first == volume && (full == storageRoot(volume) + "/" + base.second ||
                full.startsWith(storageRoot(volume) + "/" + base.second + "/") ||
                base.second.isBlank())
        }
    }

    /**
     * 通过已授权的 SAF 树读取同名歌词。
     * 先用 ExternalStorageProvider 的 documentId 规则直接拼出文件（无需列目录，最快），
     * 失败再从树根逐级按名字进入目录后列出文件匹配。
     */
    private fun readLyricThroughGrantedTree(parentPath: String, base: String): ByteArray? {
        val (volume, relParent) = toDocumentLocation(parentPath) ?: return null
        val parentFull = normalizeStoragePath(parentPath).trimEnd('/')

        for ((treeUri, treeDocId, base) in grantedStorageTrees()) {
            val (treeVolume, treeRel) = base
            if (treeVolume != volume) continue
            val treeFullPath = storageRoot(volume) + "/" + treeRel
            if (treeRel.isNotBlank() && parentFull != treeFullPath && !parentFull.startsWith("$treeFullPath/")) continue
            val underTree = if (treeRel.isBlank()) relParent else parentFull.removePrefix("$treeFullPath/").trimStart('/')

            // 快速路径：primary:Music/A/song.lrc（目录为树根时不加空段，避免出现 "//"）
            for (ext in LYRIC_EXTENSIONS) {
                for (name in listOf("$base.$ext", "$base.${ext.uppercase()}")) {
                    val docId = listOfNotNull(treeDocId, underTree.takeIf { it.isNotBlank() }, name)
                        .joinToString("/")
                    val docUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, docId)
                    val bytes = try {
                        contentResolver.openInputStream(docUri)?.use { it.readBytes() }
                    } catch (_: Throwable) {
                        null
                    }
                    if (bytes != null && bytes.isNotEmpty()) return bytes
                }
            }

            // 回退路径：从树根逐级进入目录后列文件（大小写不敏感）
            var dir = DocumentFile.fromTreeUri(this, treeUri) ?: continue
            if (underTree.isNotBlank()) {
                for (segment in underTree.split('/').filter { it.isNotBlank() }) {
                    dir = dir.listFiles().firstOrNull {
                        it.isDirectory && it.name.equals(segment, ignoreCase = true)
                    } ?: break
                }
                if (!dir.isDirectory) continue
            }
            val candidates = try {
                dir.listFiles()
            } catch (_: Throwable) {
                emptyArray()
            }
            for (candidate in candidates) {
                val lower = candidate.name?.lowercase() ?: continue
                if (!lower.startsWith("$base.".lowercase())) continue
                if (LYRIC_EXTENSIONS.none { lower.endsWith(".$it") }) continue
                val bytes = try {
                    contentResolver.openInputStream(candidate.uri)?.use { it.readBytes() }
                } catch (_: Throwable) {
                    null
                }
                if (bytes != null && bytes.isNotEmpty()) return bytes
            }
        }
        return null
    }
}