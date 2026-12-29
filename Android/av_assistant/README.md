# AV Assistant — Android

**Brand:** AV  
**Product:** دستیار هوشمند AV  
**Platform:** Android (Flutter + native Kotlin)

## Security status

This is a development build, not a production-ready release.

- Android cleartext HTTP traffic is explicitly disabled.
- ARIO client pins the expected TLS certificate SHA-256 fingerprint and validates endpoint address, port, path, and device identity fields before connecting.
- Pairing keys are stored through Flutter Secure Storage; in-memory key buffers are cleared on disconnect, failed pairing, and disposal where possible.
- Incoming WebSocket messages are bounded before JSON processing, and concurrent pending commands are capped.
- Release builds no longer use the Android debug signing key. A release must be signed using an externally supplied keystore configuration.

## ARIO integration status — not yet interoperable

The Android ARIO client is a protocol prototype. It currently expects UDP discovery on port 45870, WebSocket pairing/authentication messages, and signed text-command messages. The Windows AVRemoteAgent currently hard-disables its network transport and its inactive WebSocket prototype does not implement that message protocol. Do not enable remote control until both sides implement the same reviewed protocol and end-to-end integration tests pass.

## Implemented in the current source tree

- Persian-first, right-to-left Flutter chat interface.
- Offline Persian speech recognition integration using the bundled Vosk model asset.
- Android Text-to-Speech integration with Persian-language availability checks.
- Voice interaction controls, including manual capture and live conversation mode.
- Local storage statistics and MediaStore-based media/file indexing, subject to Android runtime permissions.
- User-selected folder access through the Storage Access Framework.
- Duplicate-media review using SHA-256 hashing, with explicit user selection/confirmation before deletion.
- File search and storage recommendation services.
- Allowlisted app-launch requests through the native Android method channel.
- AI provider manager and provider catalog, with provider secrets stored through Flutter Secure Storage.

## Release signing

The debug signing key is not used for release builds. Configure these environment variables on the release build machine:

- `AV_ANDROID_KEYSTORE_PATH`
- `AV_ANDROID_KEY_ALIAS`
- `AV_ANDROID_KEYSTORE_PASSWORD`
- `AV_ANDROID_KEY_PASSWORD`

Do not commit the keystore or passwords. Without this configuration, the release output is unsigned and must not be distributed.

## Android entry point and native integration

The launcher activity in `android/app/src/main/AndroidManifest.xml` is `.AVMainActivity`. It implements the native method/event channels used by `lib/services/voice_bridge.dart`. `MainActivity` remains a basic Flutter activity and is not the manifest launcher.

The bundled Vosk model is stored at `android/app/src/main/assets/vosk-model-small-fa-0.42.zip`.

## Verification status

- `dart analyze`: passed with no issues after the current client changes.
- Flutter test execution was blocked because the installed Flutter SDK directory is not a Git clone; Flutter's launcher requires a Git checkout. Dart analysis was run directly using the bundled Dart SDK.
- Android Gradle release build is being verified separately; the machine did not initially have `JAVA_HOME` configured, so the installed IntelliJ Java runtime is being used.
- A release APK was previously built and archived in the workspace; that artifact has not been revalidated after the signing configuration change.
- iOS native project/build configuration is not present in this Android Flutter project directory. A native iOS build requires a macOS/Xcode environment.

## Project boundaries

- Android work remains under this directory.
- Windows companion project: `D:\AziznDesktop-Android-iOS\Windows\AVRemoteAgent`.
- Do not use the Android client against an unauthenticated or unreviewed endpoint.
