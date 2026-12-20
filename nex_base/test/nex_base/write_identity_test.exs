defmodule NexBase.WriteIdentityTest do
  use ExUnit.Case, async: false
  alias NexBase, as: DB

  setup do
    conn = NexBase.TestRepo.mem_conn()

    DB.query!(
      conn,
      "CREATE TABLE users (ID INTEGER PRIMARY KEY, Name TEXT COLLATE NOCASE UNIQUE)",
      []
    )

    DB.query!(conn, "INSERT INTO users VALUES (1,'Alpha'),(2,'Beta')", [])
    %{conn: conn, q: DB.from(conn, "users")}
  end

  test "conflict columns are never reassigned through another casing", %{q: q} do
    assert %{count: 0} = q |> DB.upsert(%{id: 1}, on_conflict: "ID") |> DB.run!()
    assert %{count: 0} = q |> DB.upsert(%{id: 1}) |> DB.run!()
    assert %{count: 0} = q |> DB.upsert(%{name: "ALPHA"}, on_conflict: "Name") |> DB.run!()
    assert [%{"Name" => "Alpha"}] = q |> DB.eq(:id, 1) |> DB.run!()
  end

  test "ambiguous duplicate keys are rejected before any write", %{q: q} do
    for mutation <- [
          DB.update(q, %{"Name" => "X", name: "Y"}),
          DB.insert(q, %{"ID" => 3, id: 4}),
          DB.upsert(q, %{"Name" => "Z", name: "T", id: 1})
        ] do
      assert {:error, %ArgumentError{}} = DB.run(mutation)
    end

    assert [%{"Name" => "Alpha"}, %{"Name" => "Beta"}] = q |> DB.order(:id) |> DB.run!()
  end

  test "mixed-case bulk keys map to the same columns without folding Unicode identifiers", %{
    q: q,
    conn: conn
  } do
    assert %{count: 2} =
             q |> DB.insert([%{id: 3, name: "C"}, %{"ID" => 4, "Name" => "D"}]) |> DB.run!()

    assert [%{"Name" => "C"}, %{"Name" => "D"}] = q |> DB.gt(:id, 2) |> DB.order(:id) |> DB.run!()
    DB.query!(conn, "CREATE TABLE accents (\"É\" TEXT, \"é\" TEXT)", [])

    assert %{count: 1} =
             conn |> DB.from("accents") |> DB.insert(%{"É" => "u", "é" => "l"}) |> DB.run!()

    assert [%{"É" => "u", "é" => "l"}] = conn |> DB.from("accents") |> DB.run!()
  end

  test "no row identity and typo in RETURNING fail closed", %{conn: conn, q: q} do
    DB.query!(conn, "CREATE TABLE hidden (id INTEGER PRIMARY KEY) WITHOUT ROWID", [])
    DB.query!(conn, "INSERT INTO hidden VALUES (1),(2)", [])
    hidden = DB.from(conn, "hidden")
    assert {:error, _} = hidden |> DB.max_affected(1) |> DB.delete() |> DB.run()
    assert length(DB.run!(hidden)) == 2
    assert {:error, _} = q |> DB.eq("id", 1) |> DB.delete() |> DB.select(["typo"]) |> DB.run()
    assert length(DB.run!(q)) == 2
  end

  defmodule MissingMetadata do
    alias NexBase.Repo.SQLite
    defdelegate put_dynamic_repo(name), to: SQLite
    defdelegate transaction(fun), to: SQLite
    defdelegate rollback(reason), to: SQLite

    # Exercise a real write and its real transaction. Inject only a missing
    # column in the fallback metadata, which is read after the statement.
    def query!("PRAGMA " <> _ = sql, args) do
      result = SQLite.query!(sql, args)
      %{result | rows: tl(result.rows)}
    end

    def query!(sql, args), do: %{SQLite.query!(sql, args) | columns: nil}
  end

  test "a failed RETURNING metadata fallback rolls back the write", %{conn: conn, q: q} do
    injected = DB.from(%{conn | repo_module: MissingMetadata}, "users")

    assert {:error, %ArgumentError{message: "Result column count" <> _}} =
             injected |> DB.delete() |> DB.select() |> DB.run()

    assert length(DB.run!(q)) == 2
  end

  if System.get_env("NEX_BASE_TEST_POSTGRES_URL") not in [nil, ""] do
    test "PostgreSQL distinguishes quoted names that differ only in case" do
      previous = Application.get_all_env(:nex_base)
      pg = DB.init(url: System.fetch_env!("NEX_BASE_TEST_POSTGRES_URL"), pool_size: 1)

      on_exit(fn ->
        for key <- [pg.name, :default_conn, :repo_config, :adapter, NexBase.Repo.Postgres] do
          case Keyword.fetch(previous, key) do
            {:ok, value} -> Application.put_env(:nex_base, key, value)
            :error -> Application.delete_env(:nex_base, key)
          end
        end
      end)

      start_supervised!({NexBase.Repo, pg}, id: :case_sensitive_repo)
      DB.query!(pg, ~s|CREATE TEMP TABLE mixed ("ID" int PRIMARY KEY, id int)|, [])
      target = DB.from(pg, "mixed")
      assert %{count: 1} = target |> DB.insert(%{"ID" => 1, id: 2}) |> DB.run!()
      assert %{count: 1} = target |> DB.upsert(%{"ID" => 1, id: 3}) |> DB.run!()
      assert [%{"ID" => 1, "id" => 3}] = DB.run!(target)
    end
  end
end
