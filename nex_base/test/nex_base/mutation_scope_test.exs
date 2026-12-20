defmodule NexBase.MutationScopeTest do
  use ExUnit.Case, async: false
  alias NexBase, as: DB

  @adapters if System.get_env("NEX_BASE_TEST_POSTGRES_URL") in [nil, ""],
              do: [:sqlite],
              else: [:sqlite, :postgres]

  setup %{adapter: adapter} do
    previous = Application.get_all_env(:nex_base)

    url =
      if adapter == :sqlite,
        do: "sqlite::memory:",
        else: System.fetch_env!("NEX_BASE_TEST_POSTGRES_URL")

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
    tenant = "tenant_#{System.unique_integer([:positive])}"

    if adapter == :sqlite do
      DB.query!(conn, "ATTACH DATABASE ':memory:' AS #{tenant}", [])
    else
      DB.query!(conn, "CREATE SCHEMA #{tenant}", [])

      on_exit(fn ->
        {:ok, pid} = Postgrex.start_link(Ecto.Repo.Supervisor.parse_url(url))
        Postgrex.query!(pid, "DROP SCHEMA #{tenant} CASCADE", [])
        GenServer.stop(pid)
      end)
    end

    DB.query!(
      conn,
      "CREATE TEMP TABLE items (id INTEGER PRIMARY KEY, label TEXT, score INTEGER)",
      []
    )

    DB.query!(conn, "INSERT INTO items VALUES (1,'untouched',0)", [])

    DB.query!(
      conn,
      "CREATE TABLE #{tenant}.items (id INTEGER PRIMARY KEY, label TEXT UNIQUE, score INTEGER DEFAULT 5, rowid INTEGER DEFAULT 1)",
      []
    )

    DB.query!(
      conn,
      "INSERT INTO #{tenant}.items (id,label,score) VALUES (1,'one',11),(2,'two',22),(3,'three',33)",
      []
    )

    %{q: DB.from(conn, "items") |> DB.schema(tenant), conn: conn, tenant: tenant}
  end

  defp untouched(conn),
    do: assert(DB.query!(conn, "SELECT * FROM items", []).rows == [[1, "untouched", 0]])

  for adapter <- @adapters do
    describe "#{adapter}" do
      @describetag adapter: adapter
      test "insert and upsert honor the schema and named projections", %{q: q, conn: conn} do
        assert {:ok, %{count: 1}} = q |> DB.insert(%{id: 4, label: "four"}) |> DB.run()

        assert {:ok, %{data: [%{identifier: 4, score: 5}]}} =
                 q
                 |> DB.eq("id", 4)
                 |> DB.update(%{"label" => "four!"})
                 |> DB.select("identifier:id,score")
                 |> DB.run()

        assert {:ok, %{data: [%{id: 4, score: 8}]}} =
                 q
                 |> DB.upsert(%{"id" => 4, "score" => 8})
                 |> DB.select([:id, :score])
                 |> DB.run()

        assert {:ok, %{count: 0}} =
                 q |> DB.upsert(%{id: 5, label: "four!"}, ignore_duplicates: true) |> DB.run()

        assert {:ok, %{count: 1}} =
                 q
                 |> DB.upsert(%{label: "four!", score: 9, id: 4}, on_conflict: "label")
                 |> DB.run()

        assert [%{"score" => 9}] = q |> DB.eq("id", 4) |> DB.run!()
        untouched(conn)
      end

      test "plain update and delete accept string keys and never hit the default table", %{
        q: q,
        conn: conn
      } do
        assert %{count: 1} = q |> DB.eq("id", 1) |> DB.update(%{"score" => 55}) |> DB.run!()
        assert [%{"score" => 55}] = q |> DB.eq("id", 1) |> DB.run!()
        assert %{count: 1} = q |> DB.eq("score", 55) |> DB.delete() |> DB.run!()
        assert [] = q |> DB.eq(:id, 1) |> DB.run!()
        untouched(conn)
      end

      test "caps use filtered, ordered physical identities independently of read pagination", %{
        q: q,
        conn: conn
      } do
        page =
          q
          |> DB.not_in_list("id", [])
          |> DB.or_filter([{"id", 1}, {"id", 2}, {"id", 3}])
          |> DB.order("score", :desc)
          |> DB.offset(1)

        assert %{data: [%{id: 3}]} =
                 page
                 |> DB.limit(2)
                 |> DB.max_affected(1)
                 |> DB.update(%{"score" => 88})
                 |> DB.select([:id])
                 |> DB.run!()

        assert %{count: 2} =
                 page
                 |> DB.limit(1)
                 |> DB.max_affected(2)
                 |> DB.delete()
                 |> DB.select([:id])
                 |> DB.run!()

        assert [%{"id" => 1}] = DB.run!(q)
        assert %{count: 0} = page |> DB.max_affected(0) |> DB.delete() |> DB.run!()
        untouched(conn)
      end

      test "empty and ambiguous RETURNING enforce cardinality before commit", %{q: q, conn: conn} do
        no_match = q |> DB.eq("id", 99) |> DB.delete() |> DB.select() |> DB.count()
        assert {:ok, nil, 0} = no_match |> DB.maybe_single() |> DB.run()
        assert {:error, %RuntimeError{}} = no_match |> DB.single() |> DB.run()
        assert {:ok, %{count: 0}, 0} = DB.run(no_match)

        assert {:error, %RuntimeError{}} =
                 q |> DB.update(%{score: 0}) |> DB.select() |> DB.single() |> DB.run()

        assert {:error, %RuntimeError{}} =
                 q |> DB.delete() |> DB.select() |> DB.maybe_single() |> DB.run()

        assert {:error, %RuntimeError{}} =
                 q |> DB.insert([%{id: 4}, %{id: 5}]) |> DB.select() |> DB.single() |> DB.run()

        assert [%{"score" => 11}, %{"score" => 22}, %{"score" => 33}] =
                 q |> DB.order(:id) |> DB.run!()

        untouched(conn)
      end

      test "mixed bulk keys preserve column defaults and roll back a failing batch", %{
        q: q,
        conn: conn
      } do
        rows = [%{id: 4, score: nil}, %{"id" => 5, "score" => 12}]

        assert %{data: [%{score: 5}, %{score: 12}]} =
                 q |> DB.insert(rows, default_to_null: false) |> DB.select([:score]) |> DB.run!()

        assert {:error, _} =
                 q
                 |> DB.insert([%{id: 6}, %{id: 5, score: 1}], default_to_null: false)
                 |> DB.run()

        assert [] = q |> DB.eq("id", 6) |> DB.run!()
        untouched(conn)
      end

      test "arbitrary projection names are never interned as atoms", %{q: q} do
        name = "dynamic_#{System.unique_integer([:positive])}"

        assert %{data: [%{^name => 1}]} =
                 q
                 |> DB.eq(:id, 1)
                 |> DB.update(%{score: 1})
                 |> DB.select(["id AS #{name}"])
                 |> DB.run!()

        assert_raise ArgumentError, fn -> String.to_existing_atom(name) end
      end

      test "empty pattern alternatives never broaden reads or writes", %{q: q, conn: conn} do
        for filter <- [&DB.like_any_of/3, &DB.ilike_any_of/3] do
          none = filter.(q, "label", [])
          assert [] = DB.run!(none)
          assert %{count: 0} = none |> DB.update(%{score: 9}) |> DB.run!()
          assert %{count: 0} = none |> DB.max_affected(1) |> DB.delete() |> DB.run!()
        end

        assert {:error, %ArgumentError{}} =
                 q |> DB.filter(:label, :invalid, "%") |> DB.delete() |> DB.run()

        assert [%{"score" => 11}, %{"score" => 22}, %{"score" => 33}] =
                 q |> DB.order(:id) |> DB.run!()

        untouched(conn)
      end

      test "default upsert resolves the full primary key and respects explicit targets", %{
        conn: conn,
        tenant: tenant
      } do
        DB.query!(
          conn,
          "CREATE TABLE #{tenant}.pairs (a INTEGER, b INTEGER, v TEXT, PRIMARY KEY (b, a))",
          []
        )

        q = DB.from(conn, "pairs") |> DB.schema(tenant)

        assert %{count: 2} =
                 q
                 |> DB.upsert([%{a: 1, b: 1, v: "first"}, %{a: 1, b: 2, v: "second"}])
                 |> DB.run!()

        assert %{count: 1} = q |> DB.upsert(%{"a" => 1, "b" => 2, "v" => "changed"}) |> DB.run!()
        assert [%{"v" => "first"}, %{"v" => "changed"}] = q |> DB.order(:b) |> DB.run!()

        assert {:error, _} =
                 q |> DB.upsert(%{a: 1, b: 1, v: "wrong"}, on_conflict: "a") |> DB.run()
      end

      test "default-only upserts use database defaults", %{
        conn: conn,
        tenant: tenant,
        adapter: adapter
      } do
        key = if adapter == :sqlite, do: "INTEGER PRIMARY KEY", else: "SERIAL PRIMARY KEY"

        DB.query!(
          conn,
          "CREATE TABLE #{tenant}.defaults (id #{key}, v TEXT DEFAULT 'created')",
          []
        )

        q = DB.from(conn, "defaults") |> DB.schema(tenant)

        assert %{data: [%{id: 1, v: "created"}, %{id: 2, v: "created"}]} =
                 q
                 |> DB.upsert([%{v: nil}, %{}], default_to_null: false)
                 |> DB.select([:id, :v])
                 |> DB.run!()
      end
    end
  end

  @tag adapter: :sqlite
  test "SQLite write predicates do not approximate array or full text search", %{q: q} do
    for filter <- [
          DB.contains(q, :label, ["%"]),
          DB.contained_by(q, :label, ["one"]),
          DB.overlaps(q, :label, ["one"]),
          DB.fts(q, :label, "%")
        ] do
      assert {:error, %ArgumentError{}} = filter |> DB.delete() |> DB.run()

      assert {:error, %ArgumentError{}} =
               filter |> DB.max_affected(2) |> DB.update(%{score: 0}) |> DB.run()
    end

    assert [%{"score" => 11}, %{"score" => 22}, %{"score" => 33}] =
             q |> DB.order(:id) |> DB.run!()
  end

  @tag adapter: :sqlite
  test "SQLite boolean predicates, timestamps and blob values round trip", %{
    conn: conn,
    tenant: tenant
  } do
    DB.query!(conn, "CREATE TABLE #{tenant}.flags (flag INTEGER, stamp TEXT, bytes BLOB)", [])
    q = DB.from(conn, "flags") |> DB.schema(tenant)
    bytes = <<0, 255, 1>>

    assert %{count: 1} =
             q
             |> DB.insert(%{flag: true, stamp: ~N[2026-01-01 01:00:00], bytes: {:blob, bytes}})
             |> DB.run!()

    assert [%{"flag" => 1, "stamp" => "2026-01-01T01:00:00", "bytes" => ^bytes}] =
             q |> DB.is(:flag, true) |> DB.run!()

    assert %{count: 1} = q |> DB.eq("flag", true) |> DB.update(%{"flag" => false}) |> DB.run!()
    assert [%{"flag" => 0}] = q |> DB.eq(:flag, false) |> DB.run!()
  end

  if :postgres in @adapters do
    @tag adapter: :postgres
    test "PostgreSQL ranges use the correct side for both query and mutation", %{
      conn: conn,
      tenant: tenant
    } do
      DB.query!(
        conn,
        "CREATE TABLE #{tenant}.spans (id UUID PRIMARY KEY, span int4range, v INTEGER)",
        []
      )

      q = DB.from(conn, "spans") |> DB.schema(tenant)
      first = Ecto.UUID.bingenerate()
      second = Ecto.UUID.bingenerate()

      span = fn lo, hi ->
        %Postgrex.Range{lower: lo, upper: hi, lower_inclusive: true, upper_inclusive: false}
      end

      assert %{count: 2} =
               q
               |> DB.insert([%{id: first, span: span.(1, 5)}, %{id: second, span: span.(4, 9)}])
               |> DB.run!()

      mid = span.(2, 7)
      assert [%{"id" => ^first}] = q |> DB.range_lte("span", mid) |> DB.run!()
      assert [%{"id" => ^second}] = q |> DB.range_gte(:span, mid) |> DB.run!()

      assert %{data: [%{id: ^first}]} =
               q
               |> DB.range_lte("span", mid)
               |> DB.update(%{v: 3})
               |> DB.select([:id])
               |> DB.run!()

      assert %{count: 1} =
               q
               |> DB.eq("id", second)
               |> DB.range_gte(:span, mid)
               |> DB.max_affected(1)
               |> DB.delete()
               |> DB.run!()
    end
  end
end
