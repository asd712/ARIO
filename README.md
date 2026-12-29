# ARIO — Persian-first Assistant

ARIO is a Persian-first voice and text assistant project with a Flutter Android client and a Windows companion prototype.

## Repository layout

- `Android/av_assistant`: Flutter/Dart Android application, native Kotlin integration, Persian RTL interface, voice pipeline, and local capabilities. The local Vosk model archive is excluded from Git until its redistribution terms are verified.
- `Android/docs`: Android architecture and verified integration-gap notes.
- `Windows/AVRemoteAgent`: .NET 10 Windows Worker Service prototype and command-security primitives.

## Current implementation

The Android app includes Persian-first chat, offline speech recognition integration, text-to-speech integration, local file/media search and storage recommendations, allowlisted app launch requests, and an AI provider catalog. Sensitive provider credentials are intended to remain in Android secure storage.

The Windows companion contains a strict command allowlist, DPAPI-backed credential storage, command-signature primitives, and replay checks. It is an early security prototype.

## Critical integration status

**Android-to-Windows remote control is not operational.** The Windows worker intentionally keeps network transport disabled. Android and Windows currently expect different protocols; pairing, authenticated transport, explicit approval, and end-to-end integration tests are incomplete. Do not enable a listener, expose ports, or connect the Android client to this prototype as if it were production-ready.

## Build prerequisites

### Android

- Flutter stable SDK and compatible Dart SDK
- Android SDK/platform and build tools
- JDK supported by the installed Android Gradle tooling

```powershell
cd Android/av_assistant
flutter pub get
flutter analyze
flutter test
```

### Windows companion

- .NET 10 SDK
- Windows

```powershell
cd Windows/AVRemoteAgent
dotnet restore .\AVRemoteAgent.csproj
dotnet build .\AVRemoteAgent.csproj --no-restore
dotnet .\bin\Debug\net10.0-windows\AVRemoteAgent.dll --self-test
```

A sanitized `appsettings.example.json` is provided for local setup. Keep local `appsettings.json`, credentials, certificates, logs, and runtime state out of version control. The Persian Vosk model archive is not committed; obtain and place a properly licensed copy at `Android/av_assistant/android/app/src/main/assets/vosk-model-small-fa-0.42.zip` before building a release that depends on offline recognition.

## Security rules

- No arbitrary shell or PowerShell execution.
- Keep remote transport disabled until a reviewed shared protocol, mutual authentication, pairing approval, least-privilege authorization, replay protection, and integration tests exist.
- Require explicit confirmation for side-effecting or sensitive actions.
- Never commit signing keys, certificates, local settings, logs, device credentials, or personal data.

## Platform scope

The current client is Android-first. A native iOS project is not included in this repository snapshot. iOS compilation requires macOS and Xcode.

## License

No project-wide license has been declared. Third-party notices and licenses remain with their respective components; select a project license before public distribution.