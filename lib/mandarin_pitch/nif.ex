defmodule MandarinPitch.NIF do
  @moduledoc false
  @on_load :load_nif

  def load_nif do
    path = :filename.join(:code.priv_dir(:mandarin_pitch), ~c"mandarin_pitch_nif")
    :erlang.load_nif(path, 0)
  end

  def extract_pitch_nif(
        _pcm,
        _sample_rate,
        _win_size,
        _hop_size,
        _method,
        _tolerance,
        _silence_db
      ) do
    :erlang.nif_error(:nif_not_loaded)
  end

  def extract_pitch_file_nif(
        _path,
        _sample_rate,
        _win_size,
        _hop_size,
        _method,
        _tolerance,
        _silence_db
      ) do
    :erlang.nif_error(:nif_not_loaded)
  end

  def extract_pitch_from_file(path, opts \\ []) when is_binary(path) do
    MandarinPitch.NIF.extract_pitch_file_nif(
      String.to_charlist(Path.expand(path)),
      opts[:sample_rate],
      opts[:win_size],
      opts[:hop_size],
      String.to_charlist(opts[:method]),
      opts[:tolerance] / 1,
      opts[:silence_db] / 1
    )
  end
end
