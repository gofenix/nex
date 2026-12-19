defmodule Nex.PageAdapterTest do
  use ExUnit.Case, async: true
  alias Phoenix.LiveView.Socket

  defmodule Counter do
    use Nex.Page
    @initial 10
    @spec mount() :: map()
    def mount(), do: %{count: @initial, title: "Counter"}

    def render() do
      ~H"""
      <button phx-click="increment">{@count}</button>
      """
    end

    def increment(state), do: %{count: state.count + 1}
    def helper(_state), do: raise("unreachable")
  end

  defmodule Form do
    use Nex.Page
    events([:remove])

    def mount(req), do: %{path: req.path, query: req.query, entries: []}

    def render(assigns) do
      ~H"""
      <.form for={%{}} phx-submit="save">
        <input name="text" />
      </.form>
      <button phx-target="#component" phx-click="child">Child</button>
      """
    end

    def save(%{"text" => text}, state), do: %{entries: [text | state.entries]}
    def remove(state), do: %{entries: tl(state.entries)}
  end

  defmodule InvalidTracking do
    use Nex.Page
    def mount(), do: %{__changed__: nil}
    def render(), do: ~H"<button phx-click='replace'>Replace</button>"
    def replace(_state), do: %{count: 1, __changed__: :broken}
  end

  test "mount and event patches cannot replace LiveView change tracking" do
    assert_raise ArgumentError, ~r/__changed__/, fn ->
      InvalidTracking.mount(%{}, %{}, %Socket{})
    end

    assert_raise ArgumentError, ~r/__changed__/, fn ->
      InvalidTracking.handle_event("replace", %{}, %Socket{})
    end
  end

  test "other patch keys retain Phoenix assign semantics" do
    assert Nex.Page.patch(%Socket{}, %{live_action: :edit}).assigns.live_action == :edit

    for key <- [:flash, :streams] do
      assert_raise ArgumentError, ~r/reserved assign/, fn ->
        Nex.Page.patch(%Socket{}, %{key => %{}})
      end
    end
  end

  defmodule Native do
    use Nex.Page, log: :info
    @impl true
    def mount(_params, _session, socket), do: {:ok, assign(socket, ok: false)}

    def render() do
      ~H"""
      <button phx-click="switch">{@ok}</button>
      """
    end

    @impl true
    def handle_event("switch", _, socket), do: {:noreply, assign(socket, ok: true)}
  end

  test "state patches preserve siblings and only literal page events dispatch" do
    assert Counter.increment(%{count: 2}) == %{count: 3}
    assert Counter.__nex_events__() == [:increment]
    assert {:ok, socket} = Counter.mount(%{}, %{}, %Socket{})
    assert {:noreply, ^socket} = Counter.handle_event("helper", %{}, socket)
    assert {:noreply, updated} = Counter.handle_event("increment", %{}, socket)
    assert %{count: 11, title: "Counter"} = updated.assigns
    assert Counter.render(%{__changed__: %{}, count: 11}).dynamic.(true) == [nil]
    assert Counter.render(%{__changed__: %{count: true}, count: 11}).dynamic.(true) == ["11"]
  end

  test "request comes from signed session, form params stay separate, external events opt in" do
    session = %{"nex_path" => "/items/1", "nex_query" => %{"id" => "1"}}
    assert {:ok, socket} = Form.mount(%{"id" => "2"}, session, %Socket{})
    assert Form.__nex_events__() == [:remove, :save]
    assert {:noreply, saved} = Form.handle_event("save", %{"text" => "one"}, socket)
    assert %{path: "/items/1", query: %{"id" => "1"}, entries: ["one"]} = saved.assigns
    assert {:noreply, removed} = Form.handle_event("remove", %{}, saved)
    assert removed.assigns.entries == []
  end

  test "session logging is disabled by default and can be enabled intentionally" do
    assert Counter.__live__().log == false
    assert Native.__live__().log == :info
  end

  test "native LiveView callbacks retain ownership" do
    assert Native.__nex_events__() == []
    {:ok, socket} = Native.mount(%{}, %{}, %Socket{})
    assert {:noreply, %{assigns: %{ok: true}}} = Native.handle_event("switch", %{}, socket)
  end

  test "targeted, dynamic, commented, and fake bindings cannot expose public helpers" do
    assert Nex.Page.literal_events(~S"""
           <!-- <button phx-click="commented"> -->
           <script>const data = '<button phx-click="script">'</script>
           <%!-- <button phx-click="eex"> --%>
           <button phx-click={@name}>Dynamic</button>
           <button phx-click={"fixed"}>Fixed</button>
           <input phx-change="child" phx-target={@myself} />
           <.form phx-submit="save" />
           <Custom.button phx-click='cancel' />
           <div data-text="phx-click='fake'"></div>
           """) == ~w(fixed save cancel)
  end

  test "HTML target names ignore case and text-only contents do not register events" do
    assert Nex.Page.literal_events(~S"""
           <button PHX-TARGET="#child" phx-click="child">Child</button>
           <textarea phx-focus="focus"><button phx-click="ghost">Text</button></textarea>
           <textarea phx-blur="blur" />
           <button PHX-CLICK="save">Save</button>
           <button {@attrs} phx-click="after_text">Next</button>
           """) == ~w(focus blur save after_text)
  end

  test "ambiguous, reserved, and missing event handlers fail during compilation" do
    for name <- ["missing", "mount", "save"] do
      assert_raise CompileError, ~r/expected exactly one public event handler/, fn ->
        Code.compile_string("""
        defmodule InvalidPage#{name} do
          use Nex.Page
          events [:#{name}]
          def mount(req), do: %{id: req.query["id"]}
          def render(), do: ~H"<p>{@id}</p>"
          def save(state), do: state
          def save(_, state), do: state
        end
        """)
      end
    end
  end

  test "struct patches are rejected" do
    assert_raise ArgumentError, ~r/plain map/, fn -> Nex.Page.patch(%Socket{}, %URI{}) end
  end
end
