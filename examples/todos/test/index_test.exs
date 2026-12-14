defmodule Todos.Pages.IndexTest do
  use ExUnit.Case, async: true
  alias Todos.Pages.Index

  test "validates input and saves only the edited reminder" do
    initial = Index.mount()
    assert Index.add(%{"text" => "  "}, initial) == %{}
    assert Index.add(%{"text" => String.duplicate("a", 161)}, initial) == %{}
    state = Map.merge(initial, Index.add(%{"text" => "First"}, initial))
    state = Map.merge(state, Index.add(%{"text" => "Second"}, state))
    state = Map.merge(state, Index.edit(%{"id" => "2"}, state))
    assert Index.save(%{"text" => ""}, state) == %{}
    assert Index.cancel(state) == %{editing: nil}
    saved = Index.save(%{"text" => " Updated "}, state)
    assert Enum.map(saved.todos, & &1.text) == ["First", "Updated"]
    assert saved.editing == nil
    assert Index.filter(%{"filter" => "Unknown"}, state) == %{}
  end
end
