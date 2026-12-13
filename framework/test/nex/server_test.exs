defmodule Nex.ServerTest do
  use ExUnit.Case, async: false

  alias Mix.Tasks.Nex.Server

  setup do
    host = System.get_env("HOST")
    System.delete_env("HOST")
    on_exit(fn -> if host, do: System.put_env("HOST", host), else: System.delete_env("HOST") end)
  end

  test "Bandit binds to the default, environment or explicit address" do
    assert bound_ip([], :dev) == {127, 0, 0, 1}
    assert bound_ip([], :prod) == {0, 0, 0, 0}
    System.put_env("HOST", "127.0.0.1")
    assert bound_ip([], :prod) == {127, 0, 0, 1}
    assert bound_ip([host: "::1"], :dev) == {0, 0, 0, 0, 0, 0, 0, 1}
    System.put_env("HOST", "0.0.0.0")
    assert bound_ip([host: "localhost"], :prod) == {127, 0, 0, 1}
  end

  test "invalid hosts fail before starting a server" do
    System.put_env("HOST", "999.0.0.1")
    assert_raise Mix.Error, ~r/Invalid host/, fn -> Server.listener_options([], :prod) end

    assert_raise Mix.Error, ~r/Invalid host/, fn ->
      Server.listener_options([host: "bad"], :dev)
    end
  end

  test "application startup errors identify the failed application" do
    assert_raise Mix.Error, ~r/nex_missing_app/, fn ->
      Server.ensure_started!(:nex_missing_app)
    end
  end

  defp bound_ip(opts, env) do
    options = Server.listener_options([port: 0] ++ opts, env)
    listener = start_supervised!({Bandit, options})
    assert {:ok, {ip, port}} = ThousandIsland.listener_info(listener)
    assert port > 0
    ip
  end
end
