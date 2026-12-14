defmodule Chat.Rooms do
  @moduledoc "Single-node history and nickname reservations keyed by the signed LiveView ID."
  use GenServer

  @rooms ~w(general random)
  @grace_ms 60_000

  def start_link(_), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)
  def names, do: @rooms
  def resume(id), do: GenServer.call(__MODULE__, {:resume, id})
  def join(id, name), do: GenServer.call(__MODULE__, {:join, id, name})
  def switch(room), do: GenServer.call(__MODULE__, {:switch, room})
  def post(text), do: GenServer.call(__MODULE__, {:post, text})
  def history(room), do: GenServer.call(__MODULE__, {:history, room})

  @impl true
  def init(_), do: {:ok, %{sessions: %{}, messages: Map.new(@rooms, &{&1, []})}}

  @impl true
  def handle_call({:resume, id}, {pid, _}, state) do
    case state.sessions[id] do
      %{pid: nil} = session -> attach(state, id, session, pid)
      _ -> {:reply, nil, state}
    end
  end

  def handle_call({:join, id, name}, {pid, _}, state) do
    taken =
      Enum.any?(state.sessions, fn {_, user} ->
        String.downcase(user.name) == String.downcase(name)
      end)

    cond do
      not Regex.match?(~r/\A[\p{L}\p{N}_-]{1,24}\z/u, name) ->
        {:reply, {:error, "Use 1–24 letters, numbers, hyphens or underscores."}, state}

      taken or Map.has_key?(state.sessions, id) ->
        {:reply, {:error, "That nickname is taken."}, state}

      true ->
        attach(state, id, %{room: hd(@rooms), name: name}, pid)
    end
  end

  def handle_call({:switch, room}, {pid, _}, state) when room in @rooms do
    {id, session} = owner(state, pid)
    {:reply, :ok, put_in(state.sessions[id], %{session | room: room})}
  end

  def handle_call({:post, text}, {pid, _}, state) do
    {_, %{name: name, room: room}} = owner(state, pid)

    item = %{
      id: System.unique_integer([:positive]),
      name: name,
      text: text,
      time: Calendar.strftime(DateTime.utc_now(), "%H:%M")
    }

    messages = Enum.take([item | state.messages[room]], 50)
    Phoenix.PubSub.broadcast(Chat.PubSub, room, {:message, room, item})
    {:reply, :ok, put_in(state.messages[room], messages)}
  end

  def handle_call({:history, room}, _, state), do: {:reply, state.messages[room], state}

  @impl true
  def handle_info({:DOWN, ref, :process, pid, _}, state) do
    {id, user} = owner(state, pid)
    Process.send_after(self(), {:expire, id, ref}, @grace_ms)
    {:noreply, put_in(state.sessions[id], %{user | pid: nil})}
  end

  def handle_info({:expire, id, ref}, state) do
    case state.sessions[id] do
      %{ref: ^ref, pid: nil} -> {:noreply, update_in(state.sessions, &Map.delete(&1, id))}
      _ -> {:noreply, state}
    end
  end

  defp owner(state, pid), do: Enum.find(state.sessions, fn {_, user} -> user.pid == pid end)

  defp attach(state, id, session, pid) do
    user = Map.merge(session, %{pid: pid, ref: Process.monitor(pid)})
    {:reply, {:ok, user.name, user.room}, put_in(state.sessions[id], user)}
  end
end
