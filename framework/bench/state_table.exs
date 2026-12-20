# Run from framework/ with MIX_ENV=test mix run bench/state_table.exs.
# Time the same Nex.Store.update/3 operation before and after a change.
table = Nex.StateTable.ensure(:nex_store)
true = :ets.info(table, :owner) == self()
expires = System.system_time(:millisecond) + :timer.hours(1)

for n <- 1..99_998 do
  :ets.insert(table, {{:page, Integer.to_string(n)}, %{count: 0}, expires})
end

for id <- ["target", {:page, "target"}] do
  Nex.Store.set_page_id(id)
  Nex.Store.put(:count, 0)
end

100_000 = :ets.info(table, :size)

for {id, iterations} <- [{"target", 10_000}, {{:page, "target"}, 20}] do
  Nex.Store.set_page_id(id)
  update = fn -> Nex.Store.update(:count, 0, &(&1 + 1)) end
  1 = update.()

  runs =
    for _ <- 1..7 do
      {us, _} = :timer.tc(fn -> Enum.each(1..iterations, fn _ -> update.() end) end)
      us / iterations
    end

  true = Nex.Store.get(:count) == 1 + 7 * iterations
  IO.inspect({id, runs, Enum.at(Enum.sort(runs), 3)}, label: "key, us/update, median")
end
