import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';

const root = new URL('../hybrid-app/android/', import.meta.url);
const packagePath = 'com/water1014/xiaowo';
const javaRoot = new URL(`app/src/main/java/${packagePath}/`, root);
const mainActivity = new URL('MainActivity.kt', javaRoot);
const nativePlugin = new URL('XiaowoNativePlugin.kt', javaRoot);

if (!existsSync(new URL('app/src/main/AndroidManifest.xml', root))) {
  throw new Error('Capacitor Android project was not generated.');
}
await mkdir(javaRoot, { recursive: true });

await writeFile(nativePlugin, `package com.water1014.xiaowo

import android.os.Build
import com.getcapacitor.JSObject
import com.getcapacitor.Plugin
import com.getcapacitor.PluginCall
import com.getcapacitor.PluginMethod
import com.getcapacitor.annotation.CapacitorPlugin

@CapacitorPlugin(name = "XiaowoNative")
class XiaowoNativePlugin : Plugin() {
    @PluginMethod
    fun getRuntimeInfo(call: PluginCall) {
        val result = JSObject()
        result.put("available", true)
        result.put("platform", "android")
        result.put("packageId", context.packageName)
        result.put("appVersion", context.packageManager
            .getPackageInfo(context.packageName, 0).versionName ?: "")
        result.put("sdkInt", Build.VERSION.SDK_INT)
        call.resolve(result)
    }

    private val activeChatRequests = java.util.concurrent.ConcurrentHashMap<String, java.net.HttpURLConnection>()

    @PluginMethod
    fun chatRequest(call: PluginCall) {
        val url = call.getString("url") ?: return call.reject("Missing URL")
        val body = call.getString("body") ?: return call.reject("Missing request body")
        val requestId = call.getString("requestId") ?: java.util.UUID.randomUUID().toString()
        val rawHeaders = call.getObject("headers") ?: JSObject()
        val executor = java.util.concurrent.Executors.newSingleThreadExecutor()
        executor.execute {
            var connection: java.net.HttpURLConnection? = null
            try {
                val conn = java.net.URL(url).openConnection() as java.net.HttpURLConnection
                connection = conn
                activeChatRequests[requestId] = conn
                conn.requestMethod = "POST"
                conn.connectTimeout = 20000
                conn.readTimeout = 180000
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json")
                val iterator = rawHeaders.keys()
                while (iterator.hasNext()) {
                    val key = iterator.next()
                    val value = rawHeaders.optString(key, "")
                    if (value.isNotEmpty()) conn.setRequestProperty(key, value)
                }
                conn.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
                val status = conn.responseCode
                val contentType = conn.contentType ?: ""
                val result = JSObject()
                result.put("status", status)
                result.put("contentType", contentType)
                if (status in 200..299) {
                    val stream = conn.inputStream
                    if (contentType.contains("application/json")) {
                        val responseBody = stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
                        val payload = org.json.JSONObject(responseBody)
                        val message = payload.optJSONArray("choices")?.optJSONObject(0)?.optJSONObject("message")
                        val content = message?.optString("content", "") ?: ""
                        val reasoning = message?.let { it.optString("reasoning_content", it.optString("reasoning", "")) } ?: ""
                        if (content.isNotEmpty() || reasoning.isNotEmpty()) {
                            val event = JSObject()
                            event.put("requestId", requestId)
                            event.put("text", content)
                            event.put("reasoning", reasoning)
                            notifyListeners("chatDelta", event)
                        }
                    } else {
                        stream.bufferedReader(Charsets.UTF_8).use { reader ->
                            while (true) {
                                val line = reader.readLine() ?: break
                                if (!line.startsWith("data:")) continue
                                val data = line.substring(5).trim()
                                if (data.isEmpty() || data == "[DONE]") continue
                                try {
                                    val payload = org.json.JSONObject(data)
                                    val delta = payload.optJSONArray("choices")?.optJSONObject(0)?.optJSONObject("delta")
                                        ?: payload.optJSONArray("choices")?.optJSONObject(0)?.optJSONObject("message")
                                    val rawContent = delta?.opt("content")
                                    val content = if (rawContent is String) rawContent else ""
                                    val reasoning = delta?.let { it.optString("reasoning_content", it.optString("reasoning", "")) } ?: ""
                                    if (content.isNotEmpty() || reasoning.isNotEmpty()) {
                                        val event = JSObject()
                                        event.put("requestId", requestId)
                                        event.put("text", content)
                                        event.put("reasoning", reasoning)
                                        notifyListeners("chatDelta", event)
                                    }
                                } catch (_: Exception) { }
                            }
                        }
                    }
                } else {
                    val stream = conn.errorStream
                    val detail = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
                    result.put("body", detail)
                }
                call.resolve(result)
            } catch (error: Exception) {
                call.reject("Chat request failed: \${error.message}", error)
            } finally {
                activeChatRequests.remove(requestId)
                connection?.disconnect()
                executor.shutdown()
            }
        }
    }

    @PluginMethod
    fun cancelChatRequest(call: PluginCall) {
        val requestId = call.getString("requestId") ?: return call.reject("Missing request ID")
        activeChatRequests.remove(requestId)?.disconnect()
        val result = JSObject()
        result.put("success", true)
        call.resolve(result)
    }

    // Read only the non-secret Flutter SharedPreferences entries needed to
    // migrate chat history and ordinary chat configuration into the Hybrid UI.
    // API keys remain in FlutterSecureStorage and are deliberately excluded.
    private fun securePrefs() = context.getSharedPreferences("XiaowoHybridSecure", android.content.Context.MODE_PRIVATE)

    private fun encryptionKey(): java.security.Key {
        val keyStore = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val alias = "xiaowo_hybrid_aes_key"
        val existing = keyStore.getKey(alias, null)
        if (existing != null) return existing
        val generator = javax.crypto.KeyGenerator.getInstance(
            android.security.keystore.KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore"
        )
        val spec = android.security.keystore.KeyGenParameterSpec.Builder(
            alias,
            android.security.keystore.KeyProperties.PURPOSE_ENCRYPT or android.security.keystore.KeyProperties.PURPOSE_DECRYPT
        ).setBlockModes(android.security.keystore.KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(android.security.keystore.KeyProperties.ENCRYPTION_PADDING_NONE)
            .setRandomizedEncryptionRequired(true)
            .build()
        generator.init(spec)
        return generator.generateKey()
    }

    @PluginMethod
    fun readSecureValue(call: PluginCall) {
        val name = call.getString("key") ?: return call.reject("Missing key")
        val encoded = securePrefs().getString(name, null)
        if (encoded == null) {
            val empty = JSObject()
            empty.put("value", "")
            call.resolve(empty)
            return
        }
        try {
            val packed = android.util.Base64.decode(encoded, android.util.Base64.NO_WRAP)
            val iv = packed.copyOfRange(0, 12)
            val encrypted = packed.copyOfRange(12, packed.size)
            val cipher = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(javax.crypto.Cipher.DECRYPT_MODE, encryptionKey(), javax.crypto.spec.GCMParameterSpec(128, iv))
            val value = String(cipher.doFinal(encrypted), Charsets.UTF_8)
            val result = JSObject()
            result.put("value", value)
            call.resolve(result)
        } catch (error: Exception) {
            call.reject("Unable to decrypt secure value", error)
        }
    }

    @PluginMethod
    fun writeSecureValue(call: PluginCall) {
        val name = call.getString("key") ?: return call.reject("Missing key")
        val value = call.getString("value") ?: ""
        try {
            val cipher = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(javax.crypto.Cipher.ENCRYPT_MODE, encryptionKey())
            val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
            val packed = cipher.iv + encrypted
            securePrefs().edit().putString(name, android.util.Base64.encodeToString(packed, android.util.Base64.NO_WRAP)).apply()
            val result = JSObject()
            result.put("success", true)
            call.resolve(result)
        } catch (error: Exception) {
            call.reject("Unable to encrypt secure value", error)
        }
    }

    @PluginMethod
    fun readLegacyChatData(call: PluginCall) {
        val prefs = context.getSharedPreferences("FlutterSharedPreferences", android.content.Context.MODE_PRIVATE)
        val result = JSObject()
        val values = JSObject()
        val allowedExact = setOf(
            "chat.messages.v1",
            "chat.conversations.v1",
            "chat.activeConversation.v1",
            "chat.api.provider",
            "chat.api.url",
            "chat.api.model",
            "chat.api.headers",
            "chat.opencode.session"
        )
        for ((storedKey, rawValue) in prefs.all) {
            if (!storedKey.startsWith("flutter.")) continue
            val key = storedKey.removePrefix("flutter.")
            if (key !in allowedExact && !key.startsWith("chat.messages.v2.") && !key.startsWith("chat.beauty.") && !key.startsWith("chat.") && !key.startsWith("xiaowo.contacts.") && !key.startsWith("xiaowo.promptManager.")) continue
            when (rawValue) {
                is String -> values.put(key, rawValue)
                is Boolean, is Int, is Long, is Float -> values.put(key, rawValue.toString())
                is Set<*> -> values.put(key, org.json.JSONArray(rawValue.filterIsInstance<String>()).toString())
            }
        }
        result.put("available", true)
        result.put("preferences", values)
        call.resolve(result)
    }
}
`, 'utf8');

await writeFile(mainActivity, `package com.water1014.xiaowo

import android.os.Bundle
import com.getcapacitor.BridgeActivity

class MainActivity : BridgeActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        registerPlugin(XiaowoNativePlugin::class.java)
        super.onCreate(savedInstanceState)
    }
}
`, 'utf8');

const candidates = [new URL('app/build.gradle', root), new URL('app/build.gradle.kts', root)];
const gradleFile = candidates.find(existsSync);
if (!gradleFile) throw new Error('Generated Android app Gradle file was not found.');
let gradle = await readFile(gradleFile, 'utf8');
if (gradleFile.pathname.endsWith('.kts')) {
  gradle = gradle.replace(/versionCode\s*=\s*[^\n]+/, 'versionCode = 2');
  gradle = gradle.replace(/versionName\s*=\s*[^\n]+/, 'versionName = "1.0.1"');
  gradle = gradle.replace(/minSdk\s*=\s*[^\n]+/, 'minSdk = 23');
} else {
  gradle = gradle.replace(/versionCode\s+\d+/, 'versionCode 2');
  gradle = gradle.replace(/versionName\s+["'][^"']+["']/, 'versionName "1.0.1"');
  gradle = gradle.replace(/minSdkVersion\s+\d+/, 'minSdkVersion 23');
}
await writeFile(gradleFile, gradle, 'utf8');
console.log('Configured standalone Xiaowo Kotlin host and native bridge.');
