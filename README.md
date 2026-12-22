# MandarinPitch

Elixir NIF bindings built for vocal pitch extraction and Mandarin tone contour analysis.

## Features

- **Audio File & Browser Capture:** Extract pitch contours from `.mp3` files or raw PCM audio buffers from Web Audio.
- **Mandarin Tone Analysis:** Filter silence, normalize pitch across different vocal ranges into semitones, and classify Mandarin tones (`1`–`4`).

## Installation

Add `mandarin_pitch` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:mandarin_pitch, "~> 0.3"}
  ]
end
```

### Precompiled Binaries & Building from Source

`mandarin_pitch` statically compiles `aubio` and `dr_mp3` directly into the NIF, so no system audio libraries are required. Precompiled NIF archives are downloaded automatically for:

- `x86_64-linux-gnu`
- `aarch64-linux-gnu`
- `x86_64-apple-darwin`
- `aarch64-apple-darwin`

To build from source instead (or on another target), set `AUBIO_BUILD=1` before compiling. Source builds require `git`, `make`, and a C compiler (`gcc` or `clang`):

```sh
AUBIO_BUILD=1 mix deps.compile mandarin_pitch
```

## Usage

### 1. Extracting Pitch from an Audio File

`extract_pitch_from_file/2` reads an `.mp3` file from disk, filters out silence and non-vocal noise, and returns `{timestamp_sec, pitch_hz}` tuples:

```elixir
{:ok, points} = MandarinPitch.extract_pitch_from_file("shui.mp3")
#=> {:ok, [{0.4876, 246.23}, {0.5108, 238.33}, {0.5341, 226.32}, ...]}
```

You can optionally tune the analysis parameters:

```elixir
{:ok, points} =
  MandarinPitch.extract_pitch_from_file("shui.mp3",
    method: "yinfft",
    tolerance: 0.4,
    silence_db: -45.0,
    min_hz: 70.0,
    max_hz: 500.0
  )
```

### 2. Analyzing Raw PCM Buffers (Browser / Web Audio)

For live recordings captured from a browser `AudioContext` as 32-bit little-endian floats (`Float32Array`):

```elixir
{:ok, points} = MandarinPitch.extract_pitch(pcm_f32_binary, sample_rate: 16_000)
```

### 3. Classifying Mandarin Tones

Pass extracted `{timestamp_sec, pitch_hz}` points into `analyze_pitch/1` to get normalized semitone contours and tone classification:

```elixir
analysis = MandarinPitch.analyze_pitch(points)
analysis.detected_tone
#=> 3
```

## Related Projects

- [MandarinPitchPhx](https://github.com/narslan/mandarin_pitch_phx) — A Phoenix LiveView application that records microphone audio in the browser and visualizes Mandarin tone contours in real time using `mandarin_pitch` and `blendend`.
- [Fèngmò (凤墨 / 鳳墨)](https://github.com/narslan/fengmo) — A local-first Mandarin dictionary and calligraphy studio built with Elixir, Phoenix LiveView, and `blendend`.

## Credits

- Test audio (`shui.mp3`): Yue Tan, CC BY-SA 4.0 — [audio-cmn](https://github.com/hugolpz/audio-cmn)

## License

MIT
