defmodule Nex.ConfigTest do
  use ExUnit.Case, async: false

  alias Nex.Config

  setup do
    keys = [
      :app_module,
      :src_path,
      :env,
      :priv_dir,
      :plugs,
      :rate_limit,
      :error_page_module,
      :state_node
    ]

    original = Map.new(keys, &{&1, Application.fetch_env(:nex_core, &1)})

    on_exit(fn ->
      Enum.each(original, fn
        {key, :error} -> Application.delete_env(:nex_core, key)
        {key, {:ok, value}} -> Application.put_env(:nex_core, key, value)
      end)
    end)

    :ok
  end

  describe "configure/1" do
    test "validates state node before applying any options" do
      Config.configure(state_node: nil, plugs: [])
      assert Config.state_node() == nil

      for invalid <- [true, "state@host", :host, :nonode@nohost] do
        assert_raise ArgumentError, ~r/state_node/, fn ->
          Config.configure(plugs: [ExampleApp.Auth], state_node: invalid)
        end

        assert Config.plugs() == []
      end

      Config.configure(state_node: :state@host)
      assert Config.state_node() == :state@host
    end

    test "sets every supported option and preserves options not supplied" do
      assert :ok =
               Config.configure(
                 app_module: ExampleApp,
                 src_path: "custom_src",
                 priv_dir: "custom_priv",
                 env: :dev,
                 plugs: [ExampleApp.Auth],
                 rate_limit: [max: 42],
                 error_page_module: ExampleApp.ErrorPage
               )

      assert Config.app_module() == "ExampleApp"
      assert Config.src_path() == "custom_src"
      assert Config.priv_dir() == "custom_priv"
      assert Config.dev?()
      assert Config.plugs() == [ExampleApp.Auth]
      assert Config.rate_limit() == [max: 42]
      assert Config.error_page_module() == ExampleApp.ErrorPage

      assert :ok = Config.configure(plugs: [])
      assert Config.plugs() == []
      assert Config.rate_limit() == [max: 42]
    end

    test "rejects unknown options without applying any changes" do
      Config.configure(plugs: [])

      assert_raise ArgumentError, ~r/unknown Nex configuration keys: \[:plug\]/, fn ->
        Config.configure(plugs: [ExampleApp.Auth], plug: ExampleApp.Other)
      end

      assert Config.plugs() == []
    end

    test "rejects arguments that are not keyword lists" do
      assert_raise ArgumentError, ~r/expected Nex options as a keyword list/, fn ->
        Config.configure([:plugs])
      end
    end
  end

  test "optional settings have empty defaults" do
    Enum.each([:priv_dir, :plugs, :rate_limit], &Application.delete_env(:nex_core, &1))

    assert Config.priv_dir() == nil
    assert Config.plugs() == []
    assert Config.rate_limit() == []
  end

  describe "app_module/0" do
    test "returns normalized module name from string config" do
      Application.put_env(:nex_core, :app_module, "MyApp")
      assert Config.app_module() == "MyApp"
    end

    test "returns normalized module name from atom config" do
      Application.put_env(:nex_core, :app_module, MyAppTest)
      assert Config.app_module() == "MyAppTest"
    end

    test "falls back to \"MyApp\" when unset" do
      Application.delete_env(:nex_core, :app_module)
      assert Config.app_module() == "MyApp"
    end
  end

  describe "src_path/0" do
    test "returns configured src path" do
      Application.put_env(:nex_core, :src_path, "custom_src")
      assert Config.src_path() == "custom_src"
    end

    test "defaults to \"src\" when unset" do
      Application.delete_env(:nex_core, :src_path)
      assert Config.src_path() == "src"
    end
  end

  describe "dev?/0" do
    test "returns true when env is :dev" do
      Application.put_env(:nex_core, :env, :dev)
      assert Config.dev?() == true
    end

    test "returns false when env is :test or :prod" do
      Application.put_env(:nex_core, :env, :test)
      assert Config.dev?() == false

      Application.put_env(:nex_core, :env, :prod)
      assert Config.dev?() == false
    end

    test "defaults to false (prod)" do
      Application.delete_env(:nex_core, :env)
      assert Config.dev?() == false
    end
  end

  describe "error_page_module/0" do
    test "returns configured module" do
      Application.put_env(:nex_core, :error_page_module, MyErrorModule)
      assert Config.error_page_module() == MyErrorModule
    end

    test "returns nil when unset" do
      Application.delete_env(:nex_core, :error_page_module)
      assert Config.error_page_module() == nil
    end
  end
end
