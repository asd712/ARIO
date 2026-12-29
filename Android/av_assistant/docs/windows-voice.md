# ARIO Windows Offline Voice Pipeline

## Implemented

- Native Windows runner channels: `av/windows_voice` and `av/windows_voice_events`.
- Offline Persian speech recognition through the Vosk C API (Windows x64 runtime `v0.3.45`).
- The same Persian acoustic model used by Android: `vosk-model-small-fa-0.42`.
- Microphone capture uses WinMM at 16 kHz, mono, 16-bit PCM.
- Partial recognition text is streamed into the ARIO interface; final text is emitted when listening stops.
- The Vosk runtime DLLs are copied beside the Windows executable.
- CMake extracts the model archive and copies the model directory into `models/vosk-model-small-fa-0.42` beside the executable.
- Audio is processed locally; this path does not save microphone recordings or send audio to a cloud service.

## Build prerequisites

From the repository root, run `scripts/prepare-vosk-model.ps1` to download and validate the official model archive. It places the file at:

`android/app/src/main/assets/vosk-model-small-fa-0.42.zip`

The archive is intentionally excluded from Git history. Download it from the official [Vosk model catalogue](https://alphacephei.com/vosk/models). Then run from `Android/av_assistant`:

```powershell
flutter pub get
flutter build windows --release
```

The Windows release output contains the Vosk runtime DLLs and the extracted Persian model directory. Do not distribute the executable without those sibling files and the `models` directory.

## Scope and limitations

- This configuration uses the Persian model only. Automatic Persian/English language detection from the previous TinyASR pipeline is not included.
- Windows Persian text-to-speech is not connected yet; the Windows TTS bridge reports unavailable instead of pretending speech playback works.
- Microphone capture currently requests 16 kHz mono PCM from the Windows input mapper. A device that cannot provide that format may fail to start; a resampling fallback is not implemented.
- A real-microphone end-to-end listening test is still required on the target Windows device.

## Licensing

- Vosk API and the Persian Vosk model are distributed under Apache License 2.0; see `THIRD_PARTY_NOTICES.md` and `THIRD_PARTY_LICENSES/Apache-2.0.txt`.
- The vendored Windows runtime is the upstream Vosk `v0.3.45` Windows x64 release. Its accompanying MinGW runtime DLLs have separate upstream licensing terms; preserve the notices in `third_party/vosk-win64/` when redistributing them.
- The previous TinyASR / Tinylid GPL-3.0-or-later dependency has been removed from the Windows voice source and build configuration.