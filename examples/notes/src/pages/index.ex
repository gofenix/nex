defmodule Notes.Pages.Index do
  use Nex.Page
  alias Notes.Library

  def mount() do
    %{title: "Notes", notes: Library.list(""), note: nil, search: "", missing: false}
  end

  def render() do
    ~H"""
    <main class={if @note, do: "workspace editing", else: "workspace"}>
      <aside>
        <header>
          <h1>Notes</h1>
          <button class="primary" phx-click="create" data-testid="new-note">New note</button>
        </header>
        <form id="search" phx-change="search" phx-submit="search" role="search">
          <input type="search" name="search" aria-label="Search notes" placeholder="Search notes" value={@search} />
        </form>
        <nav aria-label="Notes">
          <button :for={item <- @notes} id={"note-#{item.id}"}
             phx-click="open" phx-value-id={item.id} aria-current={if @note && @note.id == item.id, do: "page"}>
            <strong>{if String.trim(item.title) == "", do: "Untitled", else: item.title}</strong>
            <span class="muted">{if String.trim(item.preview) == "", do: "Empty note", else: item.preview}</span>
          </button>
          <p :if={@notes == []} class="muted">{if @search == "", do: "No notes yet", else: "No matching notes"}</p>
        </nav>
      </aside>
      <section :if={@note} aria-label="Editor">
        <header>
          <a href="#" phx-click="back" class="back">← Notes</a>
          <span role="status" class="muted" data-testid="save-status">{@status}</span>
          <button :if={!@confirm_delete} phx-click="delete" data-testid="delete-note">Delete</button>
          <div :if={@confirm_delete} class="confirmation">
            <button phx-click="cancel_delete">Cancel</button>
            <button class="primary" phx-click="confirm_delete" data-testid="confirm-delete">Confirm delete</button>
          </div>
        </header>
        <form id={"editor-#{@note.id}"} phx-change="save" phx-submit="save">
          <input type="text" name="title" aria-label="Title" placeholder="Untitled" value={@note.title} />
          <textarea name="body" aria-label="Body" placeholder="Start writing…">{@note.body}</textarea>
        </form>
      </section>
      <section :if={!@note} class="empty">
        <h2>{if @missing, do: "Note not found", else: "Your notebook"}</h2>
        <p class="muted">Open a note or start a new one.</p>
        <button phx-click="create">New note</button>
      </section>
    </main>
    """
  end

  # Keep navigation on the LiveView connection so a preceding edit is saved first.
  def handle_event("create", _, socket) do
    {:noreply, redirect(socket, to: "/notes/#{Library.create()}")}
  end

  def handle_event("open", %{"id" => id}, socket) when is_binary(id) do
    case Library.find(id) do
      nil -> {:noreply, assign(socket, notes: Library.list(socket.assigns.search))}
      note -> {:noreply, redirect(socket, to: "/notes/#{note.id}")}
    end
  end

  def handle_event("search", %{"search" => search}, socket) when is_binary(search) do
    {:noreply, assign(socket, search: search, notes: Library.list(search))}
  end

  def handle_event(_, _, socket), do: {:noreply, socket}
end
