# Third-party notices

- **Vosk API:** The Android and Windows speech-recognition integrations use the Vosk API, licensed under Apache License 2.0. Windows bundles the upstream `vosk-win64-0.3.45` runtime. Source and release: https://github.com/alphacep/vosk-api.
- **Vosk Persian model (`vosk-model-small-fa-0.42`):** Apache License 2.0 according to the official Vosk model catalogue: https://alphacephei.com/vosk/models. The archive is used by Android and Windows builds but is excluded from Git history; its license text is provided in `THIRD_PARTY_LICENSES/Apache-2.0.txt`.
- **Windows Vosk runtime dependencies:** The official Windows x64 package includes MinGW runtime DLLs (`libstdc++-6.dll`, `libgcc_s_seh-1.dll`, and `libwinpthread-1.dll`). These components have separate upstream license terms; see `third_party/vosk-win64/README.md` and the upstream GCC / MinGW-w64 license notices. Do not describe these runtime components as Apache-licensed.
- **Android launcher icon:** Robot Assistant icon by Graphiqa, sourced from Flaticon: https://www.flaticon.com/free-icon/robot-assistant_8757219. The source asset is distributed under Flaticon's free license with attribution required.
- **Noto Naskh Arabic fonts:** Noto Naskh Arabic font files are included for Arabic/Persian script rendering. Retain the upstream SIL Open Font License notices when redistributing these font files.
- **Flutter and Android dependencies:** See package manifests and upstream package license notices for their respective licenses.
