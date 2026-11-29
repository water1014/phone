# Xiaowo Hybrid App

A clean, independent implementation. This app does not import the old root web frontend
or Flutter widget tree.

## Stack

- React + TypeScript + Vite for the app UI.
- Capacitor 7 as the Android WebView host.
- Kotlin Capacitor plugin for native Android capabilities.
- CSS design tokens and components live inside this folder.

## Local development

```bash
npm install
npm run dev
```

## Android build

```bash
npm install
npm run build
npx cap add android
node ../scripts/configure-android-hybrid.mjs
npx cap sync android
cd android && ./gradlew assembleDebug
```

The app ID remains `com.water1014.xiaowo`. The Android workflow uses the repository's
stable debug signing key. An APK can replace an installed build only when package ID,
signing certificate, and version ordering are compatible.

## Scope of this first UI milestone

The new shell includes home, chat shell with local draft/history persistence, memory,
diary, and more pages. AI provider integration, full data stores, media foreground
playback, notifications, file operations, and background generation are future milestones.
