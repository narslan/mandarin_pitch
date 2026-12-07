# MandarinPitch

Elixir NIF bindings built for vocal pitch extraction and Mandarin tone contour visualization( It is a separate Phoenix project) .

## Features

- **Audio File Analysis:** Extract pitch contours from `.mp3` files and from raw PCM Buffers(Browser/ Web Audio). 

- **Speaker-Independent Normalization:** Includes helpers to filter unvoiced frames and convert raw contours into relative semitone curves for comparing Mandarin tones across different vocal ranges.


## Installation

Add `mandarin_pitch` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:mandarin_pitch, "~> 0.1"}
  ]
end
```

## Usage

### 1. Extracting Pitch from an Audio File

`extract_pitch_from_file/2` reads an audio file from disk, filters out silence and unvoiced consonant noise outside the human vocal range (`70 Hz – 500 Hz`), and returns `{timestamp_sec, pitch_hz}` tuples:

```elixir
{:ok, points} = MandarinPitch.extract_pitch_from_file("shui.mp3")
#=> {:ok, [{0.4876, 246.23}, {0.5108, 238.33}, {0.5341, 226.32}, ...]}
```

Override analysis parameters as needed:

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
points = MandarinPitch.extract_pitch(pcm_f32_binary, sample_rate: 16_000)
```
## Credits
Test file: shui.mp3 
Thanks to Yue Tan, CC-by-sa [audio-cmn](https://github.com/hugolpz/audio-cmn) 

## License

MIT
