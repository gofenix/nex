defmodule NexBase.PaginationScopeTest do
  use ExUnit.Case, async: false

  @postgres_url System.get_env("NEX_BASE_TEST_POSTGRES_URL")
  @adapters if @postgres_url in [nil, ""], do: [:sqlite], else: [:sqlite, :postgres]

  for adapter <- @adapters do
    test "#{adapter} pages the filtered order while count covers all matching rows" do
      previous = Application.get_all_env(:nex_base)
      url = if unquote(adapter) == :sqlite, do: "sqlite::memory:", else: @postgres_url
      conn = NexBase.init(url: url, pool_size: 1)

      on_exit(fn ->
        for key <- [:default_conn, :repo_config, :adapter, conn.name, conn.repo_module] do
          case Keyword.fetch(previous, key) do
            {:ok, value} -> Application.put_env(:nex_base, key, value)
            :error -> Application.delete_env(:nex_base, key)
          end
        end
      end)

      start_supervised!({NexBase.Repo, conn})
      assert_page(conn)
    end
  end

  defp assert_page(conn) do
    NexBase.query!(
      conn,
      "CREATE TEMP TABLE seats (id INTEGER PRIMARY KEY, team TEXT, score INTEGER)",
      []
    )

    NexBase.query!(
      conn,
      """
      INSERT INTO seats VALUES
        (1, 'red', 10), (2, 'red', 40), (3, 'blue', 60), (4, 'red', 20),
        (5, 'red', 40), (6, 'red', 0), (7, 'blue', 35)
      """,
      []
    )

    base =
      conn
      |> NexBase.from("seats")
      |> NexBase.select([:id])
      |> NexBase.eq(:team, "red")
      |> NexBase.gt(:score, 0)
      |> NexBase.order(:score, :desc)
      |> NexBase.order(:id, :asc)
      |> NexBase.count()

    assert {:ok, [%{"id" => 5}, %{"id" => 4}], 4} = base |> NexBase.range(1, 2) |> NexBase.run()
    assert {:ok, [%{"id" => 1}], 4} = base |> NexBase.range(3, 6) |> NexBase.run()
    assert {:ok, [], 4} = base |> NexBase.range(4, 3) |> NexBase.run()
    assert {:ok, [], 4} = base |> NexBase.range(4, 7) |> NexBase.run()
  end
end
