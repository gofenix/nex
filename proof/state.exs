defmodule NexStateProofTest do
  use ExUnit.Case
  use Lynx.Case

  laws "row and message contracts" do
    cutoff(&Nex.Store.cleanup_expired/0)
    cutoff(&Nex.Store.schedule_cleanup/0)
    cutoff(&Nex.SessionCleaner.cleanup_expired/0)
    cutoff(&Nex.SessionCleaner.schedule_cleanup/0)

    law(ignore_cleaner_message(state),
      ensures: Nex.SessionCleaner.handle_info(:other, state) === {:noreply, state},
      proof:
        ~LEAN"simp [«ignore_cleaner_message:ensures/1», Elixir.Nex.SessionCleaner.«handle_info/2»]"
    )

    law(empty_data(id),
      ensures: Nex.StateTable.data(nil) === Nex.StateTable.data({id, %{}, 0}),
      proof: ~LEAN"rfl"
    )

    law(payload(id, data, expiry),
      ensures: Nex.StateTable.data({id, data, expiry}) === data,
      proof: ~LEAN"simp [«payload:ensures/3», Elixir.Nex.StateTable.«data/1»]"
    )

    law(ignore_message(state),
      ensures: Nex.Store.handle_info(:other, state) === {:noreply, state},
      proof: ~LEAN"simp [«ignore_message:ensures/1», Elixir.Nex.Store.«handle_info/2»]"
    )
  end

  defp isolate do
    Nex.Store.set_page_id(:parent)
    parent = self()

    spawn(fn ->
      Nex.Store.set_page_id(:child)
      send(parent, Nex.Store.get_page_id())
    end)

    receive do
      id -> id === :child and Nex.Store.get_page_id() === :parent
    end
  end

  defp clear_session do
    Process.put(:nex_session_id, :one)
    Process.put(:nex_session_dirty, true)
    Process.put(:nex_flash_snapshot, {%{info: :one}, %{info: 1}})
    Nex.Store.set_page_id(:page)
    Nex.Session.clear_process_state()

    Nex.Session.session_id() === nil and Process.get(:nex_session_dirty) === nil and
      Process.get(:nex_flash_snapshot) === nil and Nex.Store.get_page_id() === :page
  end

  laws "process dictionary" do
    cutoff(&Nex.Utils.generate_hex/1)
    cutoff(&Nex.Session.get/2)
    law(isolation, ensures: isolate(), proof: ~LEAN"lynx_check (depth := 3)")
    law(session_cleanup, ensures: request_cleanup(), proof: ~LEAN"lynx_check (depth := 4)")
  end

  defp request_cleanup do
    Process.put(:nex_flash_snapshot, {%{info: :parent}, %{info: 1}})
    parent = self()

    spawn(fn ->
      Process.put(:nex_flash_snapshot, {%{info: :child}, %{info: 2}})
      own = Nex.Flash.get(:info) === :child and Nex.Flash.get(:info) === :child
      send(parent, own and clear_session())
    end)

    receive do
      result -> result and Nex.Flash.get(:info) === :parent and Nex.Session.session_id() === nil
    end
  end

  # Compile the private ETS branch verbatim without the application environment dispatcher.
  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/state_table.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  [lookup] = Enum.filter(body, &match?({:defp, _, [{:lookup_ets, _, _}, _]}, &1))
  Code.eval_quoted(lookup, [], __ENV__)

  def read do
    t = :ets.new(:rows, [:set, :public])
    :ets.insert(t, {:k, :old, 9})
    result = lookup_ets(t, :k, 9)
    result === nil and :ets.lookup(t, :k) === []
  end

  defp refresh do
    t = :ets.new(:rows, [:set, :public])
    :ets.insert(t, {:k, :old, 9})
    parent = self()

    spawn(fn ->
      :ets.insert(t, {:k, :fresh, 10})
      send(parent, :done)
    end)

    result = lookup_ets(t, :k, 9)

    receive do
      :done ->
        (result === nil or result === {:k, :fresh, 10}) and
          :ets.lookup(t, :k) === [{:k, :fresh, 10}]
    end
  end

  laws "read" do
    law(concurrent_refresh, ensures: refresh(), proof: ~LEAN"lynx_check (depth := 3)")
    law(ttl, ensures: read(), proof: ~LEAN"lynx_check")
  end

  # Substitute an explicit clock at the single read in bucket_key/3.
  {:defmodule, _, [_, [do: {:__block__, _, rate_body}]]} =
    Path.expand("../framework/lib/nex/rate_limit.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()
    |> elem(2)
    |> hd()

  [{:defp, _, [{:bucket_key, _, args}, [do: key_expr]]}] =
    Enum.filter(rate_body, &match?({:defp, _, [{:bucket_key, _, _}, _]}, &1))

  clock = Macro.var(:seconds, nil)

  {expr, 1} =
    Macro.prewalk(key_expr, 0, fn
      {{:., _, [{:__aliases__, _, [:System]}, :system_time]}, _, [:second]}, n -> {clock, n + 1}
      ast, n -> {ast, n}
    end)

  Code.eval_quoted({:defp, [], [{:bucket_at, [], args ++ [clock]}, [do: expr]]}, [], __ENV__)

  laws "fixed window counterexample" do
    law(boundary(prefix, key),
      ensures:
        bucket_at(prefix, key, 60, 59) === {prefix, key, 60, 0} and
          bucket_at(prefix, key, 60, 60) === {prefix, key, 60, 1} and
          bucket_at(prefix, key, 61, 120) === {prefix, key, 61, 1} and
          bucket_at(prefix, key, 90, 120) === {prefix, key, 90, 1},
      proof: ~LEAN"simp [«boundary:ensures/2», «bucket_at/4»]"
    )
  end

  {:defmodule, _, [_, [do: {:__block__, _, flash_body}]]} =
    Path.expand("../framework/lib/nex/flash.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  # Evaluate just the eligibility condition of the private removal loop.
  {_, [predicate]} =
    Macro.prewalk(flash_body, [], fn
      {:for, _, [{:<-, _, [{:key, _, _}, _]}, test, [do: {:key, _, _}]]} = ast, acc ->
        {ast, [test | acc]}

      ast, acc ->
        {ast, acc}
    end)

  args = Enum.map([:expected, :key, :versions], &Macro.var(&1, nil))
  Code.eval_quoted({:defp, [], [{:eligible, [], args}, [do: predicate]]}, [], __ENV__)

  laws "flash versioning" do
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    law(stale(other),
      ensures: eligible(%{info: 1}, :info, %{info: 2, error: other}) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(current(other),
      ensures: eligible(%{info: 2}, :info, %{info: 2, error: other}) === true,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )

    law(all(key, versions),
      ensures: eligible(:all, key, versions),
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )
  end
end
