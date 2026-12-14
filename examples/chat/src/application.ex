defmodule Chat.Application do
  use Application

  @impl true
  def start(_type, _args) do
    children = [{Phoenix.PubSub, name: Chat.PubSub}, Chat.Presence, Chat.Rooms]
    Supervisor.start_link(children, strategy: :rest_for_one, name: Chat.Supervisor)
  end
end

defmodule Chat.Presence do
  use Phoenix.Presence, otp_app: :chat, pubsub_server: Chat.PubSub
end
