defmodule PageTestApp.Api.Response do
  use Nex

  def get(%Nex.Req{query: %{"kind" => "redirect"}}) do
    redirect("/login", headers: %{"HX-Trigger" => "navigating"})
  end

  def get(%Nex.Req{query: %{"kind" => "permanent"}}) do
    redirect("/moved", status: 301, headers: %{"HX-Trigger" => "navigating"})
  end

  def get(%Nex.Req{query: %{"kind" => "refresh"}}) do
    refresh(to: "/after", headers: %{"X-Custom" => "refresh"})
  end

  def get(%Nex.Req{query: %{"kind" => "refresh_current"}}), do: refresh()

  def get(%Nex.Req{query: %{"kind" => "stream"}}) do
    Nex.stream(fn send ->
      send.("hello")
      send.(%{user: "alice"})
      send.(%{event: "update", data: "line 1\nline 2"})
    end)
    |> Nex.header("X-Stream-ID", "s1")
  end

  def get(%Nex.Req{query: %{"kind" => "wrapped_heex"}}) do
    Nex.html(fragment(%{name: "<world>"}))
  end

  def get(%Nex.Req{query: %{"kind" => "bare_heex"}}), do: fragment(%{name: "<world>"})
  def get(%Nex.Req{query: %{"kind" => "empty"}}), do: Nex.empty()

  def get(%Nex.Req{query: %{"kind" => "no_content"}}) do
    Nex.empty() |> Nex.status(204) |> Nex.header("X-Updated", 42)
  end

  def get(%Nex.Req{query: %{"kind" => "legacy_redirect"}}), do: {:redirect, "/x"}
  def get(%Nex.Req{query: %{"kind" => "legacy_redirect_status"}}), do: {:redirect, "/x", 301}
  def get(%Nex.Req{query: %{"kind" => "legacy_refresh"}}), do: {:refresh, nil}
  def get(%Nex.Req{query: %{"kind" => "legacy_empty"}}), do: :empty
  def get(%Nex.Req{query: %{"kind" => "legacy_not_found"}}), do: :not_found
  def get(%Nex.Req{query: %{"kind" => "legacy_method_not_allowed"}}), do: :method_not_allowed
  def get(%Nex.Req{query: %{"kind" => "binary"}}), do: "<div>Not a response</div>"
  def get(%Nex.Req{query: %{"kind" => "struct"}}), do: %Nex.Req{}

  defp fragment(assigns), do: ~H"<b>Hello {@name}</b>"
end
