defmodule Nex.Middleware do
  @moduledoc "Plug pipeline middleware support for Nex applications."
  @doc "Runs all configured plugs against the conn in order. Returns the (possibly halted) conn."
  def run(%Plug.Conn{halted: true} = conn), do: conn

  def run(conn), do: run_plugs(conn, initialized_plugs(Nex.Config.plugs()))
  defp initialized_plugs(plugs) do
    key = {__MODULE__, :initialized_plugs}
    case :persistent_term.get(key, {[], []}) do
      {^plugs, initialized} ->
        initialized
      _ ->
        initialized =
          Enum.map(plugs, fn
            {plug, opts} -> init_plug(plug, opts)
            plug -> init_plug(plug, [])
          end)
        :persistent_term.put(key, {plugs, initialized})
        initialized
    end
  end
  defp init_plug(plug, opts), do: {plug, plug.init(opts)}
  defp run_plugs(conn, []), do: conn
  defp run_plugs(%Plug.Conn{halted: true} = conn, _plugs), do: conn
  defp run_plugs(conn, [{plug, opts} | rest]), do: conn |> plug.call(opts) |> run_plugs(rest)
end
