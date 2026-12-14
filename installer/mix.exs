defmodule NexNew.MixProject do
  use Mix.Project

  def project do
    [
      app: :nex_new,
      version: "0.5.1",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      description: "Nex project generator",
      package: package(),
      docs: [main: "readme", extras: ["README.md"]],
      test_coverage: [summary: [threshold: 0]]
    ]
  end

  def application do
    [extra_applications: [:eex]]
  end

  defp deps do
    [
      {:ex_doc, ">= 0.0.0", only: :dev, runtime: false},
      {:req, "~> 0.5", only: :test, runtime: false}
    ]
  end

  defp package do
    [
      maintainers: ["fenix"],
      licenses: ["MIT"],
      links: %{"GitHub" => "https://github.com/gofenix/nex"},
      files: ~w(lib mix.exs LICENSE README.md VERSION)
    ]
  end
end
