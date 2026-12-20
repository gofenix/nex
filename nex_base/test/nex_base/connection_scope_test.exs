defmodule NexBase.ConnectionScopeTest do
  use ExUnit.Case, async: false
  alias Ecto.Adapters.SQL
  alias NexBase.Repo.SQLite

  setup do
    previous = Application.get_all_env(:nex_base)
    Application.delete_env(:nex_base, :default_conn)

    on_exit(fn ->
      for {key, _} <- Application.get_all_env(:nex_base),
          not Keyword.has_key?(previous, key),
          do: Application.delete_env(:nex_base, key)

      Application.put_all_env(nex_base: previous)
    end)
  end

  defp rows(conn) do
    SQL.query!(Process.whereis(conn.name), "SELECT label FROM marks ORDER BY rowid", []).rows
  end

  @tag :tmp_dir
  test "starting the default after a named connection keeps each config", %{tmp_dir: dir} do
    path = Path.join(dir, "named.sqlite")
    first = NexBase.init(url: "sqlite::memory:", pool_size: 1)
    second = NexBase.init(url: "sqlite://" <> path, pool_size: 1)

    for conn <- [second, first], do: start_supervised!({NexBase.Repo, conn})
    assert NexBase.query!("PRAGMA database_list").rows == [[0, "main", ""]]
    [[0, "main", file]] = NexBase.query!(second, "PRAGMA database_list", []).rows
    assert File.stat!(file).inode == File.stat!(path).inode
    assert NexBase.default_conn() == first
  end

  test "a named repo does not inherit SSL settings of the default Postgres connection" do
    url = "postgres://localhost/not_started"
    first = NexBase.init(url: url, ssl: true)
    second = NexBase.init(url: url)

    assert {:ok, default_config} =
             Ecto.Repo.Supervisor.init_config(:runtime, first.repo_module, :nex_base, [])

    assert default_config[:ssl] == first.repo_config[:ssl]

    assert {:ok, named_config} =
             Ecto.Repo.Supervisor.init_config(:runtime, second.repo_module, :nex_base,
               name: second.name
             )

    refute named_config[:ssl]
  end

  describe "connection selection" do
    setup do
      [first, second] =
        for label <- ["first", "second"] do
          conn = NexBase.TestRepo.mem_conn()
          pid = Process.whereis(conn.name)
          SQL.query!(pid, "CREATE TABLE marks(label TEXT)", [])
          SQL.query!(pid, "INSERT INTO marks VALUES (?)", [label])
          conn
        end

      %{first: first, second: second}
    end

    test "explicit raw reads and writes reach their named repo", %{first: a, second: b} do
      assert {:ok, [%{"label" => "second"}]} = NexBase.sql(b, "SELECT label FROM marks", [])
      assert SQLite.get_dynamic_repo() == a.name
      NexBase.query!(b, "INSERT INTO marks VALUES (?)", ["named"])

      assert {:ok, %{rows: [["second"], ["named"]]}} =
               NexBase.query(b, "SELECT label FROM marks ORDER BY rowid", [])

      assert rows(a) == [["first"]]
      assert rows(b) == [["second"], ["named"]]
    end

    test "builder scopes restore both the default and caller's selected repo", %{
      first: a,
      second: b
    } do
      assert {:ok, _} =
               NexBase.from(b, "marks") |> NexBase.insert(%{label: "named"}) |> NexBase.run()

      assert SQLite.get_dynamic_repo() == a.name
      SQLite.put_dynamic_repo(b.name)

      assert {:ok, _} =
               NexBase.from("marks") |> NexBase.insert(%{label: "default"}) |> NexBase.run()

      assert NexBase.stream(NexBase.from(b, "marks")) |> Enum.map(& &1["label"]) |> Enum.sort() ==
               ["named", "second"]

      assert SQLite.get_dynamic_repo() == b.name
      assert rows(a) == [["first"], ["default"]]
      assert rows(b) == [["second"], ["named"]]
    end

    test "errors, exceptions and rollback leave no dynamic repo behind", %{first: a, second: b} do
      assert {:error, _} = NexBase.query(b, "SELECT * FROM missing", [])
      assert SQLite.get_dynamic_repo() == a.name
      assert_raise Exqlite.Error, fn -> NexBase.query!(b, "SELECT * FROM missing", []) end
      assert SQLite.get_dynamic_repo() == a.name
      assert {:error, _} = NexBase.run(NexBase.from(b, "missing"))
      assert SQLite.get_dynamic_repo() == a.name

      assert {:ok, _} =
               NexBase.from(b, "marks")
               |> NexBase.insert(%{label: "discard"})
               |> NexBase.rollback()
               |> NexBase.run()

      assert rows(b) == [["second"]]
      assert SQLite.get_dynamic_repo() == a.name
    end

    test "implicit queries follow a named transaction, explicit nested connections restore it", %{
      first: a,
      second: b
    } do
      assert {:ok, :done} =
               NexBase.transaction(
                 fn ->
                   NexBase.query!("INSERT INTO marks VALUES ('outer')")

                   assert {:ok, :inner} =
                            NexBase.transaction(
                              fn ->
                                NexBase.query!("INSERT INTO marks VALUES ('inner')")
                                :inner
                              end,
                              conn: a
                            )

                   assert {:ok, [%{"label" => "first"}]} =
                            NexBase.from(a, "marks")
                            |> NexBase.eq(:label, "first")
                            |> NexBase.run()

                   assert {:ok, :same} =
                            NexBase.transaction(fn ->
                              assert {:ok, _} =
                                       NexBase.from("marks")
                                       |> NexBase.insert(%{label: "same"})
                                       |> NexBase.run()

                              :same
                            end)

                   :done
                 end,
                 conn: b
               )

      assert SQLite.get_dynamic_repo() == a.name
      assert rows(a) == [["first"], ["inner"]]
      assert rows(b) == [["second"], ["outer"], ["same"]]
    end

    test "business failure rolls back writes and preserves success shapes", %{first: a, second: b} do
      insert = fn -> NexBase.query!("INSERT INTO marks VALUES ('staged')") end

      assert {:error, :audit_failed} =
               NexBase.transaction(
                 fn ->
                   insert.()
                   {:error, :audit_failed}
                 end,
                 conn: b
               )

      assert_raise RuntimeError, "audit_failed", fn ->
        NexBase.transaction(
          fn ->
            insert.()
            raise "audit_failed"
          end,
          conn: b
        )
      end

      assert rows(a) == [["first"]]
      assert rows(b) == [["second"]]
      assert SQLite.get_dynamic_repo() == a.name
      assert {:ok, {:ok, :sent}} = NexBase.transaction(fn -> {:ok, :sent} end)
    end

    test "single empty CSV fields preserve a data row" do
      query = NexBase.from("marks") |> NexBase.csv()
      assert {:ok, "label"} = query |> NexBase.limit(0) |> NexBase.run()

      for value <- ["", nil] do
        NexBase.query!("UPDATE marks SET label = ?", [value])
        assert {:ok, "label\n"} = NexBase.run(query)
      end
    end

    test "GeoJSON preserves unknown property names without interning them" do
      column = "feature_property_#{System.unique_integer([:positive, :monotonic])}"
      NexBase.query!("ALTER TABLE marks ADD COLUMN #{column} INTEGER DEFAULT 9")
      NexBase.query!("ALTER TABLE marks ADD COLUMN geom TEXT DEFAULT '{}'")

      assert {:ok, %{"features" => [%{"geometry" => %{}, "properties" => props}]}} =
               NexBase.from("marks") |> NexBase.geojson() |> NexBase.run()

      assert props == %{"label" => "first", column => 9}
      assert_raise ArgumentError, fn -> String.to_existing_atom(column) end
    end

    test "SQLite preserves literal text, identifiers and comments while binding by number" do
      sql = """
      SELECT '$1', 'it''s $2', $2, $1, $1, 1 AS "$3", 2 AS [x$4], 3 AS `$5`,
        4 AS col$6 /* $7 */ -- $8
      """

      result = NexBase.query!(sql, ["a", "b"])
      assert result.rows == [["$1", "it's $2", "b", "a", "a", 1, 2, 3, 4]]
      assert Enum.drop(result.columns, 5) == ["$3", "x$4", "$5", "col$6"]
      assert NexBase.query!("SELECT ?2, ?1", ["a", "b"]).rows == [["b", "a"]]
      assert NexBase.query!("SELECT ?, ?", ["a", "b"]).rows == [["a", "b"]]
    end
  end

  if System.get_env("NEX_BASE_TEST_POSTGRES_URL") not in [nil, ""] do
    describe "PostgreSQL" do
      setup do
        conn = NexBase.init(url: System.fetch_env!("NEX_BASE_TEST_POSTGRES_URL"), pool_size: 1)
        start_supervised!({NexBase.Repo, conn})

        NexBase.query!(
          "CREATE TEMP TABLE scope_docs AS SELECT n AS id, n % 2 AS grp, 'running tests'::text AS body FROM generate_series(1,100) AS n"
        )

        NexBase.query!("ANALYZE scope_docs")
        %{query: NexBase.from("scope_docs") |> NexBase.schema("pg_temp")}
      end

      test "RPC uses the selected PostgreSQL backend and restores the default" do
        conn = NexBase.init(url: System.fetch_env!("NEX_BASE_TEST_POSTGRES_URL"), pool_size: 1)
        start_supervised!({NexBase.Repo, conn})
        [[first]] = NexBase.query!("SELECT pg_backend_pid()").rows
        [[second]] = NexBase.query!(conn, "SELECT pg_backend_pid()", []).rows
        refute first == second

        assert {:ok, [%{"pg_backend_pid" => ^second}]} =
                 NexBase.rpc("pg_backend_pid", %{}, conn: conn)

        assert {:ok, [%{"pg_backend_pid" => ^first}]} = NexBase.rpc("pg_backend_pid")
      end

      test "planner counts use the selected schema and filter before pagination", %{query: q} do
        for mode <- [:planned, :estimated] do
          assert {:ok, [_], 50} =
                   q
                   |> NexBase.eq(:grp, 1)
                   |> NexBase.limit(1)
                   |> NexBase.count(mode)
                   |> NexBase.run()
        end
      end

      test "EXPLAIN works without flags and full text config is sent as text", %{query: q} do
        assert {:ok, plan} = q |> NexBase.explain() |> NexBase.run()
        assert plan =~ "scope_docs"

        assert {:ok, [_]} =
                 q
                 |> NexBase.text_search(:body, "run", config: "english")
                 |> NexBase.limit(1)
                 |> NexBase.run()
      end
    end
  end
end
