defmodule Dashboard.MixProject do
  use Mix.Project

  def project do
    [
      app: :dashboard,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: ["src"],
      deps: deps()
    ]
  end

  def application do
    [extra_applications: [:logger, :crypto], mod: {Dashboard.Application, []}]
  end

  defp deps do
    [
      {:nex_core, path: "../../framework"},
      {:nex_examples_test_support, path: "../test_support", only: :test, runtime: false},
      {:nex_base, path: "../../nex_base"},
      {:ecto_sqlite3, "~> 0.17"},
      {:pbkdf2_elixir, "~> 2.3"}
    ]
  end
end
