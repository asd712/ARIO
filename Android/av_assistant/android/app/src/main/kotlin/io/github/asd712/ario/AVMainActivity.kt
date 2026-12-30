package io.github.asd712.ario

import android.Manifest
import android.content.pm.PackageManager
import android.os.Bundle
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.provider.MediaStore
import android.content.ContentUris
import androidx.documentfile.provider.DocumentFile
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import org.vosk.Model
import org.vosk.Recognizer
import org.vosk.android.RecognitionListener
import org.vosk.android.SpeechService
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest
import java.util.Locale
import java.util.UUID
import java.util.concurrent.Executors
import java.util.zip.ZipInputStream

class AVMainActivity : FlutterActivity(), RecognitionListener {
    private val permissionRequest = 7204
    private val modelAsset = "vosk-model-small-fa-0.42.zip"
    private val modelExecutor = Executors.newSingleThreadExecutor()
    private var model: Model? = null
    private var speechService: SpeechService? = null
    private var eventSink: EventChannel.EventSink? = null
    private var pendingStart = false
    private var loadingModel = false
    private var folderPickerResult: MethodChannel.Result? = null
    private var selectedTreeUri: Uri? = null
    private var pendingDeleteResult: MethodChannel.Result? = null
    private var pendingDeleteCount = 0
    private var pendingScanResult: MethodChannel.Result? = null
    private var textToSpeech: TextToSpeech? = null
    private var ttsInitializationPending = false
    private var ttsReady = false
    private var ttsPersianAvailable = false
    private var pendingSpeech: String? = null
    @Volatile private var activeUtteranceId: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        selectedTreeUri = contentResolver.persistedUriPermissions
            .lastOrNull { it.isReadPermission && it.isWritePermission }?.uri
        initializeTextToSpeech()
    }

    override fun onResume() {
        super.onResume()
        if (!ttsInitializationPending && !ttsPersianAvailable) {
            textToSpeech?.shutdown()
            textToSpeech = null
            initializeTextToSpeech()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "av/voice_events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }
                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "av/voice")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "initialize" -> {
                        loadOfflineModel()
                        result.success(null)
                    }
                    "canListenOffline" -> result.success(model != null)
                    "startListening" -> {
                        if (model == null) {
                            eventSink?.success(mapOf("type" to "error", "message" to "Ù…Ø¯Ù„ ÙØ§Ø±Ø³ÛŒ Ù‡Ù†ÙˆØ² Ø¢Ù…Ø§Ø¯Ù‡ Ù†Ø´Ø¯Ù‡ Ø§Ø³Øª."))
                            result.success(null)
                        } else if (ActivityCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                            pendingStart = true
                            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), permissionRequest)
                            result.success(null)
                        } else {
                            beginListening()
                            result.success(null)
                        }
                    }
                    "stopListening" -> {
                        stopListening()
                        result.success(null)
                    }
                    "speak" -> {
                        val text = call.argument<String>("text")?.trim().orEmpty()
                        if (text.isEmpty() || !ttsPersianAvailable) {
                            result.success(false)
                        } else {
                            pendingSpeech = text
                            result.success(if (ttsReady) speakPendingText() else true)
                        }
                    }
                    "openTtsSettings" -> {
                        try {
                            startActivity(Intent("com.android.settings.TTS_SETTINGS"))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "getTtsStatus" -> result.success(mapOf(
                        "ready" to ttsReady,
                        "persianAvailable" to ttsPersianAvailable,
                        "engine" to (textToSpeech?.defaultEngine ?: "" )
                    ))
                    "stopSpeaking" -> {
                        pendingSpeech = null
                        activeUtteranceId = null
                        textToSpeech?.stop()
                        result.success(null)
                    }
                    "launchApp" -> {
                        val appKey = call.argument<String>("appKey") ?: ""
                        result.success(launchAllowedApp(appKey))
                    }
                    "pickDownloadsFolder" -> {
                        if (folderPickerResult != null) {
                            result.error("PICKER_BUSY", "Folder selection is already active", null)
                        } else {
                            folderPickerResult = result
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                            intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                            startActivityForResult(intent, 7205)
                        }
                    }
                    "getStorageStats" -> result.success(getStorageStats())
                    "scanStorage" -> requestStorageScan(result)
                    "openMediaFile" -> result.success(openMediaFile(call.argument<String>("uri") ?: ""))
                    "findDuplicateMedia" -> findDuplicateMedia(call.argument<List<Map<String, Any>>>("files") ?: emptyList(), result)
                    "deleteMediaFiles" -> {
                        val rawUris = call.argument<List<String>>("uris") ?: emptyList()
                        requestMediaDeletion(rawUris, result)
                    }
                    "listPickedFiles" -> result.success(listPickedFiles())
                    "deletePickedFiles" -> {
                        val uris = call.argument<List<String>>("uris") ?: emptyList()
                        result.success(deletePickedFiles(uris))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7206) {
            val pending = pendingDeleteResult
            pendingDeleteResult = null
            pending?.success(if (resultCode == RESULT_OK) pendingDeleteCount else 0)
            pendingDeleteCount = 0
        }
        if (requestCode == 7205) {
            val pending = folderPickerResult
            folderPickerResult = null
            if (resultCode == RESULT_OK && data?.data != null) {
                val uri = data.data!!
                val flags = data.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                try { contentResolver.takePersistableUriPermission(uri, flags) } catch (_: Exception) {}
                selectedTreeUri = uri
                pending?.success(listPickedFiles())
            } else pending?.success(null)
        }
    }

    private fun initializeTextToSpeech() {
        ttsInitializationPending = true
        textToSpeech = TextToSpeech(this) { status ->
            ttsInitializationPending = false
            if (status != TextToSpeech.SUCCESS) {
                ttsReady = false
                ttsPersianAvailable = false
                eventSink?.success(mapOf("type" to "tts_error", "message" to "Speech engine error. Check that Persian voice data is installed and the selected TTS engine supports it."))
                return@TextToSpeech
            }
            val engine = textToSpeech ?: return@TextToSpeech
            val iranianPersian = Locale("fa", "IR")
            val languageOnlyPersian = Locale("fa")
            val locale = when {
                engine.isLanguageAvailable(iranianPersian) >= TextToSpeech.LANG_AVAILABLE -> iranianPersian
                engine.isLanguageAvailable(languageOnlyPersian) >= TextToSpeech.LANG_AVAILABLE -> languageOnlyPersian
                else -> null
            }
            val languageResult = locale?.let { engine.setLanguage(it) } ?: TextToSpeech.LANG_NOT_SUPPORTED
            ttsPersianAvailable = languageResult >= TextToSpeech.LANG_AVAILABLE
            if (ttsPersianAvailable) {
                engine.setSpeechRate(0.94f)
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) { }
                    override fun onDone(utteranceId: String?) {
                        runOnUiThread {
                            if (utteranceId != activeUtteranceId) return@runOnUiThread
                            activeUtteranceId = null
                            eventSink?.success(mapOf("type" to "tts_done"))
                        }
                    }
                    override fun onStop(utteranceId: String?, interrupted: Boolean) {
                        if (!interrupted) return
                        runOnUiThread {
                            if (utteranceId != activeUtteranceId) return@runOnUiThread
                            activeUtteranceId = null
                            eventSink?.success(mapOf("type" to "tts_stopped"))
                        }
                    }
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        runOnUiThread {
                            if (utteranceId != activeUtteranceId) return@runOnUiThread
                            activeUtteranceId = null
                            eventSink?.success(mapOf("type" to "tts_error", "message" to "Speech engine error. Check that Persian voice data is installed and the selected TTS engine supports it."))
                        }
                    }
                })
                ttsReady = true
                speakPendingText()
            } else {
                ttsReady = true
                eventSink?.success(mapOf("type" to "tts_error", "message" to "Speech engine error. Check that Persian voice data is installed and the selected TTS engine supports it."))
            }
        }
    }

    private fun speakPendingText(): Boolean {
        val text = pendingSpeech ?: return false
        val engine = textToSpeech ?: return false
        if (!ttsReady || !ttsPersianAvailable) return false
        val utteranceId = "av-${UUID.randomUUID()}"
        activeUtteranceId = utteranceId
        val result = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, utteranceId)
        if (result == TextToSpeech.SUCCESS) {
            pendingSpeech = null
            return true
        }
        if (activeUtteranceId == utteranceId) activeUtteranceId = null
        eventSink?.success(mapOf("type" to "tts_error", "message" to "Speech engine error. Check that Persian voice data is installed and the selected TTS engine supports it."))
        return false
    }

    private fun getStorageStats(): Map<String, Long> {
        val stats = StatFs(Environment.getExternalStorageDirectory().absolutePath)
        val total = stats.totalBytes
        val available = stats.availableBytes
        return mapOf("totalBytes" to total, "availableBytes" to available, "usedBytes" to (total - available).coerceAtLeast(0L))
    }

    private fun requestStorageScan(result: MethodChannel.Result) {
        if (pendingScanResult != null) {
            result.error("SCAN_BUSY", "Storage scan is already active", null)
            return
        }
        val required = when {
            Build.VERSION.SDK_INT >= 34 -> arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_AUDIO,
                Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED
            )
            Build.VERSION.SDK_INT >= 33 -> arrayOf(
                Manifest.permission.READ_MEDIA_IMAGES,
                Manifest.permission.READ_MEDIA_VIDEO,
                Manifest.permission.READ_MEDIA_AUDIO
            )
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }
        val missing = required.filter {
            ActivityCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isEmpty()) {
            result.success(scanStorage())
        } else {
            pendingScanResult = result
            ActivityCompat.requestPermissions(this, missing.toTypedArray(), 7207)
        }
    }

    private fun scanStorage(): List<Map<String, Any?>> {
        val output = mutableListOf<Map<String, Any?>>()
        val collection = MediaStore.Files.getContentUri("external")
        val projection = mutableListOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.DATE_MODIFIED
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.MediaColumns.RELATIVE_PATH)
        }
        val selection = "${MediaStore.MediaColumns.SIZE} > 0"
        contentResolver.query(collection, projection.toTypedArray(), selection, null, "${MediaStore.MediaColumns.SIZE} DESC")?.use { cursor ->
            val idIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
            val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
            val sizeIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
            val mimeIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.MIME_TYPE)
            val modifiedIndex = cursor.getColumnIndex(MediaStore.MediaColumns.DATE_MODIFIED)
            val pathIndex = cursor.getColumnIndex(MediaStore.MediaColumns.RELATIVE_PATH)
            while (cursor.moveToNext() && output.size < 2000) {
                val name = cursor.getString(nameIndex) ?: continue
                val mime = cursor.getString(mimeIndex) ?: ""
                val relativePath = if (pathIndex >= 0) cursor.getString(pathIndex) ?: "" else ""
                val category = when {
                    relativePath.contains("download", true) -> "downloads"
                    mime.startsWith("video/") -> "videos"
                    mime.startsWith("image/") -> "photos"
                    mime.startsWith("audio/") -> "audio"
                    else -> "other"
                }
                val itemUri = ContentUris.withAppendedId(collection, cursor.getLong(idIndex))
                output.add(mapOf(
                    "name" to name,
                    "uri" to itemUri.toString(),
                    "size" to cursor.getLong(sizeIndex),
                    "modifiedAtMillis" to if (modifiedIndex >= 0 && !cursor.isNull(modifiedIndex)) cursor.getLong(modifiedIndex) * 1000L else 0L,
                    "mime" to mime,
                    "path" to relativePath,
                    "category" to category
                ))
            }
        }
        return output
    }

    private fun findDuplicateMedia(files: List<Map<String, Any>>, result: MethodChannel.Result) {
        Thread {
            val candidates = files.mapNotNull { item ->
                val uri = item["uri"]?.toString() ?: return@mapNotNull null
                val size = (item["size"] as? Number)?.toLong() ?: return@mapNotNull null
                if (size <= 0L) null else Triple(uri, size, item)
            }.groupBy { it.second }.values.filter { it.size > 1 }
            val groups = mutableListOf<Map<String, Any>>()
            var hashedBytes = 0L
            var skipped = 0
            val budget = 1024L * 1024L * 1024L
            val maxFile = 250L * 1024L * 1024L
            for (sameSize in candidates) {
                val size = sameSize.first().second
                if (size > maxFile || hashedBytes + size * sameSize.size > budget) {
                    skipped += sameSize.size
                    continue
                }
                val byHash = mutableMapOf<String, MutableList<Map<String, Any>>>()
                for ((uriText, fileSize, item) in sameSize) {
                    try {
                        val digest = MessageDigest.getInstance("SHA-256")
                        contentResolver.openInputStream(Uri.parse(uriText))?.use { input ->
                            val buffer = ByteArray(64 * 1024)
                            while (true) {
                                val count = input.read(buffer)
                                if (count < 0) break
                                digest.update(buffer, 0, count)
                            }
                        } ?: throw IllegalStateException("Cannot read media")
                        hashedBytes += fileSize
                        val hash = digest.digest().joinToString("") { "%02x".format(it) }
                        byHash.getOrPut(hash) { mutableListOf() }.add(item)
                    } catch (_: Exception) {
                        skipped++
                    }
                }
                byHash.values.filter { it.size > 1 }.forEach { duplicates ->
                    groups.add(mapOf("size" to size, "files" to duplicates))
                }
            }
            runOnUiThread {
                result.success(mapOf("groups" to groups, "skipped" to skipped, "hashedBytes" to hashedBytes))
            }
        }.start()
    }

    private fun requestMediaDeletion(rawUris: List<String>, result: MethodChannel.Result) {
        if (pendingDeleteResult != null) {
            result.error("DELETE_BUSY", "A deletion request is already active", null)
            return
        }
        val uris = rawUris.distinct().mapNotNull {
            try { Uri.parse(it) } catch (_: Exception) { null }
        }
        if (uris.isEmpty()) {
            result.success(0)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            try {
                val request = MediaStore.createDeleteRequest(contentResolver, uris)
                pendingDeleteCount = uris.size
                pendingDeleteResult = result
                startIntentSenderForResult(request.intentSender, 7206, null, 0, 0, 0)
            } catch (error: Exception) {
                pendingDeleteResult = null
                result.error("DELETE_FAILED", error.message, null)
            }
        } else {
            result.error("DELETE_UNSUPPORTED", "Safe bulk deletion requires Android 11 or newer", null)
        }
    }

    private fun listPickedFiles(): List<Map<String, Any?>> {
        val tree = selectedTreeUri ?: return emptyList()
        val root = DocumentFile.fromTreeUri(this, tree) ?: return emptyList()
        val output = mutableListOf<Map<String, Any?>>()
        val queue = ArrayDeque<Triple<DocumentFile, String, Int>>()
        queue.add(Triple(root, root.name ?: "", 0))
        var visitedFolders = 0
        while (queue.isNotEmpty() && output.size < 500 && visitedFolders < 200) {
            val (folder, relativePath, depth) = queue.removeFirst()
            visitedFolders++
            val children = try { folder.listFiles() } catch (_: SecurityException) { emptyArray() } catch (_: Exception) { emptyArray() }
            for (file in children) {
                if (output.size >= 500) break
                val name = file.name ?: "Unnamed"
                val childPath = if (relativePath.isBlank()) name else "$relativePath/$name"
                if (file.isDirectory && depth < 5) {
                    if (queue.size + visitedFolders < 200) queue.add(Triple(file, childPath, depth + 1))
                } else if (file.isFile) {
                    output.add(mapOf(
                        "name" to name,
                        "uri" to file.uri.toString(),
                        "size" to file.length().coerceAtLeast(0L),
                        "modifiedAtMillis" to file.lastModified().coerceAtLeast(0L),
                        "mime" to (file.type ?: "application/octet-stream"),
                        "path" to childPath
                    ))
                }
            }
        }
        return output
    }

    private fun deletePickedFiles(uriStrings: List<String>): Int {
        if (uriStrings.isEmpty()) return 0
        val tree = selectedTreeUri ?: return 0
        val root = DocumentFile.fromTreeUri(this, tree) ?: return 0
        val allowed = mutableSetOf<String>()
        val queue = ArrayDeque<Pair<DocumentFile, Int>>()
        queue.add(root to 0)
        var visitedFolders = 0
        while (queue.isNotEmpty() && allowed.size < 500 && visitedFolders < 200) {
            val (folder, depth) = queue.removeFirst()
            if (depth > 5) continue
            visitedFolders++
            val children = try { folder.listFiles() } catch (_: Exception) { emptyArray() }
            for (file in children) {
                if (file.isDirectory && depth < 5) queue.add(file to depth + 1)
                else if (file.isFile && allowed.size < 500) allowed.add(file.uri.toString())
            }
        }
        var deleted = 0
        uriStrings.distinct().filter { it in allowed }.take(500).forEach { raw ->
            try {
                if (DocumentFile.fromSingleUri(this, Uri.parse(raw))?.delete() == true) deleted++
            } catch (_: Exception) { }
        }
        return deleted
    }

    private fun openMediaFile(rawUri: String): Boolean {
        if (rawUri.isBlank()) return false
        return try {
            val uri = Uri.parse(rawUri)
            if (uri.scheme != "content") return false
            val mime = contentResolver.getType(uri)?.lowercase() ?: return false
            val allowed = mime.startsWith("image/") || mime.startsWith("video/") ||
                mime.startsWith("audio/") || mime == "text/plain" || mime == "text/csv" ||
                mime == "application/pdf" || mime == "application/rtf" ||
                mime == "application/msword" ||
                mime == "application/vnd.openxmlformats-officedocument.wordprocessingml.document" ||
                mime == "application/vnd.ms-excel" ||
                mime == "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" ||
                mime == "application/vnd.ms-powerpoint" ||
                mime == "application/vnd.openxmlformats-officedocument.presentationml.presentation"
            if (!allowed) return false
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, "Open file"))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun launchAllowedApp(appKey: String): Boolean {
        return try {
            val intent = when (appKey) {
                "settings" -> android.content.Intent(android.provider.Settings.ACTION_SETTINGS)
                "tts_settings" -> Intent("com.android.settings.TTS_SETTINGS")
                "camera" -> android.content.Intent(android.provider.MediaStore.ACTION_IMAGE_CAPTURE)
                "phone" -> android.content.Intent(android.content.Intent.ACTION_DIAL)
                "messages" -> packageManager.getLaunchIntentForPackage("com.google.android.apps.messaging")
                    ?: packageManager.getLaunchIntentForPackage("com.samsung.android.messaging")
                "chrome" -> packageManager.getLaunchIntentForPackage("com.android.chrome")
                "maps" -> packageManager.getLaunchIntentForPackage("com.google.android.apps.maps")
                "youtube" -> packageManager.getLaunchIntentForPackage("com.google.android.youtube")
                "whatsapp" -> packageManager.getLaunchIntentForPackage("com.whatsapp")
                "instagram" -> packageManager.getLaunchIntentForPackage("com.instagram.android")
                "calculator" -> packageManager.getLaunchIntentForPackage("com.google.android.calculator")
                    ?: packageManager.getLaunchIntentForPackage("com.sec.android.app.popupcalculator")
                    ?: packageManager.getLaunchIntentForPackage("com.android.calculator2")
                "calendar" -> packageManager.getLaunchIntentForPackage("com.google.android.calendar")
                    ?: packageManager.getLaunchIntentForPackage("com.samsung.android.calendar")
                "clock" -> packageManager.getLaunchIntentForPackage("com.google.android.deskclock")
                    ?: packageManager.getLaunchIntentForPackage("com.sec.android.app.clockpackage")
                "files" -> packageManager.getLaunchIntentForPackage("com.google.android.documentsui")
                    ?: packageManager.getLaunchIntentForPackage("com.sec.android.app.myfiles")
                    ?: packageManager.getLaunchIntentForPackage("com.android.documentsui")
                else -> null
            } ?: return false
            intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun loadOfflineModel() {
        if (model != null) {
            eventSink?.success(mapOf("type" to "model_ready"))
            return
        }
        if (loadingModel) return
        loadingModel = true
        eventSink?.success(mapOf("type" to "model_loading"))
        modelExecutor.execute {
            try {
                val modelDirectory = File(filesDir, "vosk-model-fa-0.42")
                val requiredFile = File(modelDirectory, "am/final.mdl")
                if (!requiredFile.isFile) {
                    val staging = File(filesDir, "vosk-model-fa-0.42-staging")
                    staging.deleteRecursively()
                    staging.mkdirs()
                    unzipModelAsset(staging)
                    val extractedRoot = staging.listFiles()?.firstOrNull { it.isDirectory } ?: staging
                    if (!File(extractedRoot, "am/final.mdl").isFile) {
                        throw IllegalStateException("ÙØ§ÛŒÙ„â€ŒÙ‡Ø§ÛŒ Ù…Ø¯Ù„ ÙØ§Ø±Ø³ÛŒ Ú©Ø§Ù…Ù„ Ù†ÛŒØ³ØªÙ†Ø¯.")
                    }
                    if (modelDirectory.exists()) modelDirectory.deleteRecursively()
                    if (!extractedRoot.renameTo(modelDirectory)) {
                        copyDirectory(extractedRoot, modelDirectory)
                    }
                    staging.deleteRecursively()
                }
                val loaded = Model(modelDirectory.absolutePath)
                runOnUiThread {
                    model = loaded
                    loadingModel = false
                    eventSink?.success(mapOf("type" to "model_ready"))
                    if (pendingStart) {
                        pendingStart = false
                        beginListening()
                    }
                }
            } catch (error: Exception) {
                runOnUiThread {
                    loadingModel = false
                    eventSink?.success(mapOf("type" to "error", "message" to "Ø¨Ø§Ø±Ú¯Ø°Ø§Ø±ÛŒ Ù…Ø¯Ù„ ÙØ§Ø±Ø³ÛŒ Ù†Ø§Ù…ÙˆÙÙ‚ Ø¨ÙˆØ¯: ${error.message ?: "Ø®Ø·Ø§ÛŒ Ù†Ø§Ø´Ù†Ø§Ø®ØªÙ‡"}"))
                }
            }
        }
    }

    private fun unzipModelAsset(destination: File) {
        ZipInputStream(assets.open(modelAsset)).use { zip ->
            var entry = zip.nextEntry
            while (entry != null) {
                val output = File(destination, entry.name)
                val base = destination.canonicalPath + File.separator
                if (!output.canonicalPath.startsWith(base)) {
                    throw SecurityException("Ù…Ø³ÛŒØ± Ù†Ø§Ù…Ø¹ØªØ¨Ø± Ø¯Ø± Ø¢Ø±Ø´ÛŒÙˆ Ù…Ø¯Ù„")
                }
                if (entry.isDirectory) {
                    output.mkdirs()
                } else {
                    output.parentFile?.mkdirs()
                    FileOutputStream(output).use { stream -> zip.copyTo(stream) }
                }
                zip.closeEntry()
                entry = zip.nextEntry
            }
        }
    }

    private fun copyDirectory(source: File, destination: File) {
        if (source.isDirectory) {
            destination.mkdirs()
            source.listFiles()?.forEach { child -> copyDirectory(child, File(destination, child.name)) }
        } else {
            source.inputStream().use { input ->
                destination.parentFile?.mkdirs()
                destination.outputStream().use { output -> input.copyTo(output) }
            }
        }
    }

    private fun beginListening() {
        val loadedModel = model ?: return
        stopListening()
        try {
            val recognizer = Recognizer(loadedModel, 16000.0f)
            speechService = SpeechService(recognizer, 16000.0f)
            speechService?.startListening(this)
            eventSink?.success(mapOf("type" to "listening"))
        } catch (error: Exception) {
            eventSink?.success(mapOf("type" to "error", "message" to "Ø´Ø±ÙˆØ¹ ØªØ´Ø®ÛŒØµ Ú¯ÙØªØ§Ø± Ù†Ø§Ù…ÙˆÙÙ‚ Ø¨ÙˆØ¯: ${error.message ?: "Ø®Ø·Ø§"}"))
        }
    }

    private fun stopListening() {
        val service = speechService ?: return
        speechService = null
        try {
            service.stop()
            service.shutdown()
        } catch (_: Exception) {
        }
        eventSink?.success(mapOf("type" to "ended"))
    }

    override fun onPartialResult(hypothesis: String?) {
        val text = parseText(hypothesis)
        if (text.isNotBlank()) eventSink?.success(mapOf("type" to "partial", "text" to text))
    }

    override fun onResult(hypothesis: String?) {
        val text = parseText(hypothesis)
        if (text.isNotBlank()) eventSink?.success(mapOf("type" to "partial", "text" to text))
    }

    override fun onFinalResult(hypothesis: String?) {
        val text = parseText(hypothesis)
        eventSink?.success(mapOf("type" to "result", "text" to text))
        stopListening()
    }

    override fun onError(error: Exception?) {
        eventSink?.success(mapOf("type" to "error", "message" to "Ø®Ø·Ø§ÛŒ Ù…ÙˆØªÙˆØ± Ú¯ÙØªØ§Ø±: ${error?.message ?: "Ù†Ø§Ù…Ø´Ø®Øµ"}"))
    }

    override fun onTimeout() {
        eventSink?.success(mapOf("type" to "ended"))
    }

    private fun parseText(json: String?): String {
        if (json.isNullOrBlank()) return ""
        return try { JSONObject(json).optString("text", "") } catch (_: Exception) { "" }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode == 7207) {
            val pending = pendingScanResult
            pendingScanResult = null
            if (grantResults.any { it == PackageManager.PERMISSION_GRANTED }) pending?.success(scanStorage())
            else pending?.error("MEDIA_PERMISSION_DENIED", "Media access was not granted", null)
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == permissionRequest && pendingStart) {
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                if (model != null) {
                    pendingStart = false
                    beginListening()
                }
            } else {
                pendingStart = false
                eventSink?.success(mapOf("type" to "error", "message" to "Ù…Ø¬ÙˆØ² Ù…ÛŒÚ©Ø±ÙˆÙÙ† Ø¯Ø§Ø¯Ù‡ Ù†Ø´Ø¯."))
            }
        }
    }

    override fun onDestroy() {
        stopListening()
        model?.close()
        model = null
        modelExecutor.shutdown()
        textToSpeech?.stop()
        textToSpeech?.shutdown()
        textToSpeech = null
        super.onDestroy()
    }
}
