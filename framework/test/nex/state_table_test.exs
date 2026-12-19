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
end
