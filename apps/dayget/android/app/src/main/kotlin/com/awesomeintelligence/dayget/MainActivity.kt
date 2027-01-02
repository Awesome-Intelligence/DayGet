package com.awesomeintelligence.dayget

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.provider.OpenableColumns
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import java.util.Locale
import java.util.concurrent.atomic.AtomicInteger
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private var pendingPickResult: MethodChannel.Result? = null

    // 系统朗读（底座 kit/tts 通道）：TextToSpeech 播完 / 被打断后完成挂起的 Result。
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var ttsInitFailed = false
    private val ttsQueue = ArrayList<Pair<Map<String, Any?>, MethodChannel.Result>>()
    private var pendingSpeech: MethodChannel.Result? = null
    private var activeUtteranceId: String? = null
    private val utteranceCounter = AtomicInteger(0)
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 文件导入：SAF 选文档读出文件名与原始字节，格式/解析判断留给 Dart 层。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dayget/document")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickDocument" -> {
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }
                        startActivityForResult(intent, REQUEST_PICK_DOCUMENT)
                    }
                    else -> result.notImplemented()
                }
            }
        // AI API Key 安全存储：AndroidKeyStore 不可导出 AES 密钥 + AES/GCM 加密，
        // 密文 + IV 存 app 私有 SharedPreferences（不落明文）。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "dayget/secure_store")
            .setMethodCallHandler { call, result ->
                try {
                    // 按服务商分槽：slot 为空是旧版单槽（迁移用）。
                    val args = call.arguments as? Map<*, *>
                    val slot = (args?.get("slot") as? String) ?: ""
                    val alias = if (slot.isEmpty()) KEY_ALIAS else "$KEY_ALIAS.$slot"
                    when (call.method) {
                        "readKey" -> result.success(readSecure(alias))
                        "writeKey" -> {
                            val raw = args?.get("value")
                            val value: String = if (raw is String) raw else ""
                            if (value.isEmpty()) {
                                result.error("empty_key", null, null)
                            } else {
                                writeSecure(alias, value)
                                result.success(null)
                            }
                        }
                        "clearKey" -> {
                            clearSecure(alias)
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("secure_store_failed", e.message, null)
                }
            }
        // 系统朗读（底座 kit/tts 通道）。
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kit/tts")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "speak" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                        val payload = mapOf<String, Any?>(
                            "text" to ((args["text"] as? String) ?: ""),
                            "language" to (args["language"] as? String),
                        )
                        speakTts(payload, result)
                    }
                    "stop" -> {
                        stopTts()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        initTts()
    }

    private fun initTts() {
        tts = TextToSpeech(applicationContext) { status ->
            mainHandler.post {
                if (status == TextToSpeech.SUCCESS) {
                    ttsReady = true
                    tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                        override fun onStart(utteranceId: String?) {}
                        override fun onDone(utteranceId: String?) {
                            mainHandler.post { finishSpeech(utteranceId) }
                        }
                        @Deprecated("Deprecated in Java")
                        override fun onError(utteranceId: String?) {
                            mainHandler.post { finishSpeech(utteranceId) }
                        }
                        override fun onError(utteranceId: String?, errorCode: Int) {
                            mainHandler.post { finishSpeech(utteranceId) }
                        }
                        override fun onStop(utteranceId: String?, interrupted: Boolean) {
                            mainHandler.post { finishSpeech(utteranceId) }
                        }
                    })
                    val queued = ArrayList(ttsQueue)
                    ttsQueue.clear()
                    queued.forEach { (payload, result) -> speakTtsReady(payload, result) }
                } else {
                    ttsInitFailed = true
                    val queued = ArrayList(ttsQueue)
                    ttsQueue.clear()
                    queued.forEach { (_, result) ->
                        result.error("tts_init_failed", "TextToSpeech init failed", null)
                    }
                    pendingSpeech?.error("tts_init_failed", "TextToSpeech init failed", null)
                    pendingSpeech = null
                }
            }
        }
    }

    private fun speakTts(payload: Map<String, Any?>, result: MethodChannel.Result) {
        val text = (payload["text"] as? String) ?: ""
        if (text.isEmpty()) {
            result.success(null)
            return
        }
        if (ttsInitFailed) {
            result.error("tts_init_failed", "TextToSpeech init failed", null)
            return
        }
        if (!ttsReady) {
            ttsQueue.add(payload to result)
            return
        }
        speakTtsReady(payload, result)
    }

    private fun speakTtsReady(payload: Map<String, Any?>, result: MethodChannel.Result) {
        val engine = tts
        if (engine == null) {
            result.error("tts_init_failed", "TextToSpeech unavailable", null)
            return
        }
        // 同一时刻只播一条：先完成旧请求并停掉旧句。
        activeUtteranceId = null
        completePendingSpeech()
        engine.stop()
        val text = (payload["text"] as? String) ?: ""
        val language = payload["language"] as? String
        if (!language.isNullOrEmpty()) {
            try {
                engine.language = Locale.forLanguageTag(language)
            } catch (_: Exception) {
                // 语言标签不支持时用引擎默认语言。
            }
        }
        val utteranceId = "kit-tts-${utteranceCounter.incrementAndGet()}"
        activeUtteranceId = utteranceId
        pendingSpeech = result
        val status = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, utteranceId)
        if (status != TextToSpeech.SUCCESS) {
            activeUtteranceId = null
            completePendingSpeech()
            result.error("tts_speak_failed", "TextToSpeech.speak failed ($status)", null)
        }
    }

    private fun stopTts() {
        activeUtteranceId = null
        tts?.stop()
        completePendingSpeech()
    }

    private fun finishSpeech(utteranceId: String?) {
        if (utteranceId != null && utteranceId != activeUtteranceId) return
        activeUtteranceId = null
        completePendingSpeech()
    }

    private fun completePendingSpeech() {
        val pending = pendingSpeech ?: return
        pendingSpeech = null
        pending.success(null)
    }

    override fun onDestroy() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        completePendingSpeech()
        super.onDestroy()
    }

    private fun secureKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = keyStore.getEntry(KEYSTORE_ALIAS, null) as? KeyStore.SecretKeyEntry
        if (existing != null) return existing.secretKey
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore",
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEYSTORE_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .build(),
        )
        return generator.generateKey()
    }

    private fun writeSecure(name: String, value: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secureKey())
        val iv = cipher.iv
        val ciphertext = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val payload = Base64.encodeToString(iv + ciphertext, Base64.NO_WRAP)
        getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(name, payload)
            .apply()
    }

    private fun readSecure(name: String): String? {
        val payload = getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE)
            .getString(name, null) ?: return null
        val raw = Base64.decode(payload, Base64.NO_WRAP)
        if (raw.size <= GCM_IV_BYTES) return null
        val iv = raw.copyOfRange(0, GCM_IV_BYTES)
        val ciphertext = raw.copyOfRange(GCM_IV_BYTES, raw.size)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, secureKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(ciphertext), Charsets.UTF_8)
    }

    private fun clearSecure(name: String) {
        getSharedPreferences(SECURE_PREFS, Context.MODE_PRIVATE)
            .edit()
            .remove(name)
            .apply()
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_PICK_DOCUMENT) return
        val result = pendingPickResult
        pendingPickResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result?.success(null)
            return
        }
        try {
            val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
            if (bytes == null) {
                result?.error("read_failed", "无法读取文件", null)
                return
            }
            var name = uri.lastPathSegment ?: "document"
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null,
            )?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (index >= 0) {
                        val value = cursor.getString(index)
                        if (!value.isNullOrEmpty()) name = value
                    }
                }
            }
            result?.success(mapOf("name" to name, "bytes" to bytes))
        } catch (e: Exception) {
            result?.error("read_failed", e.message, null)
        }
    }

    companion object {
        private const val REQUEST_PICK_DOCUMENT = 2001
        private const val SECURE_PREFS = "dayget_secure_store"
        private const val KEYSTORE_ALIAS = "dayget_ai_key_wrap"
        private const val KEY_ALIAS = "ai_api_key"
        private const val GCM_IV_BYTES = 12
    }
}
