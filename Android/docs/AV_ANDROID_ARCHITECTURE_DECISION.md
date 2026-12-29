# AV Android — Architecture Decision

**Decision status:** Approved by the user on 2026-11-19.  
**Brand:** AV  
**Product name:** دستیار هوشمند AV  
**Android project:** `D:\AziznDesktop-Android-iOS\Android\av_assistant`

## Product scope for the first release
1. A Persian-first voice and text assistant for supported actions on the Android phone.
2. Secure remote interaction with the user's Windows assistant from the same Android app; this is part of the first release, not deferred.
3. One consistent conversational entry point for questions and supported tasks.

## Approved technical architecture
- Flutter/Dart for the cross-platform presentation layer and shared application logic.
- Kotlin for Android-native APIs, permissions, speech integration, intents, and any explicitly enabled accessibility integration.
- A typed, allowlisted Flutter-to-Kotlin boundary.
- A versioned, authenticated Windows bridge protocol over HTTPS/WebSocket, with explicit device pairing and least-privilege capabilities.
- A later iOS implementation may reuse Flutter UI and shared logic, while using separate native iOS integrations and respecting iOS platform restrictions.

## Non-negotiable safety and reliability rules
- Android and Windows capabilities are registered and deny-by-default.
- No arbitrary shell, PowerShell, or model-generated code execution.
- User confirmation is required before side-effecting or sensitive operations.
- Request only the Android permissions needed for a specific capability.
- Do not bypass Android security boundaries or claim unsupported operations succeeded.
- Keep the Windows reference project unchanged. The mobile app consumes reviewed contracts and behavior, not Windows-only binaries.

## Implementation sequence
1. Establish the Flutter app shell and Persian RTL home screen.
2. Resolve Flutter SDK/toolchain validation and generate the native Android project.
3. Add the voice pipeline with visible listening/speaking/error states.
4. Add Android capabilities in small, tested groups.
5. Define and implement the secure Windows pairing/bridge contract.
6. Test on a physical Android device and produce a verified APK.
7. Start iOS only after Android acceptance.
