import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';

const root = new URL('../android/', import.meta.url);
const javaRoot = new URL('app/src/main/java/com/water1014/xiaowo/', root);
const mainActivity = new URL('MainActivity.kt', javaRoot);
const nativePlugin = new URL('XiaowoNativePlugin.kt', javaRoot);

if (!existsSync(new URL('app/src/main/AndroidManifest.xml', root))) {
  throw new Error('Capacitor Android project was not generated.');
}

await mkdir(javaRoot, { recursive: true });

await writeFile(nativePlugin, `package com.water1014.xiaowo

import android.content.Context
import android.content.SharedPreferences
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
        result.put("sdkInt", android.os.Build.VERSION.SDK_INT)
        call.resolve(result)
    }

    @PluginMethod
    fun readLegacyPreferences(call: PluginCall) {
        val prefs: SharedPreferences = context.getSharedPreferences(
            "FlutterSharedPreferences",
            Context.MODE_PRIVATE
        )
        val values = JSObject()
        for ((key, value) in prefs.all) {
            when (value) {
                is String, is Boolean, is Int, is Long, is Float, is Double ->
                    values.put(key, value)
                is Set<*> -> values.put(key, value.filterIsInstance<String>().toList())
                else -> values.put(key, value?.toString() ?: "")
            }
        }
        val result = JSObject()
        result.put("available", true)
        result.put("preferences", values)
        call.resolve(result)
    }
}
`, 'utf8');

let activity = `package com.water1014.xiaowo

import android.os.Bundle
import com.getcapacitor.BridgeActivity

class MainActivity : BridgeActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        registerPlugin(XiaowoNativePlugin::class.java)
        super.onCreate(savedInstanceState)
    }
}
`;
await writeFile(mainActivity, activity, 'utf8');

// Keep the application identity aligned with the existing Flutter build so a future
// signed build can be installed as an in-place update rather than a second app.
const gradleCandidates = [
  new URL('app/build.gradle', root),
  new URL('app/build.gradle.kts', root)
];
const gradleFile = gradleCandidates.find(existsSync);
if (!gradleFile) throw new Error('Could not find generated Android app Gradle file.');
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

console.log('Configured Xiaowo Kotlin host, native bridge plugin, and upgrade identity.');
