defmodule NexBase.RuntimeContractTest do
  use ExUnit.Case, async: false
  alias NexBase, as: DB

  setup do
    previous = Application.get_all_env(:nex_base)
    Application.delete_env(:nex_base, :default_conn)
    conn = NexBase.TestRepo.mem_conn()

    on_exit(fn ->
      for key <- [:default_conn, :repo_config, :adapter, conn.name] do
        case Keyword.fetch(previous, key) do
          {:ok, value} -> Application.put_env(:nex_base, key, value)
          :error -> Application.delete_env(:nex_base, key)
        end
      end
    end)

    DB.query!("CREATE TABLE items (id INTEGER PRIMARY KEY, note TEXT)")
    DB.query!("INSERT INTO items VALUES (1,'original')")
    %{q: DB.from("items")}
  end

  test "row fetches ignore incompatible result formats", %{q: q} do
    for alt <- [DB.csv(q), DB.geojson(q), DB.select(q, "*", head: true), DB.explain(q)] do
      assert %{"id" => 1} = DB.one!(alt)
      assert %{"id" => 1} = DB.maybe_one(alt)
      assert nil == DB.maybe_one(DB.limit(alt, 0))
    end
  end

  test "raw SQLite writes with missing RETURNING metadata fail without committing" do
    for sql <- [
          "INSERT INTO items VALUES (2,'new') RETURNING *",
          "UPDATE items SET note = 'changed' returning id, note",
          "DELETE FROM items RETURNING id"
        ] do
      assert {:error, %ArgumentError{message: msg}} = DB.sql(sql)
      assert msg =~ "column"
      assert DB.query!("SELECT id,note FROM items").rows == [[1, "original"]]
    end

    assert {:ok, %{rows: [[2, "raw"]]}} =
             DB.query("INSERT INTO items VALUES (2,'raw') RETURNING *")

    assert DB.query!("SELECT count(*) FROM items").rows == [[2]]
  end

  test "raw reads do not silently discard rows when Exqlite omits the column names" do
    assert {:error, %ArgumentError{}} = DB.sql("SELECT 'UPDATE' AS verb")
    assert {:ok, [%{"verb" => "update"}]} = DB.sql("SELECT 'update' AS verb")
  end

  test "an ignored RETURNING column error still rolls back the surrounding transaction" do
    assert {:error, :rollback} =
             DB.transaction(fn ->
               assert {:error, %ArgumentError{}} =
                        DB.sql("INSERT INTO items VALUES (2,'new') RETURNING *")

               :ok
             end)

    assert DB.query!("SELECT id FROM items").rows == [[1]]
  end

  test "a nested transaction returning a business error never commits" do
    assert {:error, :fail} =
             DB.transaction(fn ->
               DB.query!("UPDATE items SET note='outer'")

               DB.transaction(fn ->
                 DB.query!("UPDATE items SET note='inner'")
                 {:error, :fail}
               end)
             end)

    assert DB.query!("SELECT note FROM items").rows == [["original"]]
  end

  test "numbered parameters preserve repeated multi-digit slots, escaped quotes and newlines" do
    sql = """
    SELECT $10,$2,$1,$10,'$1''s',1 AS "col""$3",2 AS `col``$4`,
      /* across
      $5 */ $9, -- $2
      $8
    """

    result = DB.query!(sql, Enum.to_list(1..10))
    assert result.rows == [[10, 2, 1, 10, "$1's", 1, 2, 9, 8]]
    assert Enum.slice(result.columns, 5, 2) == ["col\"$3", "col`$4"]
  end
end
