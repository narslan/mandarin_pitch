defmodule MandarinPitch.MixProject do
  use Mix.Project
  @github_url "https://github.com/narslan/mandarin_pitch/releases/download"
  @version "0.1.0"
  def project do
    [
      app: :mandarin_pitch,
      version: @version,
      elixir: "~> 1.20",
      compilers: [:elixir_make] ++ Mix.compilers(),
      make_targets: ["all", "-s"],
      make_clean: ["clean"],
      make_precompiler: {:nif, CCPrecompiler},
      make_precompiler_url: "#{@github_url}/v#{@version}/@{artefact_filename}",
      make_precompiler_filename: "mandarin_pitch",
      make_force_build: System.get_env("AUBIO_BUILD") in ["1", "true"],
      cc_precompiler: [
        only_listed_targets: true,
        compilers: %{
          {:unix, :linux} => %{
            "x86_64-linux-gnu" => "x86_64-linux-gnu-",
            "aarch64-linux-gnu" => "aarch64-linux-gnu-"
          },
          {:unix, :darwin} => %{
            "x86_64-apple-darwin" => "x86_64-apple-darwin-",
            "aarch64-apple-darwin" => "aarch64-apple-darwin-"
          }
        }
      ],
      deps: deps()
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:elixir_make, "~> 0.10", runtime: false},
      {:cc_precompiler, "~> 0.1", optional: true, runtime: false}
    ]
  end

  defp package do
    [
      files: ~w(lib c_src Makefile mix.exs checksum.exs README.md LICENSE),
      licenses: ["MIT"],
      links: %{"GitHub" => "https://github.com/narslan/mandarin_pitch"}
    ]
  end
end
