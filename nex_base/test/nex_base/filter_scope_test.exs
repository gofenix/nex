defmodule NexBase.FilterScopeTest do
  use ExUnit.Case, async: false
  alias NexBase, as: DB

  @postgres_url System.get_env("NEX_BASE_TEST_POSTGRES_URL")
  @adapters if @postgres_url in [nil, ""], do: [:sqlite], else: [:sqlite, :postgres]

  setup %{adapter: adapter} do
    previous = Application.get_all_env(:nex_base)
    url = if adapter == :sqlite, do: "sqlite::memory:", else: @postgres_url
    conn = DB.init(url: url, pool_size: 1)

    on_exit(fn ->
      for key <- [:default_conn, :repo_config, :adapter, conn.name, conn.repo_module] do
        case Keyword.fetch(previous, key) do
          {:ok, value} -> Application.put_env(:nex_base, key, value)
          :error -> Application.delete_env(:nex_base, key)
        end
      end
    end)

    start_supervised!({NexBase.Repo, conn})

    DB.query!(
      conn,
      "CREATE TEMP TABLE posts(id INTEGER PRIMARY KEY, body TEXT, score INTEGER, live BOOLEAN)",
      []
    )

    DB.query!(
      conn,
      """
      INSERT INTO posts VALUES
        (1,'elixir',20,true), (2,'elixir test',NULL,true), (3,'other',10,true),
        (4,'hidden',20,false), (5,'elixir draft',20,true), (6,'elixir',30,true)
      """,
      []
    )

    %{q: DB.from(conn, "posts")}
  end

  for adapter <- @adapters do
    describe "#{adapter} filters" do
      @describetag adapter: adapter

      test "generic text search aliases use the default configuration", %{q: q} do
        for op <- [
              :fts,
              :full_text_search,
              "phrase_full_text_search",
              :plain_full_text_search,
              :web_search
            ] do
          generic = DB.filter(q, :body, op, "elixir")
          assert [{tag, :body, "elixir"}] = generic.filters
          typed = apply(DB, tag, [q, :body, "elixir"])
          assert {:ok, rows} = DB.run(DB.order(generic, :id))
          assert Enum.map(rows, & &1["id"]) == [1, 2, 5, 6]
          assert DB.run(DB.order(typed, :id)) == {:ok, rows}
        end
      end

      test "aliases on aggregates keep the SQL expression and the output label", %{q: q} do
        for expr <- ["count(*) AS total", "total:count(*)", "COUNT(*) as total"] do
          assert {:ok, [%{"total" => 6}]} = q |> DB.select(expr) |> DB.run()
        end
      end

      test "string aliases normalize to the typed operators", %{q: q} do
        assert {:ok, [%{"id" => 2}]} =
                 q |> DB.select([:id]) |> DB.filter(:score, "is_null", nil) |> DB.run()

        assert [{:eq, :score, 30}] = DB.filter(q, :score, :not, {"equals", 30}).not_filters

        assert [[{:gte, :score, 20}]] =
                 DB.filter(q, nil, "or", [{"greater_than_or_equal", :score, 20}]).or_filters

        assert [{:cd, :labels, [1]}] = DB.filter(q, :labels, "contained_by", [1]).filters
      end

      test "filters, negation and multiple OR groups bind identical read and write targets", %{
        q: q
      } do
        scoped =
          q
          |> DB.match(%{live: true})
          |> DB.in_list(:id, [1, 2, 3, 4, 5])
          |> DB.filter(:body, "not.equals", "elixir draft")
          |> DB.or_filter([{"greater_than", :score, 15}, {:is, :score, nil}])
          |> DB.or_filter([{:body, "elixir test"}, {:score, 20}])
          |> DB.order(:score, ascending: false, nulls_first: true)

        assert {:ok, [%{"id" => 2}, %{"id" => 1}]} = scoped |> DB.select([:id]) |> DB.run()
        assert {:ok, %{count: 2}} = scoped |> DB.update(%{score: 99, body: "changed"}) |> DB.run()

        assert {:ok, [%{"id" => 1}, %{"id" => 2}]} =
                 q |> DB.eq(:score, 99) |> DB.order(:id) |> DB.select([:id]) |> DB.run()
      end
    end
  end
end
