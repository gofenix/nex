defmodule Nex.BuildTest do
  use ExUnit.Case, async: true

  @tag :tmp_dir
  test "a reproducible manifest loads without source and failed builds remove it", %{tmp_dir: dir} do
    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Fixture.MixProject do
      use Mix.Project
      def project, do: [app: :fixture, prune_code_paths: false, version: "0.1.0", elixirc_paths: ["src"]]
    end
    """)

    for path <- ["priv", "src/pages", "src/api"], do: File.mkdir_p!(Path.join(dir, path))
    page = Path.join(dir, "src/pages/[id].ex")

    File.write!(page, """
    defmodule Fixture.Pages.Id do
      def render(_assigns), do: "ok"
    end
    """)

    File.write!(Path.join(dir, "src/api/status.ex"), """
    defmodule Fixture.Api.Status do
      def get(_req), do: :ok
    end
    """)

    ebin = "_build/prod/lib/fixture/ebin"
    beam = Path.join([dir, ebin, "#{Nex.RouteManifest.module_name(Fixture)}.beam"])
    build = ["-S", "mix", "nex.build"]
    assert {_, 0} = run_elixir(dir, build)
    first = File.read!(beam)

    assert {:ok, [{:application, :fixture, properties}]} =
             :file.consult(Path.join([dir, ebin, "fixture.app"]))

    assert Nex.RouteManifest.module_name(Fixture) in properties[:modules]

    assert {_, 0} = run_elixir(dir, build)
    assert File.read!(beam) == first
    assert File.ls!(Path.join(dir, "priv")) == []

    File.rename!(Path.join(dir, "src"), Path.join(dir, "hidden"))

    script = ~S"""
    Nex.Config.configure(app_module: "Fixture", env: :prod)
    {:ok, page, %{"id" => "42"}} = Nex.RouteDiscovery.resolve(:pages, ["42"])
    {:ok, api, %{}} = Nex.RouteDiscovery.resolve(:api, ["status"])
    nil = Nex.RouteManifest.routes("Other", :pages)
    [%{module: ^page, pattern: [{:dynamic, "id"}]}] = Nex.RouteManifest.routes("Fixture", :pages)
    [%{module: ^api}] = Nex.RouteManifest.routes(Fixture, :api)
    "ok" = page.render(%{})
    :ok = api.get(%{})
    """

    assert {_, 0} = run_elixir(dir, ["-pa", ebin, "-e", script])

    File.rename!(Path.join(dir, "hidden"), Path.join(dir, "src"))
    File.write!(page, "defmodule Fixture.Pages.Wrong do\nend")
    assert {output, 1} = run_elixir(dir, build)
    assert output =~ "Expected module Fixture.Pages.Id"
    refute File.exists?(beam)
  end

  defp run_elixir(dir, args) do
    System.cmd("elixir", args,
      cd: dir,
      stderr_to_stdout: true,
      env: [{"MIX_ENV", nil}, {"ERL_FLAGS", ~s(+S 2:2 -pa "#{Mix.Project.compile_path()}")}]
    )
  end
end
