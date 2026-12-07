defmodule MandarinPitch do
  @moduledoc """
  Elixir bindings for aubio pitch detection and Mandarin tone analysis.
  """

  @default_opts [
    sample_rate: 16_000,
    win_size: 1024,
    hop_size: 256,
    method: "yinfft",
    tolerance: 0.4,
    silence_db: -45.0,
    min_hz: 70.0,
    max_hz: 500.0,
    raw: false
  ]

  @doc """
  Extracts pitch from a raw 32-bit float PCM binary (e.g. from browser AudioContext).
  Returns `{:ok, [{timestamp_sec, pitch_hz}, ...]}` with unvoiced noise filtered,
  or the raw `[{timestamp_sec, pitch_hz, confidence}, ...]` if `raw: true`.
  """
  def extract_pitch(pcm_f32_binary, opts \\ []) when is_binary(pcm_f32_binary) do
    opts = Keyword.merge(@default_opts, opts)

    try do
      frames =
        MandarinPitch.NIF.extract_pitch_nif(
          pcm_f32_binary,
          opts[:sample_rate],
          opts[:win_size],
          opts[:hop_size],
          String.to_charlist(opts[:method]),
          opts[:tolerance] / 1,
          opts[:silence_db] / 1
        )

      if opts[:raw] do
        {:ok, frames}
      else
        voiced =
          frames
          |> Enum.filter(fn {_t, hz, _conf} -> hz >= opts[:min_hz] and hz <= opts[:max_hz] end)
          |> Enum.map(fn {t, hz, _conf} -> {t, hz} end)

        {:ok, voiced}
      end
    rescue
      e -> {:error, Exception.message(e)}
    end
  end

  @doc """
  Extracts pitch directly from an audio file (.mp3, .wav, .flac, .ogg).
  Returns `{:ok, [{timestamp_sec, pitch_hz}, ...]}`.
  """
  def extract_pitch_from_file(path, opts \\ []) when is_binary(path) do
    opts =
      @default_opts
      |> Keyword.merge(sample_rate: 0, win_size: 2048, hop_size: 512)
      |> Keyword.merge(opts)

    with {:ok, frames} <-
           MandarinPitch.NIF.extract_pitch_file_nif(
             String.to_charlist(Path.expand(path)),
             opts[:sample_rate],
             opts[:win_size],
             opts[:hop_size],
             String.to_charlist(opts[:method]),
             opts[:tolerance] / 1,
             opts[:silence_db] / 1
           ) do
      if opts[:raw] do
        {:ok, frames}
      else
        voiced =
          frames
          |> Enum.filter(fn {_t, hz, _conf} -> hz >= opts[:min_hz] and hz <= opts[:max_hz] end)
          |> Enum.map(fn {t, hz, _conf} -> {t, hz} end)

        {:ok, voiced}
      end
    end
  end

  @doc """
  Converts pitch points in Hertz to semitones relative to median pitch:
  `semitones = 12 * log2(hz / median_hz)`.
  Timestamps are normalized so the first voiced frame starts at 0.0s.
  """
  def to_semitones({:ok, points}), do: to_semitones(points)
  def to_semitones([]), do: []

  def to_semitones(points) when is_list(points) do
    normalized_points =
      Enum.map(points, fn
        {t, hz, _conf} -> {t * 1.0, hz * 1.0}
        {t, hz} -> {t * 1.0, hz * 1.0}
      end)
      |> Enum.filter(fn {_t, hz} -> hz > 0.0 end)

    case normalized_points do
      [] ->
        []

      pts ->
        hz_values = Enum.map(pts, &elem(&1, 1)) |> Enum.sort()
        median_hz = Enum.at(hz_values, div(length(hz_values), 2))
        start_t = elem(hd(pts), 0)

        if median_hz > 0.0 do
          Enum.map(pts, fn {t, hz} ->
            semitones = 12.0 * :math.log2(hz / median_hz)
            {Float.round(t - start_t, 4), Float.round(semitones, 2)}
          end)
        else
          []
        end
    end
  end

  @doc """
  Computes comprehensive pitch analysis metrics and classifies the closest Mandarin tone.
  """
  def analyze_pitch(points_or_semitones)

  def analyze_pitch({:ok, points}), do: analyze_pitch(points)

  def analyze_pitch(points) when is_list(points) do
    semitones =
      case points do
        [{_t, _hz} | _] ->
          hz_values = Enum.map(points, &elem(&1, 1))
          if Enum.any?(hz_values, &(&1 > 40.0)), do: to_semitones(points), else: points

        _ ->
          to_semitones(points)
      end

    hz_values =
      points
      |> Enum.map(fn
        {_t, hz, _c} -> hz
        {_t, hz} -> hz
      end)
      |> Enum.filter(&(&1 > 40.0))

    case semitones do
      [] ->
        %{
          duration_sec: 0.0,
          points_count: 0,
          min_hz: 0.0,
          max_hz: 0.0,
          median_hz: 0.0,
          mean_hz: 0.0,
          semitone_range: 0.0,
          semitones: [],
          detected_tone: :unclear,
          tone_name: "Unvoiced / Silent",
          tone_description: "No voiced vocal pitch detected."
        }

      st_list ->
        times = Enum.map(st_list, &elem(&1, 0))
        s_vals = Enum.map(st_list, &elem(&1, 1))

        duration_sec = Float.round(Enum.max(times) - Enum.min(times), 3)
        s_min = Enum.min(s_vals)
        s_max = Enum.max(s_vals)
        s_range = Float.round(s_max - s_min, 2)

        sorted_hz = Enum.sort(hz_values)
        len_hz = length(sorted_hz)

        min_hz = if len_hz > 0, do: Float.round(hd(sorted_hz), 1), else: 0.0
        max_hz = if len_hz > 0, do: Float.round(List.last(sorted_hz), 1), else: 0.0
        median_hz = if len_hz > 0, do: Float.round(Enum.at(sorted_hz, div(len_hz, 2)), 1), else: 0.0
        mean_hz = if len_hz > 0, do: Float.round(Enum.sum(sorted_hz) / len_hz, 1), else: 0.0

        {tone_num, tone_name, tone_desc} = classify_mandarin_tone(s_vals)

        %{
          duration_sec: duration_sec,
          points_count: length(st_list),
          min_hz: min_hz,
          max_hz: max_hz,
          median_hz: median_hz,
          mean_hz: mean_hz,
          semitone_range: s_range,
          semitones: st_list,
          detected_tone: tone_num,
          tone_name: tone_name,
          tone_description: tone_desc
        }
    end
  end

  @doc """
  Returns idealized reference semitone curves for standard Mandarin tones (Chao 5-level scale).
  """
  def reference_tones do
    %{
      1 => reference_tone(1),
      2 => reference_tone(2),
      3 => reference_tone(3),
      4 => reference_tone(4)
    }
  end

  @doc """
  Returns normalized {time_ratio, semitones} points for a given tone (1, 2, 3, or 4).
  """
  def reference_tone(1) do
    for i <- 0..20 do
      t = Float.round(i / 20.0, 2)
      {t, 3.5}
    end
  end

  def reference_tone(2) do
    for i <- 0..20 do
      t = i / 20.0
      s = -0.5 + 4.3 * :math.pow(t, 1.2)
      {Float.round(t, 2), Float.round(s, 2)}
    end
  end

  def reference_tone(3) do
    for i <- 0..20 do
      t = i / 20.0
      s =
        if t <= 0.55 do
          -0.5 - 3.3 * :math.sin(t / 0.55 * (:math.pi() / 2))
        else
          progress = (t - 0.55) / 0.45
          -3.8 + 5.0 * progress
        end

      {Float.round(t, 2), Float.round(s, 2)}
    end
  end

  def reference_tone(4) do
    for i <- 0..20 do
      t = i / 20.0
      s = 4.2 - 8.7 * :math.pow(t, 0.9)
      {Float.round(t, 2), Float.round(s, 2)}
    end
  end

  defp classify_mandarin_tone(s_vals) when length(s_vals) < 4 do
    {:unclear, "Too Short", "Utterance is too brief for reliable tone detection."}
  end

  defp classify_mandarin_tone(s_vals) do
    n = length(s_vals)
    segment_size = max(div(n, 4), 1)

    s_start = Enum.take(s_vals, segment_size) |> avg()
    s_end = Enum.take(Enum.reverse(s_vals), segment_size) |> avg()
    s_min = Enum.min(s_vals)
    s_max = Enum.max(s_vals)
    range = s_max - s_min
    delta = s_end - s_start

    min_idx = Enum.find_index(s_vals, &(&1 == s_min))
    is_dipping =
      min_idx > div(n, 6) and min_idx < div(5 * n, 6) and
        (s_start - s_min > 1.2) and (s_end - s_min > 0.8)

    cond do
      is_dipping ->
        {3, "Tone 3 (上声 • Dipping)", "Dips low before rising up (214)."}

      delta < -2.2 and s_start > s_end ->
        {4, "Tone 4 (去声 • Falling)", "Starts high and drops sharply (51)."}

      delta > 1.8 and s_end > s_start ->
        {2, "Tone 2 (阳平 • Rising)", "Starts mid-range and rises steadily to high (35)."}

      range < 2.8 and abs(delta) < 1.6 ->
        {1, "Tone 1 (阴平 • High Level)", "High and stable pitch contour (55)."}

      delta < -1.5 ->
        {4, "Tone 4 (去声 • Falling)", "Overall falling pitch trajectory."}

      delta > 1.2 ->
        {2, "Tone 2 (阳平 • Rising)", "Overall rising pitch trajectory."}

      true ->
        {:unclear, "Unclear Tone", "Pitch variation is borderline or ambiguous."}
    end
  end

  defp avg([]), do: 0.0
  defp avg(list), do: Enum.sum(list) / length(list)
end
