package io.github.nickbanana.vaulttrip

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException
import java.util.concurrent.Executors

/**
 * 旅途資料夾的 SAF（Storage Access Framework）存取。
 *
 * Dart 端的 `SafVaultStorage` 透過 `vault_trip/saf` 這個 channel 呼叫這裡。
 * 路徑都是相對於使用者選的資料夾（tree URI）、以 `/` 分隔；檔名比對以顯示名稱為準。
 */
class MainActivity : FlutterActivity() {
    private val channelName = "vault_trip/saf"
    private val pickRequestCode = 4201
    private var pendingPick: MethodChannel.Result? = null

    // 分享進來的文字，等 Dart 端取走
    private var pendingShare: String? = null

    // 點 https 連結（AI 協作）開進來的網址，等 Dart 端取走
    private var pendingLink: String? = null
    private var shareChannel: MethodChannel? = null

    // SAF 的查詢與讀寫都是 IO，放到背景執行緒，結果再回到主執行緒
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private class SafError(val code: String, message: String) : Exception(message)

    private data class Child(
        val docId: String,
        val name: String,
        val isDir: Boolean,
        val modified: Long?,
        val size: Long?,
    )

    // ---- 接收分享與連結 ----

    override fun onCreate(savedInstanceState: Bundle?) {
        // 重建畫面或從最近使用清單回來時，intent 還是舊的分享，不可再處理一次
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) {
            pendingShare = sharedText(intent)
            pendingLink = appLink(intent)
        }
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        sharedText(intent)?.let {
            pendingShare = it
            shareChannel?.invokeMethod("sharedTextAvailable", null)
        }
        appLink(intent)?.let {
            pendingLink = it
            shareChannel?.invokeMethod("linkAvailable", null)
        }
    }

    /** 只收 AI 連結的網址；是不是這一版的路徑、內容是什麼由 Dart 端判斷 */
    private fun appLink(intent: Intent): String? {
        val uri = intent.data ?: return null
        val ours = intent.action == Intent.ACTION_VIEW && uri.scheme == "https" &&
            uri.host == "nickbanana.github.io" &&
            uri.path?.removeSuffix("/") in setOf("/trip", "/trip-test")
        return if (ours) intent.dataString else null
    }

    private fun sharedText(intent: Intent): String? =
        if (intent.action == Intent.ACTION_SEND && intent.type == "text/plain") {
            // 有些來源給的是帶樣式的 CharSequence，getStringExtra 會拿到 null
            intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        } else {
            null
        }

    /** 存進「下載」資料夾（MediaStore，不需要儲存權限）；同名時系統會自動改名 */
    private fun saveToDownloads(name: String, bytes: ByteArray, mime: String) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw IOException("需要 Android 10 以上")
        }
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(MediaStore.Downloads.MIME_TYPE, mime)
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("無法建立檔案")
        val out = contentResolver.openOutputStream(uri) ?: throw IOException("無法寫入檔案")
        out.use { it.write(bytes) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "vault_trip/share").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeSharedText" -> {
                        result.success(pendingShare)
                        pendingShare = null
                    }
                    "takeLink" -> {
                        result.success(pendingLink)
                        pendingLink = null
                    }
                    "saveToDownloads" -> {
                        val name = call.argument<String>("name")
                        val bytes = call.argument<ByteArray>("bytes")
                        val mime = call.argument<String>("mimeType") ?: "text/markdown"
                        if (name == null || bytes == null) {
                            result.error("args", "缺少檔名或內容", null)
                        } else {
                            executor.execute {
                                try {
                                    saveToDownloads(name, bytes, mime)
                                    mainHandler.post { result.success(null) }
                                } catch (e: Exception) {
                                    mainHandler.post { result.error("io", e.message ?: e.toString(), null) }
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "pickDirectory") {
                    pickDirectory(result)
                    return@setMethodCallHandler
                }
                executor.execute {
                    try {
                        val value = handle(call)
                        mainHandler.post { result.success(value) }
                    } catch (e: SafError) {
                        mainHandler.post { result.error(e.code, e.message, null) }
                    } catch (e: FileNotFoundException) {
                        mainHandler.post { result.error("notFound", e.message, null) }
                    } catch (e: SecurityException) {
                        mainHandler.post { result.error("permission", e.message, null) }
                    } catch (e: Exception) {
                        mainHandler.post { result.error("io", e.toString(), null) }
                    }
                }
            }
    }

    // ---- 選資料夾 ----

    private fun pickDirectory(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "已經有選擇資料夾的視窗開著", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION,
            )
        }
        startActivityForResult(intent, pickRequestCode)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != pickRequestCode) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            // 持久化授權，App 重啟後仍可存取
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
            )
            result.success(uri.toString())
        } catch (e: Exception) {
            result.error("permission", e.toString(), null)
        }
    }

    // ---- 其他呼叫 ----

    private fun handle(call: MethodCall): Any? {
        val tree = Uri.parse(call.argument<String>("tree") ?: throw SafError("io", "缺少 tree"))
        return when (call.method) {
            "hasAccess" -> hasAccess(tree)
            "release" -> {
                try {
                    contentResolver.releasePersistableUriPermission(
                        tree,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION or
                            Intent.FLAG_GRANT_WRITE_URI_PERMISSION,
                    )
                } catch (_: Exception) {
                    // 本來就沒有授權就算了
                }
                null
            }
            "list" -> list(tree, path(call))
            "listFilesRecursive" -> listFilesRecursive(tree, path(call), call.argument<Boolean>("includeHidden") ?: true)
            "stat" -> stat(tree, path(call))
            "read" -> read(tree, path(call))
            "write" -> write(tree, path(call), call.argument<ByteArray>("bytes")!!, call.argument<Boolean>("createOnly") ?: false)
            else -> throw SafError("io", "不支援的方法：${call.method}")
        }
    }

    private fun path(call: MethodCall) = call.argument<String>("path") ?: ""

    private fun segments(path: String) = if (path.isEmpty()) emptyList() else path.split('/')

    private fun hasAccess(tree: Uri): Boolean {
        val granted = contentResolver.persistedUriPermissions.any {
            it.uri == tree && it.isReadPermission && it.isWritePermission
        }
        if (!granted) return false
        // 授權還在，但資料夾可能已被刪除或移走
        return try {
            statDocument(tree, DocumentsContract.getTreeDocumentId(tree)) != null
        } catch (_: Exception) {
            false
        }
    }

    // ---- SAF 查詢 ----

    private val columns = arrayOf(
        DocumentsContract.Document.COLUMN_DOCUMENT_ID,
        DocumentsContract.Document.COLUMN_DISPLAY_NAME,
        DocumentsContract.Document.COLUMN_MIME_TYPE,
        DocumentsContract.Document.COLUMN_LAST_MODIFIED,
        DocumentsContract.Document.COLUMN_SIZE,
    )

    private fun children(tree: Uri, parentDocId: String): List<Child> {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentDocId)
        val out = ArrayList<Child>()
        contentResolver.query(uri, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) out.add(childFrom(c))
        }
        return out
    }

    private fun childFrom(c: android.database.Cursor) = Child(
        docId = c.getString(0),
        name = c.getString(1) ?: "",
        isDir = c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR,
        modified = if (c.isNull(3)) null else c.getLong(3),
        size = if (c.isNull(4)) null else c.getLong(4),
    )

    private fun statDocument(tree: Uri, docId: String): Child? {
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, docId)
        return contentResolver.query(uri, columns, null, null, null)?.use { c ->
            if (c.moveToFirst()) childFrom(c) else null
        }
    }

    /** 依顯示名稱一路往下找；找不到回傳 null */
    private fun resolve(tree: Uri, path: String): Child? {
        var current = statDocument(tree, DocumentsContract.getTreeDocumentId(tree)) ?: return null
        for (segment in segments(path)) {
            if (!current.isDir) return null
            current = children(tree, current.docId).firstOrNull { it.name == segment } ?: return null
        }
        return current
    }

    private fun join(dir: String, name: String) = if (dir.isEmpty()) name else "$dir/$name"

    private fun list(tree: Uri, path: String): List<Map<String, Any>> {
        val dir = resolve(tree, path)
        if (dir == null || !dir.isDir) return emptyList()
        return children(tree, dir.docId).map {
            mapOf("path" to join(path, it.name), "isDir" to it.isDir)
        }
    }

    private fun listFilesRecursive(tree: Uri, path: String, includeHidden: Boolean): List<Map<String, Any?>> {
        val dir = resolve(tree, path)
        if (dir == null || !dir.isDir) return emptyList()
        val out = ArrayList<Map<String, Any?>>()
        fun walk(dirDocId: String, dirPath: String) {
            for (child in children(tree, dirDocId)) {
                if (!includeHidden && child.name.startsWith(".")) continue
                val childPath = join(dirPath, child.name)
                if (child.isDir) walk(child.docId, childPath)
                else out.add(mapOf("path" to childPath, "isDir" to false, "modified" to child.modified, "size" to child.size))
            }
        }
        walk(dir.docId, path)
        return out
    }

    private fun stat(tree: Uri, path: String): Map<String, Any?>? {
        val doc = resolve(tree, path) ?: return null
        return mapOf("isDir" to doc.isDir, "modified" to doc.modified, "size" to doc.size)
    }

    private fun read(tree: Uri, path: String): ByteArray {
        val doc = resolve(tree, path) ?: throw SafError("notFound", "找不到：$path")
        if (doc.isDir) throw SafError("io", "這是資料夾：$path")
        val uri = DocumentsContract.buildDocumentUriUsingTree(tree, doc.docId)
        return contentResolver.openInputStream(uri)?.use { it.readBytes() }
            ?: throw SafError("io", "無法開啟：$path")
    }

    /**
     * 寫入檔案（缺少的上層資料夾一併建立）。回傳 true 表示有寫入；
     * [createOnly] 為 true 且檔案已存在時什麼都不做、回傳 false。
     *
     * SAF 沒有「原子取代」，已存在的檔案是直接截斷後寫入。
     */
    private fun write(tree: Uri, path: String, bytes: ByteArray, createOnly: Boolean): Boolean {
        val parts = segments(path)
        if (parts.isEmpty()) throw SafError("io", "不能寫入根目錄")
        var parent = statDocument(tree, DocumentsContract.getTreeDocumentId(tree))
            ?: throw SafError("notFound", "資料夾不存在或已失去授權")
        for (dirName in parts.dropLast(1)) {
            val existing = children(tree, parent.docId).firstOrNull { it.name == dirName }
            parent = when {
                existing == null -> {
                    val created = DocumentsContract.createDocument(
                        contentResolver,
                        DocumentsContract.buildDocumentUriUsingTree(tree, parent.docId),
                        DocumentsContract.Document.MIME_TYPE_DIR,
                        dirName,
                    ) ?: throw SafError("io", "無法建立資料夾：$dirName")
                    Child(DocumentsContract.getDocumentId(created), dirName, true, null, null)
                }
                existing.isDir -> existing
                else -> throw SafError("io", "同名的檔案擋住了資料夾：$dirName")
            }
        }
        val fileName = parts.last()
        val existing = children(tree, parent.docId).firstOrNull { it.name == fileName }
        val target: Uri
        if (existing != null) {
            if (existing.isDir) throw SafError("io", "同名的資料夾：$fileName")
            if (createOnly) return false
            target = DocumentsContract.buildDocumentUriUsingTree(tree, existing.docId)
        } else {
            // octet-stream 不會讓提供者自作主張補副檔名
            target = DocumentsContract.createDocument(
                contentResolver,
                DocumentsContract.buildDocumentUriUsingTree(tree, parent.docId),
                "application/octet-stream",
                fileName,
            ) ?: throw SafError("io", "無法建立檔案：$path")
        }
        val stream = contentResolver.openOutputStream(target, "wt")
            ?: throw SafError("io", "無法寫入：$path")
        try {
            stream.use {
                it.write(bytes)
                // 確定寫進儲存空間才算存好：Dart 端接著會刪掉存檔副本，這時沒電就救不回來
                try {
                    (it as? FileOutputStream)?.fd?.sync()
                } catch (_: IOException) {
                    // 有些檔案提供者不支援，內容仍已寫出
                }
            }
        } catch (e: Exception) {
            if (existing == null) {
                // 新建的檔案寫失敗：不要留下空檔案，免得之後被當成「已存在」
                try {
                    DocumentsContract.deleteDocument(contentResolver, target)
                } catch (_: Exception) {
                }
            }
            throw e
        }
        return true
    }
}
