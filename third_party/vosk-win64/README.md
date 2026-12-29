# Vosk Windows runtime

This folder contains the official Windows x64 binary distribution from the Vosk API `v0.3.45` release.

- Upstream project: https://github.com/alphacep/vosk-api
- Release: https://github.com/alphacep/vosk-api/releases/tag/v0.3.45
- Download asset: `vosk-win64-0.3.45.zip`
- Archive SHA-256: `F1DCC9CCA460630F81EA8F71794F69C80BED6556D2A4E6237B5785E1D2DFF34B`
- Vosk API license: Apache License 2.0 (`LICENSE`).

The runtime DLLs are loaded dynamically; the import library is not required. The bundled MinGW runtime DLLs have separate terms: GCC's `libstdc++` and `libgcc` use GPLv3 with the GCC Runtime Library Exception, and `libwinpthread` has its own permissive license. Copies of the applicable notices are included in `licenses/`.
