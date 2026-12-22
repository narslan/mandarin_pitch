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
  or `{:ok, [{timestamp_sec, pitch_hz, confidence}, ...]}` if `raw: true`.
  """
  @spec extract_pitch(binary(), keyword()) :: {:ok, [tuple()]} | {:error, term()}
  def extract_pitch(pcm_f32_binary, opts \\ []) when is_binary(pcm_f32_binary) do
    opts = Keyword.merge(@default_opts, opts)

    with {:ok, frames} <-
           MandarinPitch.NIF.extract_pitch_nif(
             pcm_f32_binary,
             opts[:sample_rate],
             opts[:win_size],
             opts[:hop_size],
             String.to_charlist(opts[:method]),
             opts[:tolerance] / 1,
             opts[:silence_db] / 1
           ) do
      {:ok, format_frames(frames, opts)}
    end
  end

  @doc """
  Extracts pitch directly from an `.mp3` audio file.
  Returns `{:ok, [{timestamp_sec, pitch_hz}, ...]}`.
  """
  @spec extract_pitch_from_file(String.t(), keyword()) :: {:ok, [tuple()]} | {:error, term()}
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
      {:ok, format_frames(frames, opts)}
    end
  end

  defp format_frames(frames, opts) do
    if opts[:raw] do
      frames
    else
      min_hz = opts[:min_hz]
      max_hz = opts[:max_hz]

      frames
      |> Enum.filter(fn {_t, hz, _conf} -> hz >= min_hz and hz <= max_hz end)
      |> Enum.map(fn {t, hz, _conf} -> {t, hz} end)
    end
  end

  @doc """
  Converts pitch points in Hertz to semitones relative to median pitch:
  `semitones = 12 * log2(hz / median_hz)`.
  Timestamps are normalized so the first voiced frame starts at `0.0s`.
  """
  def to_semitones({:ok, points}), do: to_semitones(points)
  def to_semitones([]), do: []

  def to_semitones(points) when is_list(points) do
    normalized_points =
      points
      |> Enum.map(fn
        {t, hz, _conf} -> {t * 1.0, hz * 1.0}
        {t, hz} -> {t * 1.0, hz * 1.0}
      end)
      |> Enum.filter(fn {_t, hz} -> hz > 0.0 end)

    case normalized_points do
      [] ->
        []

      pts ->
        median_hz = pts |> Enum.map(&elem(&1, 1)) |> median()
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
  Accepts `{t, hz}`, `{t, hz, conf}`, or precomputed `{t, semitone}` lists.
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
        median_hz = if len_hz > 0, do: Float.round(median(sorted_hz), 1), else: 0.0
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
  Returns idealized reference semitone curves for standard Mandarin tones.
  """
  @spec reference_tones() :: %{1..4 => [{float(), float()}]}
  def reference_tones do
    %{
      1 => reference_tone(1),
      2 => reference_tone(2),
      3 => reference_tone(3),
      4 => reference_tone(4)
    }
  end

  @doc """
  Returns normalized `{time_ratio, semitones}` points for a given tone (`1`, `2`, `3`, or `4`).
  """
  @spec reference_tone(1..4) :: [{float(), float()}]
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

    low_bound = div(n, 6)
    high_bound = div(5 * n, 6)

    has_interior_dip =
      s_vals
      |> Enum.with_index()
      |> Enum.any?(fn {val, idx} ->
        val == s_min and idx > low_bound and idx < high_bound
      end)

    is_dipping = has_interior_dip and s_start - s_min > 1.2 and s_end - s_min > 0.8

    cond do
      is_dipping ->
        {3, "Tone 3 (上声 • Dipping)", "Dips low before rising up."}

      delta < -2.2 and s_start > s_end ->
        {4, "Tone 4 (去声 • Falling)", "Starts high and drops sharply."}

      delta > 1.8 and s_end > s_start ->
        {2, "Tone 2 (阳平 • Rising)", "Starts mid-range and rises steadily to high."}

      range < 2.8 and abs(delta) < 1.6 ->
        {1, "Tone 1 (阴平 • High Level)", "High and stable pitch contour."}

      delta < -1.5 ->
        {4, "Tone 4 (去声 • Falling)", "Overall falling pitch trajectory."}

      delta > 1.2 ->
        {2, "Tone 2 (阳平 • Rising)", "Overall rising pitch trajectory."}

      true ->
        {:unclear, "Unclear Tone", "Pitch variation is borderline or ambiguous."}
    end
  end

  defp median([]), do: 0.0

  defp median(values) do
    sorted = Enum.sort(values)
    len = length(sorted)
    mid = div(len, 2)

    if rem(len, 2) == 1 do
      Enum.at(sorted, mid) * 1.0
    else
      (Enum.at(sorted, mid - 1) + Enum.at(sorted, mid)) / 2.0
    end
  end

  defp avg([]), do: 0.0
  defp avg(list), do: Enum.sum(list) / length(list)
end
