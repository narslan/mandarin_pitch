defmodule MandarinPitchTest do
  use ExUnit.Case, async: true

  test "extracts pitch from PCM float32 binary" do
    sample_rate = 16_000
    freq = 220.0

    pcm =
      for i <- 0..(sample_rate - 1), into: <<>> do
        sample = :math.sin(2 * :math.pi() * freq * i / sample_rate)
        <<sample::float-32-little>>
      end

    assert {:ok, points} = MandarinPitch.extract_pitch(pcm, sample_rate: sample_rate)
    assert length(points) > 0
    {_t, hz} = hd(points)
    assert abs(hz - 220.0) < 10.0
  end

  test "converts pitch to semitones" do
    points = [{0.0, 200.0}, {0.05, 200.0}, {0.1, 400.0}]
    semitones = MandarinPitch.to_semitones(points)
    assert length(semitones) == 3
    # 400 Hz relative to 200 Hz median is +12 semitones
    assert {_t, 12.0} = List.last(semitones)
  end

  test "analyzes pitch and detects tone" do
    shui3_path = Path.expand("../shui.mp3", __DIR__)
    assert File.exists?(shui3_path)

    {:ok, pts} = MandarinPitch.extract_pitch_from_file(shui3_path)
    analysis = MandarinPitch.analyze_pitch(pts)
    assert analysis.detected_tone == 3
    assert analysis.duration_sec > 0.2
    assert analysis.median_hz > 100.0
  end

  test "filename with han character" do
    yi_path = Path.expand("../cmn-一.mp3", __DIR__)
    assert File.exists?(yi_path)

    {:ok, pts} = MandarinPitch.extract_pitch_from_file(yi_path)
    analysis = MandarinPitch.analyze_pitch(pts)
    assert analysis.detected_tone == 1
    assert analysis.duration_sec > 0.2
    assert analysis.median_hz > 100.0
  end

  test "generates reference tones" do
    refs = MandarinPitch.reference_tones()
    assert Map.has_key?(refs, 1)
    assert Map.has_key?(refs, 2)
    assert Map.has_key?(refs, 3)
    assert Map.has_key?(refs, 4)
  end
end
