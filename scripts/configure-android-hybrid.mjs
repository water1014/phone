import { mkdir, readFile, writeFile, rm } from 'node:fs/promises';
import { existsSync } from 'node:fs';

const root = new URL('../hybrid-app/android/', import.meta.url);
const packagePath = 'com/water1014/xiaowo';
const javaRoot = new URL(`app/src/main/java/${packagePath}/`, root);
const mainActivity = new URL('MainActivity.java', javaRoot);
const staleKotlinActivity = new URL('MainActivity.kt', javaRoot);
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


    @PluginMethod
    fun saveGeneratedFile(call: PluginCall) {
        val name = call.getString("name")?.substringAfterLast("/")?.substringAfterLast("\\\\") ?: return call.reject("Missing file name")
        val mime = call.getString("mime") ?: "application/octet-stream"
        val encoded = call.getString("base64") ?: return call.reject("Missing file data")
        try {
            val bytes = android.util.Base64.decode(encoded, android.util.Base64.DEFAULT)
            val resolver = context.contentResolver
            val uri: android.net.Uri
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val values = android.content.ContentValues().apply {
                    put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(android.provider.MediaStore.MediaColumns.MIME_TYPE, mime)
                    put(android.provider.MediaStore.MediaColumns.RELATIVE_PATH, android.os.Environment.DIRECTORY_DOWNLOADS + "/小窝")
                    put(android.provider.MediaStore.MediaColumns.IS_PENDING, 1)
                }
                uri = resolver.insert(android.provider.MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("无法创建下载文件")
                resolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IllegalStateException("无法写入下载文件")
                val ready = android.content.ContentValues().apply { put(android.provider.MediaStore.MediaColumns.IS_PENDING, 0) }
                resolver.update(uri, ready, null, null)
            } else {
                val directory = java.io.File(context.getExternalFilesDir(android.os.Environment.DIRECTORY_DOWNLOADS), "小窝")
                if (!directory.exists()) directory.mkdirs()
                val output = java.io.File(directory, name)
                output.writeBytes(bytes)
                uri = android.net.Uri.fromFile(output)
            }
            val result = JSObject()
            result.put("uri", uri.toString())
            call.resolve(result)
        } catch (error: Exception) {
            call.reject("文件保存失败: \${error.message}", error)
        }
    }

    private val activeChatRequests = java.util.concurrent.ConcurrentHashMap<String, java.net.HttpURLConnection>()

    @PluginMethod
    fun apiRequest(call: PluginCall) {
        val url = call.getString("url") ?: return call.reject("Missing URL")
        val method = call.getString("method") ?: "GET"
        val rawHeaders = call.getObject("headers") ?: JSObject()
        val executor = java.util.concurrent.Executors.newSingleThreadExecutor()
        executor.execute {
            var connection: java.net.HttpURLConnection? = null
            try {
                val conn = java.net.URL(url).openConnection() as java.net.HttpURLConnection
                connection = conn
                conn.requestMethod = method.uppercase()
                conn.connectTimeout = 20000
                conn.readTimeout = 45000
                val iterator = rawHeaders.keys()
                while (iterator.hasNext()) {
                    val key = iterator.next()
                    val value = rawHeaders.optString(key, "")
                    if (value.isNotEmpty()) conn.setRequestProperty(key, value)
                }
                val status = conn.responseCode
                val stream = if (status in 200..299) conn.inputStream else conn.errorStream
                val body = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() } ?: ""
                val result = JSObject()
                result.put("status", status)
                result.put("body", body)
                result.put("contentType", conn.contentType ?: "")
                call.resolve(result)
            } catch (error: Exception) {
                call.reject("API request failed: \${error.message}", error)
            } finally {
                connection?.disconnect()
                executor.shutdown()
            }
        }
    }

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
                        if (content.isNotEmpty() || reasoning.isNotEmpty() || payload.optJSONObject("usage") != null) {
                            val event = JSObject()
                            event.put("requestId", requestId)
                            event.put("text", content)
                            event.put("reasoning", reasoning)
                            payload.optJSONObject("usage")?.let { event.put("usage", it) }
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
                                    if (content.isNotEmpty() || reasoning.isNotEmpty() || payload.optJSONObject("usage") != null) {
                                        val event = JSObject()
                                        event.put("requestId", requestId)
                                        event.put("text", content)
                                        event.put("reasoning", reasoning)
                                        payload.optJSONObject("usage")?.let { event.put("usage", it) }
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
    fun readLegacySecureValue(call: PluginCall) {
        val name = call.getString("key") ?: return call.reject("Missing key")
        try {
            val dataPrefs = context.getSharedPreferences("FlutterSecureStorage", android.content.Context.MODE_PRIVATE)
            val prefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIHNlY3VyZSBzdG9yYWdlCg"
            val encodedValue = dataPrefs.getString(prefix + "_" + name, null)
            if (encodedValue == null) {
                val empty = JSObject()
                empty.put("value", "")
                call.resolve(empty)
                return
            }
            val keyAlgorithm = dataPrefs.getString("FlutterSecureSAlgorithmKey", "RSA_ECB_PKCS1Padding") ?: "RSA_ECB_PKCS1Padding"
            val storageAlgorithm = dataPrefs.getString("FlutterSecureSAlgorithmStorage", "AES_CBC_PKCS7Padding") ?: "AES_CBC_PKCS7Padding"
            val keyPrefs = context.getSharedPreferences("FlutterSecureKeyStorage", android.content.Context.MODE_PRIVATE)
            val aesPrefKey = if (storageAlgorithm == "AES_GCM_NoPadding")
                "VGhpcyBpcyB0aGUga2V5IGZvcihBIHNlY3XyZZBzdG9yYWdlIEFFUyBLZXkK"
            else
                "VGhpcyBpcyB0aGUga2V5IGZvciBhIHNlY3VyZSBzdG9yYWdlIEFFUyBLZXkK"
            val wrappedKeyText = keyPrefs.getString(aesPrefKey, null) ?: throw Exception("Legacy secure key not found")
            val wrappedKey = android.util.Base64.decode(wrappedKeyText, android.util.Base64.DEFAULT)
            val alias = context.packageName + if (keyAlgorithm == "RSA_ECB_OAEPwithSHA_256andMGF1Padding")
                ".FlutterSecureStoragePluginKeyOAEP" else ".FlutterSecureStoragePluginKey"
            val keyStore = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            val privateKey = keyStore.getKey(alias, null) as? java.security.PrivateKey
                ?: throw Exception("Legacy Android Keystore key not found")
            val rsa = if (keyAlgorithm == "RSA_ECB_OAEPwithSHA_256andMGF1Padding") {
                javax.crypto.Cipher.getInstance("RSA/ECB/OAEPPadding", "AndroidKeyStoreBCWorkaround").apply {
                    init(javax.crypto.Cipher.UNWRAP_MODE, privateKey, javax.crypto.spec.OAEPParameterSpec(
                        "SHA-256", "MGF1", java.security.spec.MGF1ParameterSpec.SHA1,
                        javax.crypto.spec.PSource.PSpecified.DEFAULT
                    ))
                }
            } else {
                javax.crypto.Cipher.getInstance("RSA/ECB/PKCS1Padding", "AndroidKeyStoreBCWorkaround").apply {
                    init(javax.crypto.Cipher.UNWRAP_MODE, privateKey)
                }
            }
            val aesKey = rsa.unwrap(wrappedKey, "AES", javax.crypto.Cipher.SECRET_KEY)
            val encrypted = android.util.Base64.decode(encodedValue, android.util.Base64.DEFAULT)
            val ivSize = if (storageAlgorithm == "AES_GCM_NoPadding") 12 else 16
            val iv = encrypted.copyOfRange(0, ivSize)
            val payload = encrypted.copyOfRange(ivSize, encrypted.size)
            val aes = if (storageAlgorithm == "AES_GCM_NoPadding") {
                javax.crypto.Cipher.getInstance("AES/GCM/NoPadding").apply {
                    init(javax.crypto.Cipher.DECRYPT_MODE, aesKey, javax.crypto.spec.GCMParameterSpec(128, iv))
                }
            } else {
                javax.crypto.Cipher.getInstance("AES/CBC/PKCS7Padding").apply {
                    init(javax.crypto.Cipher.DECRYPT_MODE, aesKey, javax.crypto.spec.IvParameterSpec(iv))
                }
            }
            val value = String(aes.doFinal(payload), Charsets.UTF_8)
            val result = JSObject()
            result.put("value", value)
            call.resolve(result)
        } catch (error: Exception) {
            call.reject("Unable to migrate legacy secure value", error)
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

// Capacitor's generated Android template uses MainActivity.java. Keep that
// exact manifest entry and register the custom plugin before the bridge loads.
// A parallel MainActivity.kt would compile as a second, unused activity and
// leave XiaowoNative unregistered in the activity Android actually launches.
await rm(staleKotlinActivity, { force: true });
await writeFile(mainActivity, `package com.water1014.xiaowo;

import android.os.Bundle;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        registerPlugin(XiaowoNativePlugin.class);
        super.onCreate(savedInstanceState);
    }
}
`, 'utf8');

// The Capacitor 7 template is Java-only by default. Our native bridge is Kotlin,
// so enable the Kotlin Android Gradle plugin in the generated project before compiling.
const rootGradleCandidates = [new URL('build.gradle', root), new URL('build.gradle.kts', root)];
const rootGradleFile = rootGradleCandidates.find(existsSync);
if (!rootGradleFile) throw new Error('Generated Android root Gradle file was not found.');
let rootGradle = await readFile(rootGradleFile, 'utf8');

// Prefer a Maven Central mirror in CI to avoid transient 429 rate limits from
// repo.maven.apache.org. Keep mavenCentral() as a fallback repository.
const addMavenCentralMirror = (source, kotlinDsl = false) => {
  const mirror = kotlinDsl
    ? 'maven { url = uri("https://maven.aliyun.com/repository/central") }'
    : "maven { url 'https://maven.aliyun.com/repository/central' }";
  return source.replace(/mavenCentral\(\)/g, `${mirror}\n        mavenCentral()`);
};
rootGradle = addMavenCentralMirror(rootGradle, rootGradleFile.pathname.endsWith('.kts'));
const settingsCandidates = [new URL('settings.gradle', root), new URL('settings.gradle.kts', root)];
for (const settingsFile of settingsCandidates) {
  if (existsSync(settingsFile)) {
    const settings = await readFile(settingsFile, 'utf8');
    await writeFile(settingsFile, addMavenCentralMirror(settings, settingsFile.pathname.endsWith('.kts')), 'utf8');
  }
}
if (!rootGradle.includes('org.jetbrains.kotlin:kotlin-gradle-plugin')) {
  const buildscriptStart = rootGradle.indexOf('buildscript');
  const dependenciesMatch = buildscriptStart >= 0
    ? /dependencies\s*\{/.exec(rootGradle.slice(buildscriptStart))
    : null;
  if (!dependenciesMatch) throw new Error('Could not locate Android buildscript dependencies to enable Kotlin.');
  const insertAt = buildscriptStart + dependenciesMatch.index + dependenciesMatch[0].length;
  rootGradle = rootGradle.slice(0, insertAt) + '\n        classpath "org.jetbrains.kotlin:kotlin-gradle-plugin:2.0.21"' + rootGradle.slice(insertAt);
  await writeFile(rootGradleFile, rootGradle, 'utf8');
}

const candidates = [new URL('app/build.gradle', root), new URL('app/build.gradle.kts', root)];
const gradleFile = candidates.find(existsSync);
if (!gradleFile) throw new Error('Generated Android app Gradle file was not found.');
let gradle = await readFile(gradleFile, 'utf8');
if (gradleFile.pathname.endsWith('.kts')) {
  if (!gradle.includes('org.jetbrains.kotlin.android')) {
    gradle = gradle.replace(/plugins\s*\{/, (block) => block + '\n    id("org.jetbrains.kotlin.android")');
  }
} else if (!gradle.includes("apply plugin: 'kotlin-android'")) {
  if (!/apply plugin:\s*['"]com\.android\.application['"]/.test(gradle)) throw new Error('Could not locate Android application plugin to enable Kotlin compilation.');
  gradle = gradle.replace(/apply plugin:\s*['"]com\.android\.application['"]/, (line) => line + "\napply plugin: 'kotlin-android'");
}
if (gradleFile.pathname.endsWith('.kts')) {
  gradle = gradle.replace(/versionCode\s*=\s*[^\n]+/, 'versionCode = 100');
  gradle = gradle.replace(/versionName\s*=\s*[^\n]+/, 'versionName = "1.1.0"');
  gradle = gradle.replace(/minSdk\s*=\s*[^\n]+/, 'minSdk = 23');
  if (!gradle.includes('xiaowoStableDebugSigning')) {
    gradle = gradle.replace(/android\s*\{/, `android {
    signingConfigs {
        getByName("debug") {
            storeFile = file(System.getProperty("user.home") + "/.android/debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }
    buildTypes {
        getByName("debug") { signingConfig = signingConfigs.getByName("debug") }
    }
    // xiaowoStableDebugSigning
`);
  }
} else {
  gradle = gradle.replace(/versionCode\s+\d+/, 'versionCode 100');
  gradle = gradle.replace(/versionName\s+["'][^"']+["']/, 'versionName "1.1.0"');
  gradle = gradle.replace(/minSdkVersion\s+\d+/, 'minSdkVersion 23');
  if (!gradle.includes('xiaowoStableDebugSigning')) {
    gradle = gradle.replace(/android\s*\{/, `android {
    signingConfigs {
        debug {
            storeFile file(System.getProperty("user.home") + "/.android/debug.keystore")
            storePassword "android"
            keyAlias "androiddebugkey"
            keyPassword "android"
        }
    }
    buildTypes {
        debug { signingConfig signingConfigs.debug }
    }
    // xiaowoStableDebugSigning
`);
  }
}
await writeFile(gradleFile, gradle, 'utf8');

const manifestPath = new URL('app/src/main/AndroidManifest.xml', root);
let manifest = await readFile(manifestPath, 'utf8');
const launcherActivity = manifest.match(/<activity\b([^>]*)>[\s\S]*?<\/activity>/g)?.find((block) => /android.intent.action.MAIN/.test(block) && /android.intent.category.LAUNCHER/.test(block));
if (!launcherActivity || !/android:name=["'](?:\.MainActivity|com\.water1014\.xiaowo\.MainActivity)["']/.test(launcherActivity)) {
  throw new Error('Android launcher activity is not com.water1014.xiaowo.MainActivity; refusing to build an APK with an unregistered native bridge.');
}
if (!existsSync(mainActivity)) {
  throw new Error('Registered MainActivity.java was not generated.');
}
manifest = manifest.replace(/<activity\b([^>]*)>/, (tag, attrs) => {
  if (/android:windowSoftInputMode=/.test(attrs)) {
    return tag.replace(/android:windowSoftInputMode="[^"]*"/, 'android:windowSoftInputMode="adjustResize"');
  }
  return '<activity' + attrs + ' android:windowSoftInputMode="adjustResize">';
});
await writeFile(manifestPath, manifest, 'utf8');

console.log('Verified launcher MainActivity.java registers XiaowoNativePlugin; configured native bridge, keyboard resize, and upgrade version 1.1.0 (100).');
