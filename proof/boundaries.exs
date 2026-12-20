defmodule NexBoundariesProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    Path.expand("../#{file}.ex", __DIR__) |> File.read!() |> Code.string_to_quoted!()
  end

  define = fn name, vars, expression ->
    args = Enum.map(vars, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: expression]]}, [], __ENV__)
  end

  # Require the actual delegate before claiming the shared initialization decision.
  {:if, _,
   [
     {{:., _, [{:__aliases__, _, [:Code]}, :ensure_loaded?]}, _,
      [{:__aliases__, _, [:Ecto, :Adapters, :SQLite3]}]},
     [
       do:
         {:defmodule, _,
          [
            {:__aliases__, _, [:NexBase, :Repo, :SQLite]},
            [
              do:
                {:__block__, _,
                 [
                   _,
                   {:defdelegate, _,
                    [
                      {:init, _, [{:type, _, _}, {:config, _, _}]},
                      [to: {:__aliases__, _, [:NexBase, :Repo, :Postgres]}]
                    ]}
                 ]}
            ]
          ]}
     ]
   ]} = source.("nex_base/lib/nex_base/repo/sqlite")

  {:defmodule, _,
   [
     {:__aliases__, _, [:NexBase, :Repo, :Postgres]},
     [do: {:__block__, _, [_, {:def, _, [{:init, _, [_, {:config, _, _}]}, [do: body]]}]}]
   ]} = source.("nex_base/lib/nex_base/repo/postgres")

  {init, [:named, :defaults]} =
    Macro.prewalk(body, [], fn
      {{:., _, [{:__aliases__, _, [:Application]}, :get_env]}, _, [:nex_base, :repo_config, []]},
      acc ->
        {Macro.var(:fallback, nil), [:defaults | acc]}

      {{:., _, [{:__aliases__, _, [:Application]}, :get_env]}, _, [:nex_base, {:name, _, _}]},
      acc ->
        {Macro.var(:named, nil), [:named | acc]}

      node, acc ->
        {node, acc}
    end)

  define.(:initialize, [:config, :fallback, :named], init)

  laws "configuration" do
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    law(named(old, db, new, default),
      ensures:
        initialize([name: :worker, pool_size: old, database: db], default, pool_size: new) ===
          {:ok, [name: :worker, database: db, pool_size: new]},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(no_name(old, new, named),
      ensures: initialize([pool_size: old], [pool_size: new], named) === {:ok, [pool_size: new]},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(no_config(old, new),
      ensures:
        initialize([name: :worker, pool_size: old], [pool_size: new], nil) ===
          {:ok, [name: :worker, pool_size: new]},
      proof: ~LEAN"""
      refine ⟨8, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(empty_override(old, default),
      ensures:
        initialize([name: :worker, pool_size: old], default, []) ===
          {:ok, [name: :worker, pool_size: old]},
      proof: ~LEAN"exact ⟨0, fun _ _ => by apply Erlang.erlang.«=:=/2_self»⟩"
    )
  end

  {:defmodule, _, [_, [do: {:__block__, _, forms}]]} = source.("framework/lib/nex/route_manifest")

  [{guard, branch}] =
    for {:def, _,
         [
           {:when, _, [{:routes, _, [{:app_module, _, _}, {:type, _, _}]}, guard]},
           [
             do:
               {:__block__, _,
                [{:=, _, [{:manifest, _, _}, {:module_name, _, [{:app_module, _, _}]}]}, branch]}
           ]
         ]} <- forms,
        do: {guard, branch}

  {branch, [:read, :load]} =
    Macro.prewalk(branch, [], fn
      {{:., _, [{:__aliases__, _, [:Code]}, :ensure_loaded?]}, _, [{:manifest, _, _}]}, acc ->
        {Macro.var(:loaded, nil), [:load | acc]}

      {{:., _, [{:manifest, _, _} = manifest, :routes]}, _, [type]}, acc ->
        {{manifest, type}, [:read | acc]}

      node, acc ->
        {node, acc}
    end)

  define.(:allowed, [:type], guard)
  define.(:probe, [:manifest, :type, :loaded], branch)

  laws "manifest" do
    law(allowed_types(type),
      ensures: allowed(type) === (type === :api or type === :pages),
      proof: ~LEAN"""
      by_cases hp : type = Lynx.Term.atom "pages" <;> by_cases ha : type = Lynx.Term.atom "api" <;>
        simp [«allowed_types:ensures/1», «allowed/1», hp, ha] <;> simp_all
      """
    )

    law(loaded(manifest),
      ensures:
        {probe(manifest, :pages, true), probe(manifest, :api, true)} ===
          {{manifest, :pages}, {manifest, :api}},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(unavailable(manifest, type),
      ensures: probe(manifest, type, false) === nil,
      proof: ~LEAN"rfl"
    )
  end

  # A structural check only. The OTP call itself executes outside the model.
  {:defmodule, _, [_, [do: {:__block__, _, app}]]} = source.("framework/lib/nex/application")

  [
    {{:., _, [{:__aliases__, _, [:Supervisor]}, :start_link]}, _,
     [
       [{{:__aliases__, _, [:Nex, :RateLimit, :Owner]}, :nex_rate_limit}],
       [strategy: :one_for_one]
     ]}
  ] =
    for {:def, _, [{:start, _, [_, _]}, [do: body]]} <- app, do: body
end
