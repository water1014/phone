# Xiaowo Hybrid Android

This branch is the parallel Hybrid implementation. The Flutter application remains in
`flutter_app/` and is not removed or modified by this migration.

## Architecture

- Android host: Capacitor 7 generated Android project, with a Kotlin `MainActivity`.
- UI: the existing web frontend (HTML/CSS/JavaScript), copied into `www/` by
  `scripts/prepare-web.mjs`.
- Native bridge: `window.XiaowoNative`, backed by the Capacitor plugin
  `XiaowoNativePlugin` on Android. Browser previews degrade gracefully.
- Data migration: the first launch attempts an additive snapshot of the old Flutter
  `FlutterSharedPreferences` store into the namespaced localStorage key
  `xiaowo:legacy-flutter-preferences:v1`. The original native preferences are never
  deleted or rewritten. Feature-specific migration must be implemented after each
  store schema is verified.
- Package identity: `com.water1014.xiaowo`, aligned with the Flutter app. APK
  replacement additionally requires the same signing certificate and a higher
  versionCode. The Hybrid workflow uses the repository's stable
  `ANDROID_DEBUG_KEYSTORE_BASE64` secret.

## First milestone

1. Generate and compile the Capacitor Android host.
2. Register the Kotlin bridge and expose runtime information.
3. Read legacy Flutter shared preferences without destructive migration.
4. Build a debug APK as a CI artifact.

This milestone does not yet port the Flutter feature screens, media foreground service,
SQLite/filesystem stores, or all Flutter localStorage/IndexedDB data. Those are separate,
testable migration steps.
