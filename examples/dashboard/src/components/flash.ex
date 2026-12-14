defmodule Dashboard.Components.Flash do
  use Nex

  def messages(assigns) do
    flash = Map.get(assigns, :flash, %{})
    assigns = Map.put(assigns, :flash, flash)

    ~H"""
    <div :for={{kind, message} <- @flash} class="notice card" role={if kind == :error, do: "alert", else: "status"}>
      {message}
    </div>
    """
  end
end
