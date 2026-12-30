# ARIO — Persian-first voice assistant for Android & Windows

[![ARIO validation](https://github.com/asd712/ARIO/actions/workflows/ci.yml/badge.svg)](https://github.com/asd712/ARIO/actions/workflows/ci.yml)

ARIO is a Persian-first voice and text assistant designed to make everyday computer and device tasks easier. It combines an Android application, a Windows desktop client, and a .NET Windows companion, with a focus on natural Persian interaction and practical local workflows.

> **COMING SOON / ROADMAP: Control your Windows PC from an Android phone. iPhone and iOS support are also planned. This cross-device feature is not available in the current preview yet.**
>
> **به‌زودی در نقشهٔ راه ARIO: کنترل رایانهٔ Windows از طریق گوشی Android؛ پشتیبانی از iPhone و iOS نیز در برنامهٔ توسعه قرار دارد. این قابلیت هنوز در نسخهٔ فعلی فعال نیست.**

![ARIO Windows desktop application](docs/screenshots/ario-windows-desktop.png)

## Product at a glance

- **Android application:** Flutter client with Persian-first right-to-left interface, chat, voice interaction, and local assistant workflows.
- **Windows desktop:** Flutter desktop client with a native Windows bridge for desktop interaction and speech features.
- **Windows companion:** .NET 10 worker containing command-validation and device-security building blocks for future cross-device workflows.

Working, installable Android and Windows builds have been verified on the development machine.

## Implemented capabilities

- Persian chat experience and RTL interface.
- Voice capture and offline Persian speech input; Android Persian text-to-speech integration.
- Intent routing and an allowlist-oriented local command engine.
- Desktop application launching and local file-discovery components.
- Storage and device-management helper workflows.
- Extensible AI-provider catalog and provider configuration.
- Windows-side command validation, protected credential storage, message signing, and replay checks.
- Shared Android/Windows project structure with automated Flutter and .NET validation.

## Technology

- Flutter and Dart for the cross-platform client.
- Kotlin/Android integration for mobile capabilities.
- C++/Win32 native bridge for Windows desktop integration.
- C# and .NET 10 for the Windows companion.
- Local speech-engine integrations and modular AI-provider architecture.
- GitHub Actions for automated tests and build validation.

## Repository structure

```text
.github/workflows/       CI validation
Android/av_assistant/    Flutter Android and Windows desktop client
Android/docs/            Architecture and integration notes
Windows/AVRemoteAgent/   .NET Windows companion
```

## Build and validate

### Android

Requirements: Flutter stable, Android SDK/build tools, JDK 17+, and the Android Gradle tooling versions in the project wrapper.

```powershell
cd Android/av_assistant
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

### Windows desktop

Requirements: Flutter stable and Visual Studio C++ desktop build tools. The native Windows voice bridge uses the Vosk API runtime in `third_party/vosk-win64`. Run `scripts/prepare-vosk-model.ps1` from the repository root before building; it downloads and validates the official Persian model archive, which the Windows build extracts beside the executable.

```powershell
cd Android/av_assistant
flutter build windows --release
```

### Windows companion

Requirements: Windows and the .NET 10 SDK.

```powershell
cd Windows/AVRemoteAgent
dotnet build .\AVRemoteAgent.csproj --configuration Release
dotnet .\bin\Release\net10.0-windows\AVRemoteAgent.dll --self-test
```

## Validation

- **Flutter tests:** 55 passed in local validation.
- **Windows companion:** Release build succeeded.
- **Windows companion self-test:** 14 checks passed.
- **GitHub Actions:** latest `ARIO validation` workflow completed successfully.
- **Application builds:** Android and Windows installable builds have been verified on the development machine.

## Release status

The public `v0.1.0` preview release is available on [GitHub Releases](https://github.com/asd712/ARIO/releases/tag/v0.1.0).

- **Windows:** the portable x64 ZIP and its SHA-256 checksum are published. This is a portable package, not a Setup.exe installer.
- **Android:** the updated signed preview APK uses application ID `io.github.asd712.ario`, launcher label `AV Android`, version `0.1.0` (versionCode `1`), and supports `arm64-v8a`, `armeabi-v7a`, and `x86_64`. APK signature and alignment checks passed locally. Current asset availability and download links are listed on the GitHub Release page.
- **Automated validation:** 55 Flutter tests passed locally. The Windows companion Release build and its 14 self-test checks passed.
- **Device verification:** microphone capture, Persian speech recognition, and Persian text-to-speech still require testing on physical target devices.
- **Windows voice scope:** offline Persian Vosk input is included; automatic Persian/English detection and Windows text-to-speech are not included in this preview.
- **Cross-device scope:** the Windows companion keeps remote transport disabled; current security tests cover local primitives, not end-to-end remote communication.

This is an early preview. Physical-device audio compatibility and end-to-end cross-device communication are not claimed as verified.
## Security and integration

The Windows companion keeps remote transport hard-disabled. Future Android-to-Windows communication is being developed around authenticated pairing, explicit user approval, and safe command authorization. The current security self-tests validate local command and credential primitives; they do not claim end-to-end remote transport security.

## Third-party components

- The Persian Vosk model (`vosk-model-small-fa-0.42`) is distributed under Apache License 2.0. Its license text is included in `Android/av_assistant/THIRD_PARTY_LICENSES/`.
- The Windows native speech bridge uses the Vosk API `v0.3.45` and the Persian Vosk model. Vosk API and model licensing is documented as Apache License 2.0. The official Windows package also contains MinGW runtime DLLs with separate license terms; preserve the notices in `third_party/vosk-win64/licenses/`.
- See `Android/av_assistant/THIRD_PARTY_NOTICES.md` for attribution and additional notices.

## License

No project-wide open-source license has been selected. All rights remain with their respective owners; public visibility does not grant permission to reuse or redistribute the project source.
## Search keywords

ARIO is also relevant to searches for **AI assistant**, **voice assistant**, **desktop assistant**, **computer assistant**, **Windows assistant**, **Android assistant**, **Windows desktop app**, **Android app**, **Persian AI**, **Farsi voice assistant**, **offline voice assistant**, **speech recognition**, **text to speech (TTS)**, **speech to text (STT)**, **voice control**, **Flutter assistant**, and **cross-platform assistant**. The project combines Persian-language voice and text interaction with Android and Windows desktop workflows.