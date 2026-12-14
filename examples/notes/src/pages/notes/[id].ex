defmodule Notes.Pages.Notes.Id do
  use Nex.Page
  alias Notes.{Library, Pages.Index}

  def mount(req) do
    note = Library.find(req.query["id"])

    Map.merge(Index.mount(), %{
      note: note,
      status: "Saved",
      confirm_delete: false,
      missing: is_nil(note)
    })
  end

  def render(assigns), do: Index.render(assigns)

  def handle_event("save", %{"title" => title, "body" => body}, socket)
      when is_binary(title) and is_binary(body) and not is_nil(socket.assigns.note) do
    note = %{socket.assigns.note | title: title, body: body}

    if Library.save(note.id, title, body) do
      {:noreply,
       assign(socket, note: note, notes: Library.list(socket.assigns.search), status: "Saved")}
    else
      {:noreply,
       assign(socket,
         status: "Note deleted · Not saved",
         notes: Library.list(socket.assigns.search),
         confirm_delete: false
       )}
    end
  end

  def handle_event("delete", _, socket) when not is_nil(socket.assigns.note) do
    {:noreply, assign(socket, confirm_delete: true)}
  end

  def handle_event("cancel_delete", _, socket),
    do: {:noreply, assign(socket, confirm_delete: false)}

  def handle_event("confirm_delete", _, %{assigns: %{confirm_delete: true}} = socket) do
    Library.delete(socket.assigns.note.id)
    {:noreply, redirect(socket, to: "/")}
  end

  def handle_event("back", _, socket), do: {:noreply, redirect(socket, to: "/")}
  def handle_event(event, params, socket), do: Index.handle_event(event, params, socket)
end
