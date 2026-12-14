defmodule Notes.RoutesTest do
  use ExUnit.Case

  test "both entry points resolve and editing respects the current route" do
    assert %{ok: true, issues: [], routes: routes} = Nex.Check.run(app_module: Notes)
    assert Enum.map(routes.pages, & &1.path) == ~w(/ /notes/[id])
    assert routes.api == []
    id = Notes.Library.create()
    assert Notes.Library.save(id, "Ferns", "Shade and moisture")
    assert [%{id: ^id}] = Notes.Library.list("Moisture")

    assert %{note: %{id: ^id}} =
             Notes.Pages.Notes.Id.mount(%Nex.Req{query: %{"id" => to_string(id)}})

    state = Notes.Pages.Notes.Id.mount(%Nex.Req{query: %{"id" => to_string(id)}})
    socket = Phoenix.Component.assign(%Phoenix.LiveView.Socket{}, state)
    Notes.Library.delete(id)

    {:noreply, stale} =
      Notes.Pages.Notes.Id.handle_event("save", %{"title" => "Stale write", "body" => ""}, socket)

    assert stale.assigns.notes == []
    assert stale.assigns.status =~ "Not saved"
    refute Notes.Library.save(id, "Stale write", "")
    refute Notes.Library.find(id)
  end
end
