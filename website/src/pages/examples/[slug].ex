defmodule NexWebsite.Pages.Examples.Slug do
  use Nex.Page
  alias NexWebsite.{Demos, ExamplesCatalog}

  @impl true
  def mount(_params, session, socket) do
    query = Nex.Page.request(session).query
    slug = query["slug"]
    lessons = ExamplesCatalog.all()
    index = Enum.find_index(lessons, &(&1.slug == slug))
    lesson = Enum.at(lessons, index)
    data = Demos.init(slug)

    data =
      if slug == "chat" do
        token = query["invite"]

        data =
          Map.put(
            data,
            :invite,
            Demos.invite(if is_binary(token) and byte_size(token) < 256, do: token)
          )

        if connected?(socket), do: Demos.subscribe(data)
        data
      else
        data
      end

    {:ok,
     assign(socket,
       title: lesson.title <> " · Nex examples",
       lesson: lesson,
       next: Enum.at(lessons, index + 1),
       data: data,
       error: nil
     )}
  end

  @impl true
  def handle_event(name, params, socket) do
    %{lesson: lesson, data: data} = socket.assigns
    changes = Demos.event(lesson.slug, name, params, data)

    {:noreply,
     assign(socket, data: Map.merge(data, Map.delete(changes, :error)), error: changes[:error])}
  end

  @impl true
  def handle_info(
        {:demo_message, room, who, text},
        %{assigns: %{data: %{room: room} = data}} = socket
      ) do
    messages = Enum.take([{who, text} | data.messages], 30)
    {:noreply, assign(socket, :data, %{data | messages: messages})}
  end

  def handle_info(_, socket), do: {:noreply, socket}

  def render() do
    ~H"""
    <article class="wrap demo">
      <a class="muted" href="/#examples">← All examples</a>
      <h1>{@lesson.title}</h1>
      <p>{summary(@lesson.slug)}</p>
      <section class="demo-panel" aria-label={@lesson.title <> " sandbox"}>
        <div class="demo-label">Interactive sandbox</div>
        <p :if={@error} role="alert">{@error}</p>
        <.panel slug={@lesson.slug} data={@data} />
      </section>
      <p class="muted demo-scope">{scope(@lesson.slug)}</p>
      <div class="demo-links">
        <a href={ExamplesCatalog.github_url(@lesson.slug)}>View full source ↗</a>
        <a :if={@next} href={"/examples/" <> @next.slug}>Next: {@next.title} →</a>
        <a :if={!@next} href="/getting_started">Build your own app →</a>
      </div>
    </article>
    """
  end

  defp summary("counter"), do: "Change the count and watch LiveView update the page."
  defp summary("todos"), do: "Add reminders, edit their text and filter by completion."

  defp summary("blog"),
    do: "Read posts from the example’s Markdown files or explore their JSON feed."

  defp summary("notes"), do: "Write a note, then search across your drafts as you type."
  defp summary("chat"), do: "Open a second window and exchange live messages in the same room."
  defp summary("dashboard"), do: "Create a sample project, add tasks and mark them complete."

  defp scope("blog"),
    do: "Read-only sandbox. The full example includes static rendering and revalidation."

  defp scope("chat"),
    do:
      "Anyone with the invite link can join for one hour. Only live messages are shared. The last 30 stay in this window until you switch rooms or disconnect. Do not send sensitive information."

  defp scope("dashboard"),
    do: "Sample workspace. No account needed. Changes disappear on reload or disconnect."

  defp scope(_), do: "Temporary sandbox. Reloading or disconnecting clears your changes."

  defp panel(%{slug: "counter"} = assigns) do
    ~H"""
    <output aria-live="polite">{@data.count}</output>
    <div class="demo-controls">
      <button class="button secondary" phx-click="decrement" aria-label="Decrement">−</button>
      <button class="button" phx-click="increment" aria-label="Increment">+</button>
    </div>
    """
  end

  defp panel(%{slug: "todos"} = assigns) do
    ~H"""
    <.composer action="add" label="Reminder" button="Add" key={@data.seq} full={length(@data.items) >= 30} />
    <div class="demo-controls">
      <button :for={filter <- ~w(All Active Completed)} phx-click="filter" phx-value-filter={filter} aria-pressed={to_string(filter == @data.filter)}>{filter}</button>
    </div>
    <p class="muted" :if={visible(@data) == []}>No reminders in this view.</p>
    <div :for={item <- visible(@data)} class="demo-row">
      <form :if={@data.editing == item.id} phx-submit="save">
        <input name="text" aria-label="Edit reminder" value={item.text} maxlength="200" required />
        <button class="button">Save</button>
        <button type="button" phx-click="cancel">Cancel</button>
      </form>
      <button :if={@data.editing != item.id} phx-click="toggle" phx-value-id={item.id}
              aria-pressed={to_string(item.done)}>{if item.done, do: "Reopen", else: "Complete"}</button>
      <span :if={@data.editing != item.id} class={if item.done, do: "done"}>{item.text}</span>
      <button :if={@data.editing != item.id} phx-click="edit" phx-value-id={item.id}>Edit</button>
    </div>
    """
  end

  defp panel(%{slug: "blog"} = assigns) do
    ~H"""
    <div class="demo-links">
      <button :if={@data.post} phx-click="list">All posts</button>
      <a href="/api/posts" target="_blank" rel="noopener">View JSON feed ↗</a>
    </div>
    <article :if={!@data.post} :for={post <- @data.posts} class="demo-post">
      <time class="demo-label">{post.date}</time>
      <button class="demo-title" phx-click="read" phx-value-slug={post.slug}>{post.title}</button>
      <p class="muted">{post.summary}</p>
    </article>
    <article :if={@data.post} class="demo-post">
      <h2>{@data.post.title}</h2>
      <div :for={paragraph <- @data.post.paragraphs}>
        <h3 :if={String.starts_with?(paragraph, "## ")}>{String.replace_prefix(paragraph, "## ", "")}</h3>
        <p :if={!String.starts_with?(paragraph, "## ")}>{paragraph}</p>
      </div>
    </article>
    """
  end

  defp panel(%{slug: "notes"} = assigns) do
    ~H"""
    <form phx-change="search" phx-submit="search">
      <input name="search" type="search" aria-label="Search notes" placeholder="Search notes" maxlength="80" value={@data.search} />
      <button type="button" class="button" phx-click="new_note" disabled={length(@data.notes) >= 12}>New note</button>
    </form>
    <div class="demo-columns">
      <div>
        <p :if={matches(@data) == []} class="muted">No matching notes.</p>
        <button :for={note <- matches(@data)} class="demo-option" phx-click="select_note" phx-value-id={note.id} aria-pressed={to_string(note.id == @data.selected)}>
          {if String.trim(note.text) == "", do: "Untitled", else: String.slice(note.text, 0, 30)}
        </button>
      </div>
      <form id={"note-" <> @data.selected} phx-change="autosave" class="demo-editor">
        <input type="hidden" name="note_id" value={@data.selected} />
        <textarea name="text" rows="8" aria-label="Note" placeholder="Write a note" maxlength="2000">{Demos.find(@data.notes, @data.selected).text}</textarea>
        <small class="muted" role="status">{if @data.saved, do: "Saved for this session", else: "Autosaves in this window"}</small>
      </form>
    </div>
    """
  end

  defp panel(%{slug: "chat"} = assigns) do
    ~H"""
    <div class="demo-links">
      <span>{@data.guest}</span>
      <a href={"/examples/chat?invite=" <> @data.invite} target="_blank" rel="noreferrer">Open second window ↗</a>
    </div>
    <div class="demo-controls">
      <button :for={room <- ~w(general design)} phx-click="switch_room" phx-value-room={room} aria-pressed={to_string(room == @data.room)}>#{room}</button>
    </div>
    <.composer action="send_message" label="Message" button="Send" key={"#{@data.room}-#{@data.seq}"} full={false} />
    <div role="log">
      <p :if={@data.messages == []} class="muted">No messages yet in this room.</p>
      <p :for={{guest, text} <- @data.messages}><strong>{guest}</strong> {text}</p>
    </div>
    """
  end

  defp panel(%{slug: "dashboard"} = assigns) do
    assigns = assign(assigns, :project, Demos.find(assigns.data.projects, assigns.data.selected))

    ~H"""
    <div class="demo-columns">
      <div>
        <h2>Projects</h2>
        <.composer action="create_project" label="Project name" button="Create" key={@data.selected} full={length(@data.projects) >= 12} />
        <button :for={project <- @data.projects} class="demo-option" phx-click="select_project" phx-value-id={project.id} aria-pressed={to_string(project.id == @data.selected)}>{project.name}</button>
      </div>
      <div>
        <h2>{@project.name} · Tasks</h2>
        <.composer action="create_task" label="Task title" button="Add task" key={"#{@project.id}-#{@data.seq}"} full={length(@project.tasks) >= 30} />
        <p :if={@project.tasks == []} class="muted">No tasks yet.</p>
        <div :for={task <- @project.tasks} class="demo-row">
          <span class={if task.done, do: "done"}>{task.text}</span>
          <button :if={!task.done} phx-click="complete" phx-value-id={task.id}>Complete</button>
        </div>
      </div>
    </div>
    """
  end

  defp composer(assigns) do
    ~H"""
    <form id={"#{@action}-#{@key}"} phx-submit={@action}>
      <input name="text" aria-label={@label} placeholder={@label} maxlength="200" required disabled={@full} />
      <button class="button" disabled={@full}>{@button}</button>
    </form>
    <small :if={@full} class="muted">Sandbox limit reached.</small>
    """
  end

  defp visible(%{filter: "All"} = data), do: data.items
  defp visible(data), do: Enum.filter(data.items, &(&1.done == (data.filter == "Completed")))

  defp matches(data),
    do:
      Enum.filter(
        data.notes,
        &String.contains?(String.downcase(&1.text), String.downcase(data.search))
      )
end
