defmodule Nex.LiveReloadSocket do
  @moduledoc "WebSocket handler for live reload functionality. Uses Phoenix.PubSub to receive file change notifications."

  @behaviour WebSock
  @impl true
  def init(_opts) do
    Phoenix.PubSub.subscribe(Nex.PubSub, "live_reload")
    {:ok, %{}}
  end
  @impl true
  def handle_in({_msg, _opts}, state), do: {:ok, state}
  @impl true
  def handle_info({:reload, _path}, state), do: {:push, {:text, ~s({"reload":true})}, state}
  def handle_info(_msg, state), do: {:ok, state}
  @impl true
  def terminate(_reason, _state), do: :ok
end
