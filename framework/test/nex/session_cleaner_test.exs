defmodule Nex.SessionCleanerTest do
  use ExUnit.Case, async: false

  setup do
    pid = start_supervised!(Nex.SessionCleaner, restart: :temporary)
    %{cleaner: pid}
  end

  defp send_and_wait(pid, message) do
    send(Nex.SessionCleaner, message)
    # The same sender's system request follows the message in the cleaner's mailbox.
    :sys.get_state(pid)
    assert Process.whereis(Nex.SessionCleaner) == pid
  end

  describe "Nex.SessionCleaner" do
    test "starts and runs", %{cleaner: pid} do
      assert Process.whereis(Nex.SessionCleaner) == pid
      assert Process.alive?(pid)
    end

    test "handles cleanup message", %{cleaner: pid} do
      send_and_wait(pid, :cleanup)
    end

    test "handles arbitrary info messages", %{cleaner: pid} do
      send_and_wait(pid, :some_unknown_message)
    end

    test "handles tuple info messages", %{cleaner: pid} do
      send_and_wait(pid, {:some, :tuple})
    end

    test "handles pid info messages", %{cleaner: pid} do
      send_and_wait(pid, self())
    end

    test "module is loaded with GenServer behavior" do
      assert Code.ensure_loaded?(Nex.SessionCleaner)
      assert function_exported?(Nex.SessionCleaner, :start_link, 1)
      assert function_exported?(Nex.SessionCleaner, :init, 1)
      assert function_exported?(Nex.SessionCleaner, :handle_info, 2)
    end

    test "cleanup removes expired session entries", %{cleaner: pid} do
      Nex.Session.ensure_table()
      assert :ets.info(:nex_session_store, :owner) == self()

      now = System.system_time(:millisecond)
      expired = {"expired_sess", %{key: "value"}, now - 1_000_000}
      fresh = {"fresh_sess", %{key: "value"}, now + 1_000_000}
      :ets.insert(:nex_session_store, [expired, fresh])

      send_and_wait(pid, :cleanup)

      assert :ets.lookup(:nex_session_store, "expired_sess") == []
      assert :ets.lookup(:nex_session_store, "fresh_sess") == [fresh]
    end

    test "handles missing session table gracefully", %{cleaner: pid} do
      assert :ets.whereis(:nex_session_store) == :undefined
      send_and_wait(pid, :cleanup)
      assert :ets.whereis(:nex_session_store) == :undefined
    end
  end
end
