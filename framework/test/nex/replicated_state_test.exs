defmodule Nex.ReplicatedStateTest do
  use ExUnit.Case, async: false

  defp peer(dir) do
    {:ok, pid, name} =
      :peer.start_link(%{
        name: :peer.random_name(),
        host: ~c"127.0.0.1",
        longnames: true,
        connection: :standard_io,
        args: [~c"+S", ~c"2"]
      })

    :ok = :peer.call(pid, :code, :add_paths, [:code.get_path()])
    :peer.call(pid, Application, :ensure_all_started, [:elixir])

    :peer.call(pid, Application, :put_env, [
      :mnesia,
      :dir,
      String.to_charlist(Path.join(dir, Atom.to_string(name))),
      [persistent: true]
    ])

    {pid, name}
  end

  defp run(pid, code, bindings \\ []) do
    {value, _} = :peer.call(pid, Code, :eval_string, [code, bindings], 20_000)
    value
  end

  defp await_replicas(pid, count) do
    assert Enum.any?(1..100, fn _ ->
             Process.sleep(50)

             length(
               :peer.call(pid, :mnesia, :table_info, [:nex_replicated_state, :active_replicas])
             ) == count
           end)
  end

  @tag :tmp_dir
  test "three replicas serialize updates, survive one loss and reject minority access", %{
    tmp_dir: dir
  } do
    {_, 0} = System.cmd("epmd", ["-daemon"])
    peers = for _ <- 1..3, do: peer(dir)
    [{a, _}, {b, _}, {c, _}] = peers
    nodes = Enum.map(peers, &elem(&1, 1))

    for {pid, name} <- peers, other <- nodes, name != other do
      assert true == :peer.call(pid, Node, :connect, [other])
    end

    assert :ok == :peer.call(a, :mnesia, :create_schema, [nodes])

    for {pid, _} <- peers do
      assert {:ok, _} = :peer.call(pid, Application, :ensure_all_started, [:nex_core])
      assert {:ok, _} = :peer.call(pid, Application, :ensure_all_started, [:mnesia])
    end

    assert :ok == :peer.call(a, Nex.ReplicatedState, :provision!, [nodes])

    assert {:atomic, :ok} =
             :peer.call(a, :mnesia, :change_table_majority, [:nex_replicated_state, false])

    assert run(a, """
           try do
             Nex.ReplicatedState.validate!()
           rescue
             e in RuntimeError -> Exception.message(e)
           end
           """) =~ "majority"

    assert {:atomic, :ok} =
             :peer.call(a, :mnesia, :change_table_majority, [:nex_replicated_state, true])

    for {pid, _} <- peers do
      run(pid, """
      {:ok, supervisor} = Nex.Supervisor.start_link(state_node: :mnesia)
      Process.unlink(supervisor)
      """)
    end

    increments =
      for {pid, _} <- peers do
        Task.async(fn ->
          run(pid, """
          Nex.Store.set_page_id("page")
          for _ <- 1..20, do: Nex.Store.update(:count, 0, &(&1 + 1))
          """)
        end)
      end

    assert increments |> Task.await_many(25_000) |> List.flatten() |> Enum.sort() ==
             Enum.to_list(1..60)

    run(a, """
    Process.put(:nex_session_id, "page")
    Nex.Session.put(:count, 99)
    """)

    :peer.stop(a)
    await_replicas(b, 2)

    assert {61, 99} ==
             run(b, """
             Nex.Store.set_page_id("page")
             Process.put(:nex_session_id, "page")
             {Nex.Store.update(:count,0,&(&1+1)),Nex.Session.get(:count)}
             """)

    assert 61 == run(c, ~S|Nex.Store.set_page_id("page"); Nex.Store.get(:count)|)

    run(c, """
    Nex.Store.clear_page("page")
    Process.put(:nex_session_id, "page")
    Nex.Session.clear()
    """)

    assert {nil, nil} ==
             run(b, """
             Nex.Store.set_page_id("page")
             Process.put(:nex_session_id, "page")
             {Nex.Store.get(:count),Nex.Session.get(:count)}
             """)

    run(b, """
    for id <- ["expired","sweep"] do
      Nex.StateTable.change(:nex_store,id,-1,fn _ -> {:write,%{key: 1},:ok} end)
    end
    """)

    assert {nil, 1} ==
             run(c, """
             Nex.Store.set_page_id("expired")
             {Nex.Store.get(:key),Nex.StateTable.cleanup_expired(:nex_store)}
             """)

    run(b, "Nex.Store.put(:key, 42)")
    :peer.stop(c)
    await_replicas(b, 1)

    for operation <- ["Nex.Store.get(:key)", "Nex.Store.put(:key, 0)"] do
      assert run(b, """
             try do
               #{operation}
             rescue
               e in RuntimeError -> Exception.message(e)
             end
             """) =~ "no_majority"
    end

    :peer.stop(b)
  end
end
