defmodule Nex.MixProject do
  use Mix.Project

  def project do
    [
      app: :nex_core,
      version: "0.5.1",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      # Only applications opting into replicated state include Mnesia in their release.
      elixirc_options: [no_warn_undefined: [:mnesia]],
      description: "A minimalist Elixir web framework powered by Phoenix LiveView",
      package: package(),
      docs: [main: "readme", extras: ["README.md"]],
      test_ignore_filters: [~r{\Atest/fixtures/}, ~r{_helper\.exs\z}],
      test_coverage: [summary: [threshold: 0]]
    ]
  end

  def application do
    [mod: {Nex.Application, []}, extra_applications: [:logger, :plug, :eex]]
  end

  defp deps do
    [
      {:bandit, "~> 1.9"},
      {:plug, "~> 1.19"},
      {:phoenix, "~> 1.7"},
      {:phoenix_html, "~> 4.3"},
      {:phoenix_live_view, "~> 1.1.0"},
      {:jason, "~> 1.4"},
      {:dotenvy, "~> 0.9"},
      {:file_system, "~> 1.0"},
      {:mint, "~> 1.7", only: :test},
      {:websockex, "~> 0.5.1", only: :test},
      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      maintainers: ["fenix"],
      licenses: ["MIT"],
      links: %{"GitHub" => "https://github.com/gofenix/nex"},
      files: ~w(lib mix.exs LICENSE README.md CHANGELOG.md VERSION)
    ]
  end
end
