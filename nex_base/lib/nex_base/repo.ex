defmodule NexBase.Repo do
  @moduledoc "Supervision facade for the default connection or an explicit `NexBase.Conn`."

  alias NexBase.Conn

  def child_spec(%Conn{name: name} = conn) do
    start = {__MODULE__, :start_link, [conn]}
    %{id: {__MODULE__, name}, start: start, type: :supervisor}
  end

  def child_spec(opts) when is_list(opts), do: child_spec(NexBase.default_conn())

  def start_link(%Conn{repo_module: repo, name: name}),
    do: repo.start_link(if name == repo, do: [], else: [name: name])

  def start_link(opts) when is_list(opts), do: start_link(NexBase.default_conn())
end
