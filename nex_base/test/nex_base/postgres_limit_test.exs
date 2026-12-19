if System.get_env("NEX_BASE_TEST_POSTGRES_URL") not in [nil, ""] do
  defmodule NexBase.PostgresLimitTest do
    use ExUnit.Case, async: false

    setup do
      keys = [:default_conn, :repo_config, :adapter, NexBase.Repo.Postgres]
      previous = Application.get_all_env(:nex_base)
      conn = NexBase.init(url: System.fetch_env!("NEX_BASE_TEST_POSTGRES_URL"), pool_size: 1)

      on_exit(fn ->
        for key <- Enum.uniq([conn.name | keys]) do
          case Keyword.fetch(previous, key) do
            {:ok, value} -> Application.put_env(:nex_base, key, value)
            :error -> Application.delete_env(:nex_base, key)
          end
        end
      end)

      start_supervised!({NexBase.Repo, conn})
      table = "limited_#{System.unique_integer([:positive])}"

      for sql <- [
            "CREATE TEMP TABLE #{table} (id int, val int) PARTITION BY LIST (id)",
            "CREATE TEMP TABLE #{table}_a PARTITION OF #{table} FOR VALUES IN (1)",
            "CREATE TEMP TABLE #{table}_b PARTITION OF #{table} FOR VALUES IN (2)",
            "INSERT INTO #{table} VALUES (1, 10), (2, 20)"
          ],
          do: NexBase.query!(conn, sql, [])

      q =
        NexBase.from(conn, table)
        |> NexBase.max_affected(1)
        |> NexBase.count()

      %{
        limited: NexBase.eq(q, :id, 1),
        all: q,
        rows: fn -> NexBase.query!(conn, "SELECT id, val FROM #{table} ORDER BY id", []).rows end
      }
    end

    test "update returns only the matching partition's row", %{limited: q, rows: rows} do
      assert {:ok, %{count: 1, data: [%{id: 1, val: 99}]}, 1} =
               q |> NexBase.update(%{val: 99}) |> NexBase.select([:id, :val]) |> NexBase.run()

      assert rows.() == [[1, 99], [2, 20]]
    end

    test "delete counts only the matching partition's row", %{limited: q, rows: rows} do
      assert {:ok, %{count: 1}, 1} = q |> NexBase.delete() |> NexBase.run()
      assert rows.() == [[2, 20]]
    end

    test "the limit applies across all matching partitions", %{all: q, rows: rows} do
      assert {:ok, %{count: 1, data: [%{id: id}]}, 1} =
               q
               |> NexBase.delete()
               |> NexBase.select([:id])
               |> NexBase.run()

      assert rows.() == Enum.reject([[1, 10], [2, 20]], fn [key, _] -> key == id end)
    end
  end
end
