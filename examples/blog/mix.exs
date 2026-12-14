defmodule Blog.MixProject do
  use Mix.Project

  def project do
    [
      app: :blog,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: ["src"],
      deps: [
        {:nex_core, path: "../../framework"},
        {:earmark, "~> 1.4"},
        {:nex_examples_test_support, path: "../test_support", only: :test, runtime: false}
      ]
    ]
  end

  def application, do: [extra_applications: [:logger]]
end
