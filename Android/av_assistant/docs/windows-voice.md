# AV Windows Offline Voice Pipeline

## Implemented

- Native Windows Runner channel: \`av/windows_voice\`.
- Native event stream: \`av/windows_voice_events\`.
- TinyASR static library built for x64 MSVC and linked into the Windows runner.
- Models are loaded from \`%LOCALAPPDATA%\AVAssistant\Models\`:
  - \`en-fa.tzf\`
  - \`silero_vad.onnx\`
  - \`tinypar.tpar\`
  - \`tinylid.bin\`
- The microphone capture path uses WinMM at 16 kHz, mono, 16-bit PCM.
- The first audio segment is passed through VAD and language identification. A session is then created for either \`fa\` or \`en\`.
- Streaming partial/committed text is translated into AV chat events.
- Audio is processed in memory; this path does not save microphone recordings or send audio to a cloud service.
- Capture is stopped and native resources are released when the app closes.

## Current limitations

- TinyASR recognizes one language per session. Language identification selects Persian or English near the beginning of each utterance; it does not switch languages word by word.
- Windows Persian text-to-speech is not connected yet. The Windows TTS bridge currently reports unavailable rather than pretending speech playback works.
- Capture currently requests 16 kHz mono PCM from the Windows input mapper. A device that cannot provide that format may fail to start; a resampling fallback is not yet implemented.
- Real-microphone end-to-end testing still needs to be performed by explicitly starting the microphone in AV.

## Licensing

TinyASR is GPL-3.0-or-later and includes an additional app-store permission file. Before distributing AV with the library or model files, review the GPL source-distribution and license-notice requirements.

## Build

From the Flutter app directory:

\`\`\`powershell
flutter build windows --debug
flutter test test\\windows_automation_bridge_test.dart
\`\`\`
