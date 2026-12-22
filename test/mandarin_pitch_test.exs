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

  test "converts pitch to semitones using true median" do
    points = [{0.0, 200.0}, {0.05, 200.0}, {0.1, 400.0}]
    semitones = MandarinPitch.to_semitones(points)
    assert length(semitones) == 3
    assert {_t, 12.0} = List.last(semitones)

    # Even-length list median of [100.0, 200.0] is 150.0
    even_points = [{0.0, 100.0}, {0.1, 200.0}]
    assert [{t1, s1}, {t2, s2}] = MandarinPitch.to_semitones(even_points)
    assert t1 == +0.0
    assert t2 == 0.1
    assert_in_delta s1, -7.02, 0.05
    assert_in_delta s2, 4.98, 0.05
  end

  test "detects rising Tone 2 and falling Tone 4 from synthetic contours" do
    rising = for i <- 0..15, do: {i * 0.02, -1.0 + i * 0.35}
    assert %{detected_tone: 2} = MandarinPitch.analyze_pitch(rising)

    falling = for i <- 0..15, do: {i * 0.02, 4.0 - i * 0.5}
    assert %{detected_tone: 4} = MandarinPitch.analyze_pitch(falling)
  end

  test "returns unclear analysis for silent PCM buffer" do
    sample_rate = 16_000
    silent_pcm = :binary.copy(<<0.0::float-32-little>>, sample_rate)

    assert {:ok, []} = MandarinPitch.extract_pitch(silent_pcm, sample_rate: sample_rate)
    assert %{detected_tone: :unclear, points_count: 0} = MandarinPitch.analyze_pitch([])
  end

  test "returns error tuples for missing file or invalid method" do
    assert {:error, :cannot_open_file} =
             MandarinPitch.extract_pitch_from_file("non_existent_audio_file.mp3")

    pcm = :binary.copy(<<0.0::float-32-little>>, 2048)
    assert {:error, :invalid_method} = MandarinPitch.extract_pitch(pcm, method: "unknown_algo")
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
    assert Map.keys(refs) == [1, 2, 3, 4]
    assert length(refs[1]) == 21
  end
end
