defmodule Nex.MiddlewareTest do
  use ExUnit.Case, async: false

  defmodule TestPlug do
    import Plug.Conn

    def init(opts), do: opts

    def call(conn, _opts) do
      assign(conn, :test_plug_ran, true)
    end
  end

  defmodule HaltingPlug do
    import Plug.Conn

    def init(opts), do: opts

    def call(conn, _opts) do
      conn
      |> put_resp_header("x-halted", "true")
      |> halt()
    end
  end

  defmodule InitCountingPlug do
    def init(opts) do
      send(self(), {:plug_initialized, opts})
      opts
    end

    def call(conn, opts), do: Plug.Conn.assign(conn, :plug_options, opts)
  end

  setup do
    previous = Application.fetch_env(:nex_core, :plugs)
    Nex.Config.configure(plugs: [])

    on_exit(fn ->
      case previous do
        {:ok, plugs} -> Nex.Config.configure(plugs: plugs)
        :error -> Application.delete_env(:nex_core, :plugs)
      end
    end)

    :ok
  end

  describe "run/1" do
    test "returns conn unchanged when no plugs configured" do
      conn = %Plug.Conn{}
      result = Nex.Middleware.run(conn)

      assert result == conn
    end

    test "runs configured plugs in order" do
      Nex.Config.configure(plugs: [Nex.MiddlewareTest.TestPlug])

      conn = %Plug.Conn{}
      result = Nex.Middleware.run(conn)

      assert result.assigns[:test_plug_ran] == true
    end

    test "runs multiple plugs in order" do
      defmodule SecondPlug do
        import Plug.Conn
        def init(opts), do: opts
        def call(conn, _opts), do: assign(conn, :second_ran, true)
      end

      Nex.Config.configure(plugs: [Nex.MiddlewareTest.TestPlug, SecondPlug])

      conn = %Plug.Conn{}
      result = Nex.Middleware.run(conn)

      assert result.assigns[:test_plug_ran] == true
      assert result.assigns[:second_ran] == true
    end

    test "reuses initialized plug options until configuration changes" do
      Nex.Config.configure(plugs: [{InitCountingPlug, value: 1}])

      assert Nex.Middleware.run(%Plug.Conn{}).assigns.plug_options == [value: 1]
      assert Nex.Middleware.run(%Plug.Conn{}).assigns.plug_options == [value: 1]
      assert_received {:plug_initialized, [value: 1]}
      refute_received {:plug_initialized, [value: 1]}

      Nex.Config.configure(plugs: [{InitCountingPlug, value: 2}])
      assert Nex.Middleware.run(%Plug.Conn{}).assigns.plug_options == [value: 2]
      assert_received {:plug_initialized, [value: 2]}
    end

    test "stops running plugs when one halts" do
      defmodule ThirdPlug do
        import Plug.Conn
        def init(opts), do: opts
        def call(conn, _opts), do: assign(conn, :third_ran, true)
      end

      Nex.Config.configure(
        plugs: [
          Nex.MiddlewareTest.HaltingPlug,
          ThirdPlug
        ]
      )

      conn = %Plug.Conn{}
      result = Nex.Middleware.run(conn)

      assert result.halted == true
      assert result.assigns[:third_ran] != true
    end
  end
end
