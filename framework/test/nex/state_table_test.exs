defmodule Nex.StateTableTest do
  use ExUnit.Case, async: false

  test "cleanup expires rows at the lookup boundary and preserves a refreshed row" do
    table = :ets.new(:state, [:set])
    :ets.insert(table, [{:before, %{}, 9}, {:at, %{}, 10}, {:refresh, %{}, 10}])
    cutoff = 10
    refreshed = {:refresh, %{}, 11}
    assert Nex.StateTable.write(table, {:refresh, %{}, 10}, refreshed)
    assert Nex.StateTable.cleanup_expired(table, cutoff) == 2
    assert :ets.tab2list(table) == [refreshed]
    assert Nex.StateTable.lookup(table, :refresh, 11) == nil
  end

  test "updates bind the complete tuple key and reject stale values or expiry" do
    table = :ets.new(:state, [:set])

    for id <- [{:page, "abc"}, {:page, {42, 2.5, :ready}}, {}, {false, nil}] do
      original = {id, %{counter: 1}, 11}
      next = {id, %{counter: 2}, 12}
      assert Nex.StateTable.write(table, nil, original)
      refute Nex.StateTable.write(table, {id, %{counter: 1.0}, 11}, next)
      refute Nex.StateTable.write(table, {id, %{counter: 1}, 10}, next)
      assert Nex.StateTable.write(table, original, next)
      refute Nex.StateTable.write(table, original, next)
      assert [^next] = :ets.lookup(table, id)
    end
  end

  test "pattern-shaped key parts never modify a colliding row" do
    table = :ets.new(:state, [:set])
    markers = [:_, :"$0", :"$1", :"$01", :"$_", :"$$"]

    collisions =
      Enum.flat_map(markers, fn marker ->
        [{marker, :other}, {{:page, {:key, marker}}, {:page, {:key, :other}}}]
      end)

    for {id, sibling} <-
          collisions ++
            [
              {[:_], [:other]},
              {{:page, [:"$1"]}, {:page, [:other]}},
              {{:page, %{n: 1}}, {:page, %{n: 1, extra: true}}}
            ] do
      :ets.delete_all_objects(table)
      untouched = {sibling, %{}, 10}
      old = {id, %{}, 10}
      next = {id, %{updated: true}, 11}
      :ets.insert(table, untouched)
      refute Nex.StateTable.write(table, old, next)
      assert :ets.tab2list(table) == [untouched]
      :ets.insert(table, old)
      assert Nex.StateTable.write(table, old, next)
      assert [^untouched] = :ets.lookup(table, sibling)
      assert [^next] = :ets.lookup(table, id)
      assert :ets.info(table, :size) == 2
    end
  end

  test "concurrent updates with a tuple page ID keep all increments" do
    id = {:page, {"tenant", 42}}
    Nex.Store.set_page_id(id)
    Nex.Store.put(:count, 0)

    1..32
    |> Task.async_stream(fn _ ->
      Nex.Store.set_page_id(id)
      Nex.Store.update(:count, 0, &(&1 + 1))
    end)
    |> Enum.each(fn {:ok, _} -> :ok end)

    assert Nex.Store.get(:count) == 32
  end
end
