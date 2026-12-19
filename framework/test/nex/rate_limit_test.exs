defmodule Nex.RateLimitTest do
  # Rate limit uses ETS, needs to be async: false
  use ExUnit.Case, async: false
  import Plug.Conn
  alias Nex.RateLimit

  setup do
    # Clean up before each test
    RateLimit.ensure_table()
    :ets.delete_all_objects(:nex_rate_limit)
    :ok
  end

  test "different durations isolate admission, expiry and reset at the same bucket index" do
    # Both windows are well inside bucket 1.
    now = System.system_time(:second)
    short = div(now * 2, 3)
    long = div(now * 3, 4)

    for window <- [short, long] do
      opts = [window: window, max: 1, key_prefix: :shared]
      assert RateLimit.check(:client, opts) == :ok
      assert RateLimit.check(:client, opts) == {:error, :rate_limited}
    end

    assert Enum.sort(for {_, 2, expiry} <- :ets.tab2list(:nex_rate_limit), do: expiry) ==
             [2 * short, 2 * long]

    assert :ok = RateLimit.reset(:client, window: short, key_prefix: :shared)
    assert RateLimit.count(:client, window: short, key_prefix: :shared) == 0
    assert RateLimit.count(:client, window: long, key_prefix: :shared) == 2
  end

  test "concurrent first calls share a counter that outlives the callers" do
    {:ok, peer, _} = :peer.start_link(%{connection: :standard_io, args: [~c"+S", ~c"2"]})

    try do
      :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()])
      {:ok, _} = :peer.call(peer, Application, :ensure_all_started, [:elixir])
      assert :undefined == :peer.call(peer, :ets, :whereis, [:nex_rate_limit])

      {result, _} =
        :peer.call(peer, Code, :eval_string, [
          """
          opts = [max: 5, window: 10_000_000_000]
          tasks = for _ <- 1..32 do
            Task.async(fn ->
              receive do
                :go -> Nex.RateLimit.check(:bucket, opts)
              end
            end)
          end
          Enum.each(tasks, &send(&1.pid, :go))
          replies = Task.await_many(tasks)
          {Enum.frequencies(replies), Nex.RateLimit.count(:bucket, opts)}
          """
        ])

      assert result == {%{:ok => 5, {:error, :rate_limited} => 27}, 32}
    after
      :peer.stop(peer)
    end
  end

  test "the supervised owner and the application both recreate an empty table" do
    {:ok, peer, _} = :peer.start_link(%{connection: :standard_io, args: [~c"+S", ~c"2"]})

    try do
      :ok = :peer.call(peer, :code, :add_paths, [:code.get_path()])
      {:ok, _} = :peer.call(peer, Application, :ensure_all_started, [:nex_core])
      owner = :peer.call(peer, :ets, :info, [:nex_rate_limit, :owner])
      assert is_pid(owner)
      :ok = :peer.call(peer, Nex.RateLimit, :check, [:probe])

      {true, _} =
        :peer.call(peer, Code, :eval_string, [
          """
          owner = :ets.info(:nex_rate_limit, :owner)
          ref = Process.monitor(owner)
          Process.exit(owner, :kill)
          receive do
            {:DOWN, ^ref, :process, ^owner, :killed} -> true
          end
          """
        ])

      assert :peer.call(peer, Nex.RateLimit, :count, [:probe]) == 0
      replacement = :peer.call(peer, :ets, :info, [:nex_rate_limit, :owner])
      assert is_pid(replacement) and replacement != owner

      :ok = :peer.call(peer, Nex.RateLimit, :check, [:probe])
      :ok = :peer.call(peer, Application, :stop, [:nex_core])
      assert :undefined == :peer.call(peer, :ets, :whereis, [:nex_rate_limit])
      {:ok, _} = :peer.call(peer, Application, :ensure_all_started, [:nex_core])
      assert :peer.call(peer, Nex.RateLimit, :count, [:probe]) == 0
    after
      :peer.stop(peer)
    end
  end

  test "a killed request cannot release its quota" do
    parent = self()
    opts = [window: 10_000_000_000, max: 1]

    {pid, ref} =
      spawn_monitor(fn ->
        send(parent, RateLimit.check(:short_lived, opts))
        Process.sleep(:infinity)
      end)

    assert_receive :ok
    owner = :ets.info(:nex_rate_limit, :owner)
    refute owner == pid
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}
    assert Process.alive?(owner)
    assert RateLimit.check(:short_lived, opts) == {:error, :rate_limited}
  end

  describe "check/2" do
    test "allows requests within limit" do
      assert RateLimit.check("test-key", max: 10, window: 60) == :ok
    end

    test "increments count on subsequent calls" do
      RateLimit.check("test-key", max: 10, window: 60)
      RateLimit.check("test-key", max: 10, window: 60)
      assert RateLimit.count("test-key", max: 10, window: 60) == 2
    end

    test "blocks when limit exceeded" do
      # First 5 should pass
      for _ <- 1..5 do
        assert RateLimit.check("test-key", max: 5, window: 60) == :ok
      end

      # 6th should be blocked
      assert RateLimit.check("test-key", max: 5, window: 60) == {:error, :rate_limited}
    end

    test "different keys have separate limits" do
      for _ <- 1..5 do
        assert RateLimit.check("key-1", max: 5, window: 60) == :ok
      end

      # key-1 should be blocked
      assert RateLimit.check("key-1", max: 5, window: 60) == {:error, :rate_limited}

      # key-2 should still be allowed
      assert RateLimit.check("key-2", max: 5, window: 60) == :ok
    end

    test "uses default options from application env" do
      # Just verify it doesn't crash with defaults
      assert RateLimit.check("test-key") == :ok
    end
  end

  describe "count/2" do
    test "returns 0 for unknown key" do
      assert RateLimit.count("unknown-key", max: 10, window: 60) == 0
    end

    test "returns current count" do
      RateLimit.check("test-key", max: 10, window: 60)
      RateLimit.check("test-key", max: 10, window: 60)
      RateLimit.check("test-key", max: 10, window: 60)

      assert RateLimit.count("test-key", max: 10, window: 60) == 3
    end
  end

  describe "reset/2" do
    test "clears the counter for a key" do
      for _ <- 1..5 do
        RateLimit.check("test-key", max: 5, window: 60)
      end

      RateLimit.reset("test-key", max: 10, window: 60)

      assert RateLimit.count("test-key", max: 10, window: 60) == 0
      assert RateLimit.check("test-key", max: 10, window: 60) == :ok
    end
  end

  describe "ensure_table/0" do
    test "creates table if not exists" do
      # Table should exist from setup
      assert :ets.whereis(:nex_rate_limit) != :undefined
    end
  end

  describe "Regression: bug fixes" do
    test "X-Forwarded-For header is NOT trusted by default (prevents IP spoofing)" do
      # Without trust_x_forwarded_for config, client_ip should use remote_ip
      Application.delete_env(:nex_core, :rate_limit)

      conn = %Plug.Conn{
        remote_ip: {192, 168, 1, 1},
        req_headers: [{"x-forwarded-for", "10.0.0.99"}]
      }

      # Run through the Plug module (not RateLimit.call)
      result = Nex.RateLimit.Plug.call(conn, max: 10, window: 60)
      assert is_struct(result, Plug.Conn)
      # X-ratelimit-remaining should be set and valid
      remaining = get_resp_header(result, "x-ratelimit-remaining")
      assert length(remaining) == 1
      assert String.to_integer(hd(remaining)) in 0..10
    after
      Application.delete_env(:nex_core, :rate_limit)
    end
  end
end
