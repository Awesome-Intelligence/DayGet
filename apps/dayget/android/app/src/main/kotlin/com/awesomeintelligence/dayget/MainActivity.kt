package com.awesomeintelligence.dayget

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    // 系统朗读（底座 kit/tts 通道）：整答朗读（speak/stop）+ 播客级逐句队列
    // （engine.*），由合入的 TtsEngineAdapter 承载（音频焦点 / MediaSession /
    // 前台服务 / 打断恢复）。
    private var ttsAdapter: TtsEngineAdapter? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ttsAdapter = TtsEngineAdapter(applicationContext, messenger)
        // 播客播放通知权限（Android 13+ POST_NOTIFICATIONS）：
        // 首次开播时由 Dart 侧调用；未授权且此前没问过才弹系统授权框。
        MethodChannel(messenger, "dayget/notifications")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "ensureNotificationPermission" -> ensureNotificationPermission(result)
                    else -> result.notImplemented()
                }
            }
        // 文件导入：SAF 选文档读出文件名与原始字节，格式/解析判断留给 Dart 层。
        MethodChannel(messenger, "dayget/document")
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
        MethodChannel(messenger, "dayget/secure_store")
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
    }

    /// Android 13+（API 33）POST_NOTIFICATIONS 运行时请求：
    /// - API < 33 或已授权 → `granted`；
    /// - 此前问过且被拒 → `denied`（不再反复弹；用户可去系统设置里开，届时
    ///   本方法直接返回 `granted`）；
    /// - 首次且未授权 → 弹一次系统授权框，结果经 onRequestPermissionsResult 返回；
    ///   授权成功时若队列正在播/暂停，立刻补发一次前台通知（授权前已入队的通知
    ///   被系统拦截，不补发要等下一次队列开始才出现）。
    private fun ensureNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success("granted")
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success("granted")
            return
        }
        val prefs = getSharedPreferences(PREFS_NOTIFICATIONS, Context.MODE_PRIVATE)
        if (prefs.getBoolean(KEY_NOTIFICATION_ASKED, false)) {
            result.success("denied")
            return
        }
        if (pendingNotificationPermissionResult != null) {
            result.success("pending")
            return
        }
        pendingNotificationPermissionResult = result
        prefs.edit().putBoolean(KEY_NOTIFICATION_ASKED, true).apply()
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATION_PERMISSION,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_NOTIFICATION_PERMISSION) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val pending = pendingNotificationPermissionResult
        pendingNotificationPermissionResult = null
        if (granted) {
            ttsAdapter?.refreshPlaybackNotification()
        }
        pending?.success(if (granted) "granted" else "denied")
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

    override fun onDestroy() {
        ttsAdapter?.shutdown()
        ttsAdapter = null
        super.onDestroy()
    }

    companion object {
        private const val REQUEST_PICK_DOCUMENT = 2001
        private const val REQUEST_NOTIFICATION_PERMISSION = 2002
        private const val PREFS_NOTIFICATIONS = "dayget_notifications"
        private const val KEY_NOTIFICATION_ASKED = "post_notifications_asked"
        private const val SECURE_PREFS = "dayget_secure_store"
        private const val KEYSTORE_ALIAS = "dayget_ai_key_wrap"
        private const val KEY_ALIAS = "ai_api_key"
        private const val GCM_IV_BYTES = 12
    }
}
