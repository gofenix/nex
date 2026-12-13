defmodule Todos.Pages.IndexTest do
  use ExUnit.Case, async: true

  test "renders existing todos with their completion state" do
    todos = [
      %{id: 1, text: "First", completed: false},
      %{id: 2, text: "Second", completed: true}
    ]

    html =
      Todos.Pages.Index.render(%{todos: todos, form_id: 0})
      |> Phoenix.HTML.Safe.to_iodata()
      |> IO.iodata_to_binary()

    assert html =~ ~r/todo-text-1[^>]*text-gray-700[^>]*>\s*First/
    assert html =~ ~r/todo-text-2[^>]*line-through[^>]*>\s*Second/
  end
end
