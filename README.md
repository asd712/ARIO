# ARIO — Persian-First Desktop & Voice Assistant

ARIO is an early-stage, Persian-first assistant project designed to make everyday computer and device tasks easier through voice and text.

## Project overview

This repository contains two related components:

- **Android client** — a Flutter application with a Persian-first, right-to-left interface, voice-related integrations, local utilities, and an extensible AI-provider layer.
- **Windows companion prototype** — a .NET worker and security-focused command-handling components intended to support a future, explicitly authorized Android-to-Windows workflow.

## Implemented capabilities

- Persian-first chat interface and RTL layout.
- Voice input/output integration points and speech bridge abstractions.
- Intent routing and a local command engine with an allowlist-oriented design.
- Local file search and storage recommendation components.
- Pluggable AI-provider catalog and provider management.
- Windows-side command validation, credential-storage primitives, message signing, and replay checks.

## Current status — work in progress

ARIO is an active prototype, not a production-ready release.

- The Android app and Windows companion are separate components at this stage.
- **Android-to-Windows remote control is not operational.** Windows network transport remains disabled; protocol alignment, pairing, authenticated transport, explicit user approval, and end-to-end integration testing are still required.
- An installable Android APK has not yet been verified for this repository snapshot.
- The Persian Vosk model archive is intentionally excluded until its redistribution terms are verified.
- No project-wide open-source license has been selected yet. Until a license is added, standard copyright applies; viewing the public source does not grant permission to reuse or redistribute it.

## Repository structure

```text
.github/workflows/       CI validation workflow
Android/av_assistant/    Flutter Android application
Android/docs/            Architecture and integration notes
Windows/AVRemoteAgent/   .NET Windows companion prototype
```

## Run the Android project

Requirements: Flutter stable, compatible Dart SDK, Android SDK/build tools, and a supported JDK.

```powershell
cd Android/av_assistant
flutter pub get
flutter analyze
flutter test
```

## Build the Windows companion

Requirements: Windows and the .NET 10 SDK.

```powershell
cd Windows/AVRemoteAgent
dotnet restore .\AVRemoteAgent.csproj
dotnet build .\AVRemoteAgent.csproj --configuration Release
dotnet .\bin\Release\net10.0-windows\AVRemoteAgent.dll --self-test
```

## Validation

The project snapshot was locally validated before publication:

- Flutter test suite: **55 tests passed**.
- Windows companion Release build: **successful**.
- Windows security/core self-test: **14 checks passed**.

These are local results; the GitHub Actions workflow will provide independent CI results after the first push. Android APK packaging still needs a successful build and verification.

## Security notes

- The Windows network listener/transport is intentionally disabled.
- Do not expose the prototype to a network or treat it as a production remote-control service.
- Keep signing keys, certificates, local settings, credentials, runtime data, and build outputs out of version control.
- Review permissions and require explicit approval before enabling any future side-effecting remote action.

## Contributions and feedback

Issues and constructive feedback are welcome. Please include reproduction steps and relevant environment details, but never post passwords, tokens, private keys, or personal data.