# ARIO Android Client

The Android application is the mobile client for ARIO, a Persian-first voice and text assistant. It is built with Flutter and native Kotlin integrations.

## Product capabilities

- Persian-first chat interface with right-to-left layout.
- Offline Persian speech recognition using the Vosk model.
- Android Text-to-Speech integration with Persian-language availability checks.
- Voice capture controls and live-conversation mode.
- Local storage statistics and MediaStore-based media/file indexing.
- User-selected folder access through Android Storage Access Framework.
- File search and storage-recommendation services.
- Allowlisted app-launch requests through a native Android method channel.
- AI-provider catalog and configuration, with provider secrets stored through Flutter Secure Storage.

## Build

Requirements: Flutter stable, Android SDK/build tools, JDK 17+, and the Android Gradle versions configured in `android/`.

The Persian Vosk model archive (about 53.4 MB) is not stored in Git. From the repository root, run `scripts/prepare-vosk-model.ps1` to download and validate it from the [official Vosk model catalogue](https://alphacephei.com/vosk/models). The script places it at:

```text
android/app/src/main/assets/vosk-model-small-fa-0.42.zip
```

The model is licensed under Apache License 2.0. The license text and attribution are documented in `THIRD_PARTY_NOTICES.md` and `THIRD_PARTY_LICENSES/Apache-2.0.txt`.

Run the project checks and create a development APK:

```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

A debug APK is intended for development and direct testing. For a distributable release APK, configure a private signing keystore using these environment variables:

- `AV_ANDROID_KEYSTORE_PATH`
- `AV_ANDROID_KEY_ALIAS`
- `AV_ANDROID_KEYSTORE_PASSWORD`
- `AV_ANDROID_KEY_PASSWORD`

Never commit the keystore or its passwords.

## Cross-device security

The Android client includes protocol and secure-storage building blocks for future Android-to-Windows workflows. The Windows companion currently keeps remote transport disabled; the Android application remains useful for its local assistant and device-management workflows independently.

## Project layout

- `lib/` â€” Flutter application and assistant services.
- `android/` â€” Android launcher and native Kotlin integrations.
- `test/` â€” Flutter tests.
- `THIRD_PARTY_NOTICES.md` â€” model and asset attribution.