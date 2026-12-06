defmodule Nex.SupervisorTest do
  use ExUnit.Case, async: false

  alias Nex.Config

  defmodule TestPlug do
    def init(opts), do: Keyword.fetch!(opts, :value)
    def call(conn, value), do: Plug.Conn.assign(conn, :configured_value, value)
  end

  defmodule ErrorPage do
    def render_error(_conn, status, _message, _error), do: "Custom error #{status}"
  end

  setup do
    Nex.Session.ensure_table()

    for key <- [:plugs, :rate_limit, :error_page_module, :priv_dir] do
      previous = Application.fetch_env(:nex_core, key)

      on_exit(fn ->
        case previous do
          {:ok, value} -> Application.put_env(:nex_core, key, value)
          :error -> Application.delete_env(:nex_core, key)
        end
      end)
    end

    :ok
  end

  describe "Nex.Supervisor" do
    test "module loads correctly" do
      assert Code.ensure_loaded?(Nex.Supervisor)
    end

    test "starts with default options" do
      pid = start_supervised!(Nex.Supervisor)
      assert is_pid(pid)
      assert Supervisor.count_children(pid).supervisors > 0
    end

    test "configures the framework from child options" do
      opts = [
        plugs: [{TestPlug, value: "enabled"}],
        rate_limit: [max: 1, window: 60],
        error_page_module: ErrorPage
      ]

      assert is_pid(start_supervised!({Nex.Supervisor, opts}))
      assert Config.plugs() == opts[:plugs]
      assert Config.rate_limit() == opts[:rate_limit]
      assert Config.error_page_module() == ErrorPage
      assert Nex.Middleware.run(%Plug.Conn{}).assigns.configured_value == "enabled"

      key = make_ref()
      assert :ok = Nex.RateLimit.check(key)
      assert {:error, :rate_limited} = Nex.RateLimit.check(key)

      conn = Plug.Test.conn(:get, "/missing")

      assert Nex.Handler.Errors.send_error_page(conn, 404, "Not Found", nil).resp_body ==
               "Custom error 404"
    end

    test "serves static assets from the configured private directory" do
      dir = Path.join(System.tmp_dir!(), "nex_priv_#{System.unique_integer([:positive])}")
      File.mkdir_p!(Path.join(dir, "static"))
      on_exit(fn -> File.rm_rf!(dir) end)
      File.write!(Path.join(dir, "static/asset.txt"), "configured asset")
      start_supervised!({Nex.Supervisor, priv_dir: dir})

      conn = Plug.Test.conn(:get, "/static/asset.txt")
      result = Nex.Handler.Dispatch.route(conn, "GET", ["static", "asset.txt"])
      assert result.status == 200
      assert result.resp_body == "configured asset"
    end
  end
end
