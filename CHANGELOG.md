# Changelog

All notable changes to this project will be documented in this file.

## [0.3.1] - 2026-12-22

### Changed
- **C NIF Safety & Error Handling (`c_src/mandarin_pitch_nif.c`)**: Replaced unaligned `const float*` binary pointer casts with alignment-safe byte-offset `memcpy`, added `new_fvec` allocation checks, and unified return shapes (`{:ok, frames}` / `{:error, reason}`) across `extract_pitch_nif/7` and `extract_pitch_file_nif/7`.
- **Tone Analysis & Median Calculation (`lib/mandarin_pitch.ex`)**: Computed true statistical medians for even-length pitch lists, improved Tone 3 interior dip detection when minimum semitone values repeat, and deduplicated voiced frame filtering.
- **Build & Test Suite (`Makefile`, `test/mandarin_pitch_test.exs`)**: Added `-DNDEBUG` to `aubio` compilation flags and expanded ExUnit tests to cover even-length medians, Tone 2/4 classification, silent PCM buffers, missing files, and invalid pitch methods.
- **Documentation & Packaging (`README.md`, `mix.exs`)**: Documented precompiled NIF targets and `AUBIO_BUILD=1` source builds, added `CHANGELOG.md` to Hex package files and HexDocs extras, and aligned Elixir requirement to `~> 1.18`.
