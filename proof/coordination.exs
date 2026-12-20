defmodule NexCoordinationProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  define = fn name, args, expr ->
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: expr]]}, [], __ENV__)
  end

  vars = fn names -> Enum.map(names, &Macro.var(&1, nil)) end

  # Require the same bindings as the transaction before injecting the table snapshot.
  {_, [predicate]} =
    Macro.prewalk(source.(:replicated_state), [], fn
      {:__block__, _,
       [
         {:=, _, [{:active, _, _}, {:info, _, [:active_replicas]}]},
         {:=, _, [{:replicas, _, _}, {:info, _, [:disc_copies]}]},
         {:unless, _, [test, [do: {{:., _, [:mnesia, :abort]}, _, [:no_majority]}]]},
         {{:., _, [{:operation, _, _}]}, _, []}
       ]} = ast,
      acc ->
        {ast, [test | acc]}

      ast, acc ->
        {ast, acc}
    end)

  {gate, 4} =
    Macro.prewalk(predicate, 0, fn
      {:info, _, [item]}, n -> {Macro.var(item, nil), n + 1}
      {:node, _, []}, n -> {Macro.var(:local, nil), n + 1}
      ast, n -> {ast, n}
    end)

  define.(
    :admit,
    vars.([:majority, :local, :active, :replicas, :ram_copies, :disc_only_copies]),
    gate
  )

  laws "quorum" do
    cutoff(&Enumerable.member?/2)

    law(quorum(node, a, d, r, o),
      requires: length(a) >= 0 and length(d) >= 0 and length(r) >= 0 and length(o) >= 0,
      ensures:
        admit(true, node, a, d, r, o) ===
          (length(d) > 2 and length(a) > length(d) + length(r) + length(o) - length(a) and
             :lists.member(node, a)),
      proof: ~LEAN"""
      cases ha : Erlang.erlang.«length/1» a
      case error => simp [«quorum:requires/5», ha] at requires
      obtain ⟨as, rfl, rfl⟩ := Erlang.erlang.«length/1_eq_ok».mp ha
      cases hd : Erlang.erlang.«length/1» d
      case error => simp [«quorum:requires/5», hd] at requires
      obtain ⟨ds, rfl, rfl⟩ := Erlang.erlang.«length/1_eq_ok».mp hd
      cases hr : Erlang.erlang.«length/1» r
      case error => simp [«quorum:requires/5», hr] at requires
      obtain ⟨rs, rfl, rfl⟩ := Erlang.erlang.«length/1_eq_ok».mp hr
      cases ho : Erlang.erlang.«length/1» o
      case error => simp [«quorum:requires/5», ho] at requires
      obtain ⟨os, rfl, rfl⟩ := Erlang.erlang.«length/1_eq_ok».mp ho
      refine ⟨0, fun depth _ => ?_⟩
      simp [«quorum:ensures/5», «admit/6», Elixir.Enum.«__in__/2»]
      repeat' first | rfl | omega | split
      """
    )

    law(no_majority(node, a, d, r, o),
      ensures: admit(false, node, a, d, r, o) === false,
      proof: ~LEAN"exact ⟨0, fun _ _ => rfl⟩"
    )
  end

  state = source.(:state_table)
  replicated = source.(:replicated_state)

  # Extract both read guards and the exact guard operators in the two match specs.
  collect = fn ast, select ->
    {_, [result]} =
      Macro.prewalk(ast, [], fn node, acc ->
        case select.(node) do
          nil -> {node, acc}
          match -> {node, [match | acc]}
        end
      end)

    result
  end

  for {body, row_size, name} <- [{state, 3, :live_ets}, {replicated, 4, :live_replica}] do
    {expiry, guard} =
      collect.(body, fn
        {:when, _, [[{:=, _, [{:{}, _, [_, _, expiry]}, _]}], guard]} when row_size == 3 ->
          {expiry, guard}

        {:when, _, [[{:{}, _, [_, _, _, expiry]}], guard]} when row_size == 4 ->
          {expiry, guard}

        _ ->
          nil
      end)

    define.(name, [expiry, Macro.var(:now, nil)], guard)
  end

  ets_op =
    collect.(state, fn
      {{:., _, [:ets, :select_delete]}, _,
       [_, [{:{}, _, [{:{}, _, [:_, :_, :"$1"]}, [{:{}, _, [op, :"$1", {:now, _, _}]}], [true]]}]]} ->
        op

      _ ->
        nil
    end)

  replica_op =
    collect.(replicated, fn
      {{:., _, [:mnesia, :select]}, _,
       [
         _,
         [
           {:{}, _,
            [
              {:{}, _, [_, {{:table, _, _}, :"$1"}, :_, :"$2"]},
              [{:{}, _, [op, :"$2", {:now, _, _}]}],
              [:"$1"]
            ]}
         ],
         :write
       ]} ->
        op

      _ ->
        nil
    end)

  for {name, op} <- [{:clean_ets, ets_op}, {:clean_replica, replica_op}] do
    args = vars.([:expiry, :now])
    define.(name, args, {{:., [], [:erlang, op]}, [], args})
  end

  laws "expiry" do
    law(expiry(expires, now),
      requires: is_integer(expires) and is_integer(now),
      ensures:
        {live_ets(expires, now), live_replica(expires, now), clean_ets(expires, now),
         clean_replica(expires, now)} ===
          {now < expires, now < expires, not (now < expires), not (now < expires)},
      proof: ~LEAN"""
      cases expires <;> simp [«expiry:requires/2»] at requires
      cases now <;> simp at requires
      simp [«expiry:ensures/2», «live_ets/2», «live_replica/2», «clean_ets/2», «clean_replica/2»]
      repeat' first | rfl | omega | split
      """
    )
  end

  [first] = Enum.filter(state, &match?({:defp, _, [{:write_ets, _, [_, nil, _]}, _]}, &1))
  Code.eval_quoted(first, [], __ENV__)

  defp race do
    table = :ets.new(:rows, [:set, :public])
    parent = self()
    left = {:id, %{left: 1}, 10}
    right = {:id, %{right: 1}, 20}
    spawn(fn -> send(parent, write_ets(table, nil, left)) end)
    won = write_ets(table, nil, right)

    receive do
      other -> won !== other and :ets.lookup(table, :id) === if(won, do: [right], else: [left])
    end
  end

  laws "CAS insertion" do
    law(unique_initializer, ensures: race(), proof: ~LEAN"lynx_check (depth := 4)")
  end

  # Compile the exact production selection logic and both match specifications.
  for {:defp, _, [head, _]} = form <- state do
    call = if elem(head, 0) == :when, do: hd(elem(head, 2)), else: head

    if elem(call, 0) in [:replacement, :literal_key?],
      do: Code.eval_quoted(form, [], __ENV__)
  end

  laws "CAS terms" do
    cutoff(&Enumerable.reduce/3)

    law(binary_guard(old, expires, updated, deadline),
      ensures:
        replacement({"id", old, expires}, {"id", updated, deadline}) ===
          [
            {{"id", :"$1", expires}, [{:"=:=", :"$1", {:const, old}}],
             [{:const, {"id", updated, deadline}}]}
          ],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(bound_tuple(old, expires, updated, deadline),
      ensures:
        replacement({{:page, "id"}, old, expires}, {{:page, "id"}, updated, deadline}) ===
          [
            {{{:page, "id"}, :"$1", expires}, [{:"=:=", :"$1", {:const, old}}],
             [{:const, {{:page, "id"}, updated, deadline}}]}
          ],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(unsafe_patterns(key),
      ensures:
        {literal_key?({:page, {:key, :"$01", key}}), literal_key?({:session, :_, key}),
         literal_key?({:page, [key]}), literal_key?({:page, %{owner: key}})} ===
          {false, false, false, false},
      proof: ~LEAN"""
      refine ⟨24, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(tuple_guard(key, old, expires, updated, deadline),
      ensures:
        replacement({{:_, key}, old, expires}, {{:_, key}, updated, deadline}) ===
          [
            {{:"$1", :"$2", expires},
             [{:"=:=", :"$1", {:const, {:_, key}}}, {:"=:=", :"$2", {:const, old}}],
             [{{:"$1", {:const, updated}, deadline}}]}
          ],
      proof: ~LEAN"""
      refine ⟨16, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      simp [Lynx.apply, «tuple_guard:ensures/5», «replacement/2»]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end

  flash = source.(:flash)

  for {:@, _, [{key, _, _}]} = attr <- flash,
      key in [:messages, :versions],
      do: Code.eval_quoted(attr, [], __ENV__)

  [
    {:defp, _,
     [
       {:remove, _, _},
       [do: {_, _, [:existing, {:%{}, _, []}, {:fn, _, [{:->, _, [[{:data, _, _}], callback]}]}]}]
     ]}
  ] =
    Enum.filter(flash, &match?({:defp, _, [{:remove, _, _}, _]}, &1))

  {:__block__, meta,
   [
     messages,
     versions,
     {:=, _, [{:keys, _, _}, {:for, _, [{:<-, _, [{:key, _, _}, _]}, test, [do: {:key, _, _}]]}]},
     result
   ]} = callback

  define.(:eligible, vars.([:expected, :key, :versions]), test)
  define.(:remove, vars.([:data, :keys]), {:__block__, meta, [messages, versions, result]})

  {write, snapshot} =
    collect.(flash, fn
      {:def, _,
       [
         {:when, _, [{:put, _, _}, _]},
         [
           do:
             {:__block__, _,
              [
                {:=, _, [{:version, _, _}, {:make_ref, _, []}]},
                {_, _, [:create, :ok, {:fn, _, [{:->, _, [[{:data, _, _}], write]}]}]},
                {:case, _,
                 [
                   _,
                   [
                     do: [
                       {:->, _,
                        [
                          [{{:messages, _, _}, {:versions, _, _}}],
                          {{:., _, [_, :put]}, _, [{:@, _, [{:snapshot, _, _}]}, snapshot]}
                        ]},
                       _
                     ]
                   ]
                 ]},
                :ok
              ]}
         ]
       ]} ->
        {write, snapshot}

      _ ->
        nil
    end)

  define.(:flash_write, vars.([:data, :type, :message, :version]), write)
  define.(:snapshot_write, vars.([:messages, :versions, :type, :message]), snapshot)

  laws "partial consumption" do
    law(own_write(old, current, value, user),
      ensures:
        {flash_write(
           %{:user => user, @messages => %{info: :old}, @versions => %{info: old}},
           :info,
           value,
           current
         ), snapshot_write(%{info: :old}, %{info: old}, :info, value)} ===
          {{:write, %{:user => user, @messages => %{info: value}, @versions => %{info: current}},
            :ok}, {%{info: value}, %{info: old}}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)
    cutoff(&IO.warn/1)
    cutoff(&Enum.to_list/1)
    termination_suffix(&Map.drop/2, ~LEAN"partial_fixpoint")
    termination_suffix(&Map.take/2, ~LEAN"partial_fixpoint")

    law(keep_other(value, other, version, user),
      ensures:
        remove(
          %{
            :user => user,
            @messages => %{info: value, error: other},
            @versions => %{info: 1, error: version}
          },
          [:info]
        ) ===
          {:write, %{:user => user, @messages => %{error: other}, @versions => %{error: version}},
           %{info: value}},
      proof: ~LEAN"""
      let msgs : Lynx.Term := .map [(.atom "info",value),(.atom "error",other)]
      let vers : Lynx.Term := .map [(.atom "info",.integer 1),(.atom "error",version)]
      let data : Lynx.Term := .map [(.atom "user", user),(.atom "__nex_flash__",msgs),(.atom "__nex_flash_versions__",vers)]
      let keys : Lynx.Term := .list [.atom "info"]
      let rest : Lynx.Term := .map [(.atom "user",user),(.atom "__nex_flash__",.map [(.atom "error",other)]),(.atom "__nex_flash_versions__",.map [(.atom "error",version)])]
      have h : «remove/2» data keys = Except.ok (.tuple #[.atom "write",rest,.map [(.atom "info",value)]]) := by
        change (do
          let m ← Elixir.Map.«drop/2» msgs keys
          let updated ← Erlang.maps.«update/3» (.atom "__nex_flash__") m data
          let v ← Elixir.Map.«drop/2» vers keys
          let next ← Erlang.maps.«put/3» (.atom "__nex_flash_versions__") v updated
          let result ← Elixir.Map.«take/2» msgs keys
          pure (Lynx.Term.tuple #[.atom "write",next,result])) = _
        rw [Elixir.Map.«drop/2».eq_def, Elixir.Map.«drop/2».eq_def, Elixir.Map.«take/2».eq_def]
        rfl
      simp only [«keep_other:ensures/4», pure_bind]
      rw [h]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(versioned(old, current),
      requires: is_reference(old) and is_reference(current),
      ensures: eligible(%{info: old}, :info, %{info: current}) === (old === current),
      proof: ~LEAN"""
      cases old <;> simp [«versioned:requires/2»] at requires
      cases current <;> simp at requires
      refine ⟨0, fun depth _ => ?_⟩
      rename_i a b bound
      change (do
        let matched ← Erlang.erlang.«==/2» (.tuple #[.atom "ok",.reference a]) (.tuple #[.atom "ok",.reference b])
        let same ← Erlang.erlang.«=:=/2» (.reference a) (.reference b)
        Erlang.erlang.«=:=/2» matched same) = _
      have h : Erlang.erlang.«==/2» (.tuple #[.atom "ok",.reference a]) (.tuple #[.atom "ok",.reference b]) =
          Erlang.erlang.«=:=/2» (.reference a) (.reference b) := by
        simp [Erlang.erlang.«==/2», Erlang.erlang.«=:=/2», Lynx.Term.compare_tuple, List.compareLex]
        have order : Lynx.Term.compare (Lynx.Term.fuel (.reference a) (.reference b)) (.reference a) (.reference b) = .eq ↔ a = b := by simp
        cases hc : Lynx.Term.compare (Lynx.Term.fuel (.reference a) (.reference b)) (.reference a) (.reference b) <;> rw [hc] at order <;> simp at order <;> simp [order]
      rw [h]
      simp [Erlang.erlang.«=:=/2»]
      """
    )
  end
end
