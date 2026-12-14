defmodule Notes.MixProject do
  use Mix.Project

  def project do
    [
      app: :notes,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: ["src"],
      deps: [
        {:nex_core, path: "../../framework"},
        {:nex_base, path: "../../nex_base"},
        {:ecto_sqlite3, "~> 0.17"},
        {:nex_examples_test_support, path: "../test_support", only: :test, runtime: false}
      ]
    ]
  end

  def application, do: [mod: {Notes.Application, [env: Mix.env()]}, extra_applications: [:logger]]
end
