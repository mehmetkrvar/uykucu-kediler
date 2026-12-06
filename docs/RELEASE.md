# Release builds (Day 26)

## What is set up
- Godot 4.7.2 export templates installed in `%APPDATA%/Godot/export_templates/4.7.2.stable/` (official GitHub
  release, SHA-512 checked).
- Editor settings: Android SDK `%LOCALAPPDATA%/Android/Sdk`, JDK 17 = the OpenJDK bundled with Unity
  (`C:/Program Files/Unity/Hub/Editor/6000.6.11f1/Editor/Data/PlaybackEngines/AndroidPlayer/OpenJDK`), debug keystore
  `%APPDATA%/Godot/keystores/debug.keystore` (standard `androiddebugkey` / `android`). A backup of the editor settings
  before the change: `editor_settings-4.7.tres.bak_day26`.
- `export_presets.cfg`: **Android** (`com.sleepycats.game`, version 1.0.0 / code 1, arm64-v8a + armeabi-v7a, portrait,
  immersive, adaptive + monochrome launcher icons, only the VIBRATE permission) and **Windows Desktop** (test build).
  Tests, docs, tools and test levels are excluded from the package.
- Phones use the Compatibility (OpenGL ES 3) renderer (`rendering_method.mobile`), desktop keeps Mobile.
- App icon: `scripts/tools/make_icon_svgs.py` writes `assets/icon/*.svg`, `scripts/tools/render_icons.gd` renders
  the PNGs (192 legacy, 512 store, 432 adaptive fg / bg / monochrome) and `splash.png` is the boot splash.

## Debug APK (sideload / emulator)
```
godot --headless --path . --export-debug "Android" build/android/uykucu-kediler-debug.apk
```
Verified on an Android 16 (API 36) emulator with the host GPU: menu, night theme, Bedtime Routine card, level 1 and
touch dragging work. With the software GPU (`-gpu swiftshader_indirect`) Godot's GLES3 canvas shader exceeds that
GPU's 261 uniform vectors and only the background colour shows: start the emulator with `-gpu host`.

## Release (Play Store) — needs the owner
1. Make the upload keystore once and keep it (and its password) safe; losing it means a new app listing:
   `keytool -genkeypair -v -keystore sleepycats-upload.keystore -alias sleepycats -keyalg RSA -keysize 2048 -validity 10000`
   Keep the file **outside** the project folder.
2. Give it to Godot without writing the password into the repo, with environment variables:
   `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER` (alias),
   `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`.
3. Google Play needs an **AAB**: install the Android build template (Project > Install Android Build Template, it
   unpacks `android_source.zip` into `res://android/`, already git-ignored), set `gradle_build/use_gradle_build=true`
   and `gradle_build/export_format=1`, then `--export-release "Android" build/android/uykucu-kediler.aab`
   (the first Gradle build downloads Gradle and its dependencies).
4. Raise `version/code` by 1 for every upload; keep `version/name` equal to `application/config/version`.

## iOS
Needs a Mac with Xcode and an Apple Developer account: export the Xcode project with the iOS template (already in the
templates folder) and sign / upload from Xcode.
