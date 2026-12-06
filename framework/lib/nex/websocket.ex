defmodule Nex.WebSocket do
  @moduledoc "User-level WebSocket support for Nex applications."
  @doc false
  defmacro __using__(_opts) do
    quote do
      @behaviour Nex.WebSocket.Handler
      def handle_connect(state), do: {:ok, state}
      def handle_disconnect(state), do: {:ok, state}
      def initial_state(_req), do: %{}
      defoverridable handle_connect: 1, handle_disconnect: 1, initial_state: 1
    end
  end
  @doc "Broadcasts a message to all subscribers on the given topic."
  def broadcast(topic, message) do
    Phoenix.PubSub.broadcast(Nex.PubSub, "ws:#{topic}", {:ws_broadcast, message})
  end

  @doc "Subscribes the current WebSocket process to a topic. Call from within `handle_connect/1`."
  def subscribe(topic), do: Phoenix.PubSub.subscribe(Nex.PubSub, "ws:#{topic}")
end

defmodule Nex.WebSocket.Handler do
  @moduledoc false

  @callback handle_connect(state :: map()) :: {:ok, map()}
  @callback handle_message(message :: String.t(), state :: map()) ::
              {:reply, String.t(), map()} | {:ok, map()} | {:stop, term(), map()}
  @callback handle_disconnect(state :: map()) :: {:ok, map()}
  @callback initial_state(req :: map()) :: map()
end

defmodule Nex.WebSocket.Adapter do
  @moduledoc false

  @behaviour WebSock
  @impl WebSock
  def init({handler_module, initial_state}) do
    case handler_module.handle_connect(initial_state) do
      {:ok, state} -> {:ok, {handler_module, state}}
      other -> other
    end
  end
  @impl WebSock
  def handle_in({text, [opcode: :text]}, {handler_module, state}) do
    case handler_module.handle_message(text, state) do
      {:reply, reply, next} -> {:reply, :ok, {:text, reply}, {handler_module, next}}
      {:ok, next} -> {:ok, {handler_module, next}}
      {:stop, reason, next} -> {:stop, reason, {handler_module, next}}
    end
  end

  def handle_in({_data, _opts}, state), do: {:ok, state}
  @impl WebSock
  def handle_info({:ws_broadcast, message}, {handler_module, state}) do
    {:reply, :ok, {:text, message}, {handler_module, state}}
  end

  def handle_info(_msg, state), do: {:ok, state}
  @impl WebSock
  def terminate(_reason, {handler_module, state}) do
    handler_module.handle_disconnect(state)
    :ok
  end
end
