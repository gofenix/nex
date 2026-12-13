defmodule Nex.SharedStateTest do
  use ExUnit.Case, async: false

  # The control channel stays up when distribution between the nodes fails.
  defp peer do
    {:ok, peer, name} =
      :peer.start_link(%{
        name: :peer.random_name(),
        host: ~c"127.0.0.1",
        longnames: true,
        connection: :standard_io,
        args: [~c"+S", ~c"2"]
      })

    :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()])
    :peer.call(peer, Application, :ensure_all_started, [:nex_core])
    :peer.call(peer, System, :put_env, ["SECRET_KEY_BASE", String.duplicate("s", 64)])
    {peer, name}
  end

  defp run(peer, code, bindings \\ []) do
    {result, _} = :peer.call(peer, Code, :eval_string, [code, bindings], 15_000)
    result
  end

  test "two supervised instances share state and never fall back after owner loss" do
    {_, 0} = System.cmd("epmd", ["-daemon"])
    {owner, name} = peer()
    {client, _} = peer()

    for instance <- [owner, client] do
      run(
        instance,
        """
        {:ok, pid} = Nex.Supervisor.start_link(state_node: owner)
        Process.unlink(pid)
        """,
        owner: name
      )
    end

    assert run(client, ":ets.whereis(:nex_store)") == :undefined
    assert run(client, ":ets.whereis(:nex_session_store)") == :undefined

    cookie =
      run(client, """
      Nex.Store.set_page_id("page")
      Nex.Store.put(:count, 0)
      Nex.Session.put(:count, 0)
      Nex.Flash.put(:ok, "saved")
      conn = Plug.Test.conn(:get, "/") |> Nex.Session.persist_to_conn() |> Nex.Cookie.apply_to_conn()
      conn.resp_cookies["_nex_session"].value
      """)

    setup = """
    Nex.Store.set_page_id("page")
    Plug.Test.conn(:get, "/") |> Plug.Test.put_req_cookie("_nex_session", cookie) |> Nex.Session.load_from_conn()
    """

    assert run(owner, setup <> "Nex.Flash.pop_all()", cookie: cookie) == %{ok: "saved"}
    assert run(client, setup <> "Nex.Flash.get(:ok)", cookie: cookie) == nil

    run(client, setup <> ~s|Nex.Flash.put(:info, "once")|, cookie: cookie)

    pops =
      for instance <- [owner, client] do
        Task.async(fn -> run(instance, setup <> "Nex.Flash.pop_all()", cookie: cookie) end)
      end

    assert Enum.sort(Task.await_many(pops)) == [%{}, %{info: "once"}]

    run(owner, setup <> ~s|Nex.Flash.put(:info, "same"); Nex.Flash.put(:old, "discard")|,
      cookie: cookie
    )

    assert run(
             client,
             setup <>
               """
               Nex.Flash.snapshot(Plug.Test.conn(:get, "/"))
               Nex.Flash.put(:info, "same")
               Nex.Flash.consume_snapshot()
               Nex.Flash.pop_all()
               """, cookie: cookie) == %{info: "same"}

    jobs =
      for instance <- [client, owner] do
        Task.async(fn ->
          run(
            instance,
            setup <>
              """
              for _ <- 1..100 do
                Nex.Store.update(:count, 0, &(&1 + 1))
                Nex.Session.update(:count, 0, &(&1 + 1))
              end
              """,
            cookie: cookie
          )
        end)
      end

    Task.await_many(jobs, 20_000)

    assert run(client, setup <> "{Nex.Store.get(:count), Nex.Session.get(:count)}",
             cookie: cookie
           ) == {200, 200}

    run(client, setup <> "Nex.Store.clear_page(\"page\"); Nex.Session.clear()", cookie: cookie)

    assert run(owner, setup <> "{Nex.Store.get(:count), Nex.Session.get(:count)}", cookie: cookie) ==
             {nil, nil}

    :peer.stop(owner)

    assert run(client, """
           try do
             Nex.Store.put(:key, 42)
           rescue
             error in RuntimeError -> Exception.message(error)
           end
           """) =~ "unavailable"

    assert run(
             client,
             setup <>
               """
               try do
                 Nex.Session.put(:key, 42)
               rescue
                 error in RuntimeError -> Exception.message(error)
               end
               """,
             cookie: cookie
           ) =~ "unavailable"

    assert run(client, ":ets.whereis(:nex_store)") == :undefined
    assert run(client, ":ets.whereis(:nex_session_store)") == :undefined
    :peer.stop(client)
  end
end
