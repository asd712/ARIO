# ARIO — Persian-First Voice & Desktop Assistant

[![ARIO validation](https://github.com/asd712/ARIO/actions/workflows/ci.yml/badge.svg)](https://github.com/asd712/ARIO/actions/workflows/ci.yml)

ARIO is a Persian-first assistant built to make everyday digital tasks easier through natural voice and text interaction. The project brings together an Android application and a Windows companion, with a focus on an accessible Persian experience and a foundation for practical AI-assisted workflows.

## Product status

ARIO has progressed beyond a concept or UI-only demo: **working, installable Android and Windows builds are available**, and both platform versions have been confirmed to install and run.

The repository also includes automated validation for the Android codebase and Windows companion. The latest GitHub Actions validation completed successfully.

## Platform experience

### Android application

- Flutter-based application with Persian-first, right-to-left (RTL) interface.
- Chat and text interaction foundation, with voice input/output integrations.
- Intent routing and local command-engine components.
- Local file discovery and storage-recommendation components.
- Extensible AI-provider catalog and provider-management layer.

### Windows companion

- Native Windows companion built on .NET 10.
- Command validation and allowlist-oriented execution design.
- Security building blocks including credential-storage primitives, message signing, and replay checks.
- Release configuration and built-in self-test support.

## Engineering highlights

- Two-platform project structure with clearly separated Android and Windows components.
- Flutter/Dart and C#/.NET implementation.
- Persian localization and RTL interface considerations.
- Modular intent, provider, and command-handling architecture.
- Automated build and test workflow through GitHub Actions.
- Security-conscious design for future cross-device capabilities.

## Repository structure

```text
.github/workflows/       GitHub Actions validation
Android/av_assistant/    Flutter Android application
Android/docs/            Architecture and integration notes
Windows/AVRemoteAgent/   .NET Windows companion
```

## Build and validate

### Android

Requirements: Flutter stable, compatible Dart SDK, Android SDK/build tools, and a supported JDK.

```powershell
cd Android/av_assistant
flutter pub get
flutter analyze
flutter test
```

### Windows

Requirements: Windows and the .NET 10 SDK.

```powershell
cd Windows/AVRemoteAgent
dotnet restore .\AVRemoteAgent.csproj
dotnet build .\AVRemoteAgent.csproj --configuration Release
dotnet .\bin\Release\net10.0-windows\AVRemoteAgent.dll --self-test
```

## Validation results

The project has passed the following checks:

- **Android:** 55 Flutter tests passed in local validation.
- **Windows:** Release build completed successfully.
- **Windows self-test:** 14 checks passed.
- **GitHub Actions:** latest `ARIO validation` workflow completed successfully.
- **Installable builds:** Android and Windows packages have both been confirmed to install and run.

## Development roadmap

- Continue improving the Android and Windows user experience.
- Expand Persian voice interaction and local assistant workflows.
- Continue integration work for secure, explicitly authorized communication between the Android and Windows components.
- Add further automated coverage as cross-platform features mature.

## Security

The Windows network transport is not enabled by default. Cross-device capabilities are being developed with an emphasis on authenticated pairing, explicit user approval, and safe handling of commands. Do not expose development components as production network services.

## Feedback

Issues and constructive technical feedback are welcome. Please do not include passwords, access tokens, private keys, or personal data in issue reports.