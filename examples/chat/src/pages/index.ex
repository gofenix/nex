defmodule Chat.Pages.Index do
  use Nex.Page
  alias Chat.{Presence, Rooms}
  alias Phoenix.PubSub

  @impl true
  def mount(_params, _session, socket) do
    state = %{
      title: "Chat",
      name: nil,
      room: nil,
      rooms: Rooms.names(),
      error: nil,
      session_id: socket.id
    }

    state =
      case connected?(socket) && Rooms.resume(socket.id) do
        {:ok, name, room} -> Map.merge(state, enter(name, room))
        _ -> state
      end

    {:ok, assign(socket, state)}
  end

  def render() do
    ~H"""
    <main class="chat">
      <form :if={!@name} class="join card" phx-submit="join">
        <h1>Join chat</h1>
        <label for="nickname">Nickname</label>
        <input id="nickname" name="name" maxlength="24" required autocomplete="nickname" />
        <p :if={@error} role="alert">{@error}</p>
        <button class="primary">Join</button>
      </form>
      <section :if={@name} class="workspace">
        <aside>
          <h2>Rooms</h2>
          <nav aria-label="Rooms">
            <button :for={room <- @rooms} phx-click="switch" phx-value-room={room}
              aria-pressed={to_string(@room == room)}># {room}</button>
          </nav>
          <h2>Online · {length(@online)}</h2>
          <ul><li :for={name <- @online}>{name}{if name == @name, do: " (you)"}</li></ul>
        </aside>
        <section class="room">
          <h1># {@room}</h1>
          <div class="messages" role="log" aria-label="Messages">
            <p class="muted" :if={@messages == []}>No messages yet.</p>
            <article :for={message <- @messages} :key={message.id} id={"message-#{message.id}"}>
              <strong>{message.name}</strong> <time class="muted">{message.time} UTC</time>
              <p>{message.text}</p>
            </article>
          </div>
          <p class="typing muted" aria-live="polite">{typing_label(@typing)}</p>
          <form id={"composer-#{@room}-#{@sent}"} phx-submit="post" phx-change="typing" phx-update="ignore">
            <input name="text" aria-label="Message" placeholder={"Message ##{@room}"} maxlength="1000" required />
            <button class="primary">Send</button>
          </form>
        </section>
      </section>
      <p class="disconnected" role="status">Reconnecting…</p>
    </main>
    """
  end

  def join(%{"name" => name}, %{name: nil} = state) when is_binary(name) do
    case Rooms.join(state.session_id, String.trim(name)) do
      {:ok, name, room} -> enter(name, room)
      {:error, error} -> %{error: error}
    end
  end

  def join(_, _), do: %{}

  def switch(%{"room" => room}, %{name: name} = state) when is_binary(name) do
    if room in state.rooms and room != state.room do
      Presence.untrack(self(), state.room, name)
      PubSub.unsubscribe(Chat.PubSub, state.room)
      Rooms.switch(room)
      enter(name, room)
    else
      %{}
    end
  end

  def switch(_, _), do: %{}

  def post(%{"text" => text}, %{name: name} = state) when is_binary(name) and is_binary(text) do
    text = String.trim(text)

    if String.length(text) in 1..1000 do
      Rooms.post(text)
      Map.put(indicate(state, false), :sent, state.sent + 1)
    else
      %{}
    end
  end

  def post(_, _), do: %{}

  def typing(%{"text" => text}, %{name: name} = state) when is_binary(name) and is_binary(text),
    do: indicate(state, String.trim(text) != "")

  def typing(_, _), do: %{}

  @impl true
  def handle_info({:message, room, item}, %{assigns: %{room: room}} = socket) do
    messages = socket.assigns.messages

    messages =
      if Enum.any?(messages, &(&1.id == item.id)),
        do: messages,
        else: Enum.take([item | messages], 50)

    {:noreply, assign(socket, :messages, messages)}
  end

  def handle_info(%{topic: room, event: "presence_diff"}, %{assigns: %{room: room}} = socket),
    do: {:noreply, assign(socket, members(room, socket.assigns.name))}

  def handle_info({:timeout, ref, :quiet}, %{assigns: %{timer: ref}} = socket),
    do: {:noreply, assign(socket, indicate(socket.assigns, false))}

  def handle_info(_, socket), do: {:noreply, socket}

  defp enter(name, room) do
    PubSub.subscribe(Chat.PubSub, room)
    {:ok, _} = Presence.track(self(), room, name, %{typing: false})

    Map.merge(members(room, name), %{
      room: room,
      name: name,
      messages: Rooms.history(room),
      sent: 0,
      timer: nil
    })
  end

  defp members(room, me) do
    users = Presence.list(room)
    typing = for {name, %{metas: metas}} <- users, Enum.any?(metas, & &1.typing), do: name
    %{online: Enum.sort(Map.keys(users)), typing: List.delete(typing, me)}
  end

  defp indicate(state, typing) do
    if state.timer, do: Process.cancel_timer(state.timer)

    if typing != (state.timer != nil),
      do: Presence.update(self(), state.room, state.name, %{typing: typing})

    %{timer: if(typing, do: :erlang.start_timer(2500, self(), :quiet))}
  end

  defp typing_label(names) do
    case names do
      [] -> ""
      [name] -> name <> " is typing…"
      others -> Enum.join(others, ", ") <> " are typing…"
    end
  end
end
