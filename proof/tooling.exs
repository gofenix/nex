defmodule NexToolingMessageTarget do
  use Lynx.Recorder
  def success_message(name, starter, installed, base), do: {name, starter, installed, base}
end

defmodule NexToolingProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn path ->
    {:defmodule, _, [_, [do: body]]} =
      Path.expand("../#{path}.ex", __DIR__) |> File.read!() |> Code.string_to_quoted!()

    body
  end

  installer = fn name -> source.("installer/lib/nex/new/#{name}") end
  task = fn name -> source.("framework/lib/mix/tasks/nex.#{name}") end

  # Every selection must be unique, including nested decisions.
  one = fn tree, select ->
    {_, [result]} =
      Macro.prewalk(tree, [], fn node, acc ->
        case select.(node) do
          nil -> {node, acc}
          value -> {node, [value | acc]}
        end
      end)

    result
  end

  rhs = fn tree, name, op ->
    one.(tree, fn
      {:=, _, [{^name, _, _}, {^op, _, _} = expr]} -> expr
      _ -> nil
    end)
  end

  define = fn name, params, expr ->
    args = Enum.map(params, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: expr]]}, [], __ENV__)
  end

  define.(:directories, [:starter], rhs.(installer.("template"), :dirs, :case))
  define.(:requirements, [:starter, :files], rhs.(installer.("options"), :files, :if))
  define.(:dev_mode, [:env], rhs.(task.("server"), :dev?, :==))
  define.(:mode_label, [:dev?], rhs.(task.("server"), :mode, :if))

  define.(
    :dependency_command,
    [:deps_installed],
    rhs.(installer.("legacy"), :deps_command, :unless)
  )

  {:defdelegate, meta, [signature, [to: {:__aliases__, _, [:Nex, :New, :Legacy]}]]} =
    one.(installer.("messages"), fn
      {:defdelegate, _, _} = form -> form
      _ -> nil
    end)

  Code.eval_quoted({:defdelegate, meta, [signature, [to: NexToolingMessageTarget]]}, [], __ENV__)

  # Use the local lookup and relative path calculation as inputs.
  {:if, m,
   [
     {{:., _, [Access, :get]}, _, [{:assigns, _, _}, :local]},
     [
       do:
         {:__block__, _,
          [
            {:=, _,
             [{:relative, _, _}, {{:., _, [{:__aliases__, _, [:Path]}, :relative_to]}, _, _}]},
            update
          ]},
       else: unchanged
     ]
   ]} =
    rhs.(installer.("generator"), :assigns, :if)

  define.(
    :local_assigns,
    [:assigns, :local, :relative],
    {:if, m, [Macro.var(:local, nil), [do: update, else: unchanged]]}
  )

  cli = source.("installer/lib/mix/tasks/nex.new")

  {:if, m,
   [
     condition,
     [
       do: here,
       else:
         {{:., _, [{:__aliases__, _, [:Path]}, :join]}, _, [{:base_path, _, _}, {:name, _, _}]}
     ]
   ]} =
    rhs.(cli, :display_path, :if)

  define.(
    :retry_path,
    [:base_path, :name, :joined],
    {:if, m, [condition, [do: here, else: Macro.var(:joined, nil)]]}
  )

  for {name, fun} <- [{"dev", :dev_call}, {"start", :start_call}] do
    {:def, _,
     [
       {:run, _, args},
       [do: {{:., _, [{:__aliases__, _, [:Mix, :Tasks, :Nex, :Server]}, :run]}, _, values}]
     ]} =
      one.(task.(name), fn
        {:def, _, [{:run, _, _}, _]} = form -> form
        _ -> nil
      end)

    Code.eval_quoted({:defp, [], [{fun, [], args}, [do: {:{}, [], values}]]}, [], __ENV__)
  end

  {:and, m,
   [
     {:==, eq, [{{:., _, [{:__aliases__, _, [:Mix]}, :env]}, _, []}, target]},
     {:is_nil, nil_meta, [{{:., _, [{:__aliases__, _, [:System]}, :get_env]}, _, ["MIX_ENV"]}]}
   ]} =
    one.(task.("build"), fn
      {:if, _, [{:and, _, _} = condition, _]} -> condition
      _ -> nil
    end)

  define.(
    :relaunch,
    [:env, :override],
    {:and, m,
     [
       {:==, eq, [Macro.var(:env, nil), target]},
       {:is_nil, nil_meta, [Macro.var(:override, nil)]}
     ]}
  )

  {:||, m, [manifest, {{:., _, [{:__aliases__, _, [:Nex, :Check]}, :inventory]}, _, _}]} =
    rhs.(task.("routes"), :inventory, :||)

  define.(:inventory, [:manifest, :discovered], {:||, m, [manifest, Macro.var(:discovered, nil)]})

  # Observe the compile clauses at their first shell change or compile call.
  {:__block__, _, check} = task.("check")

  for {:defp, _, [{:compile, _, args}, [do: body]]} <- check do
    observation =
      case body do
        {:__block__, _,
         [_, {{:., _, [{:__aliases__, _, [:Mix]}, :shell]}, _, [shell]}, {:try, _, _}]} ->
          shell

        {{:., _, [{:__aliases__, _, [:Mix, :Task]}, :run]}, _, [command]} ->
          command
      end

    Code.eval_quoted({:defp, [], [{:compile_entry, [], args}, [do: observation]]}, [], __ENV__)
  end

  entries =
    Macro.prewalk(rhs.(installer.("template"), :entries, :++), fn
      {:@, _, [{attr, _, _}]} when attr in [:common, :basic, :saas, :support] ->
        Macro.var(attr, nil)

      node ->
        node
    end)

  define.(:entries, [:starter, :common, :basic, :saas, :support], entries)

  missing =
    one.(task.("server"), fn
      {:if, _, [{:or, _, _} = expr, _]} -> expr
      _ -> nil
    end)

  missing =
    Macro.prewalk(missing, fn
      {{:., _, [{:__aliases__, _, [:File]}, :exists?]}, _, [{:path, _, _}]} ->
        Macro.var(:exists, nil)

      {{:., _, [{:__aliases__, _, [:File]}, :ls!]}, _, [{:path, _, _}]} ->
        Macro.var(:files, nil)

      node ->
        node
    end)

  define.(:missing, [:exists, :files], missing)

  laws "installer decisions" do
    law(basic_entries(common, basic, saas, support),
      ensures: entries(:basic, [common], [basic], [saas], support) === [common, basic | support],
      proof: ~LEAN"""
      let expected := Lynx.Term.cons common (Lynx.Term.cons basic support)
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(saas_entries(common, basic, saas, support),
      ensures: entries(:saas, [common], [basic], [saas], support) === [common, saas | support],
      proof: ~LEAN"""
      let expected := Lynx.Term.cons common (Lynx.Term.cons saas support)
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(layout,
      ensures:
        directories(:basic) === ~w(src src/pages src/api src/components) and
          directories(:saas) === ~w(db src src/api src/components src/pages src/plugs),
      proof: ~LEAN"rfl"
    )

    law(basic_checkout(files),
      ensures: requirements(:basic, files) === files,
      proof: ~LEAN"change Erlang.erlang.«=:=/2» files files = _; simp"
    )

    law(saas_checkout(files),
      ensures: requirements(:saas, files) === ["nex_base/mix.exs" | files],
      proof: ~LEAN"""
      let expected := Lynx.Term.cons (Lynx.Term.bitstring ⟨#[110,101,120,95,98,97,115,101,47,109,105,120,46,101,120,115]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) files
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(remote(assigns, relative),
      ensures: local_assigns(assigns, nil, relative) === assigns,
      proof: ~LEAN"simp [«remote:ensures/2», «local_assigns/3»] <;> rfl"
    )

    law(local(name, relative),
      ensures:
        local_assigns(%{local: "root", app_name: name}, "root", relative) === %{
          local: relative,
          app_name: name
        },
      proof: ~LEAN"""
      let expected := Lynx.Term.map [(Lynx.Term.atom "local", relative), (Lynx.Term.atom "app_name", name)]
      change Erlang.erlang.«=:=/2» expected expected = _
      simp
      """
    )

    law(message(name, starter, installed, path),
      ensures:
        success_message(name, starter, installed) === {name, starter, installed, "."} and
          success_message(name, starter, installed, path) === {name, starter, installed, path},
      proof:
        ~LEAN"simp [«message:ensures/4», «success_message/3», «success_message/4», Elixir.NexToolingMessageTarget.«success_message/4»] <;> rfl"
    )

    law(instructions,
      ensures:
        dependency_command(true) === nil and dependency_command(false) === "    mix deps.get\n",
      proof: ~LEAN"rfl"
    )

    law(retry_here(name, joined),
      ensures: retry_path(".", name, joined) === name,
      proof: ~LEAN"change Erlang.erlang.«=:=/2» name name = _; simp"
    )

    law(retry_elsewhere(name, joined),
      ensures: retry_path("apps", name, joined) === joined,
      proof: ~LEAN"change Erlang.erlang.«=:=/2» joined joined = _; simp"
    )
  end

  laws "mix task decisions" do
    law(forward(args),
      ensures: dev_call(args) === {args, :dev} and start_call(args) === {args, :prod},
      proof: ~LEAN"simp [«forward:ensures/1», «dev_call/1», «start_call/1»]"
    )

    law(dependencies(file, rest),
      ensures: missing(false, rest) and missing(true, []) and not missing(true, [file | rest]),
      proof: ~LEAN"rfl"
    )

    law(explicit_env(override),
      requires: is_binary(override),
      ensures: not relaunch(:dev, override),
      proof: ~LEAN"""
      cases override <;> simp [«explicit_env:requires/1»] at requires <;> rfl
      """
    )

    law(modes,
      ensures:
        mode_label(dev_mode(:dev)) === "development" and
          mode_label(dev_mode(:prod)) === "production",
      proof: ~LEAN"rfl"
    )

    law(build_env(override),
      ensures:
        relaunch(:dev, nil) and not relaunch(:dev, "dev") and not relaunch(:prod, override),
      proof: ~LEAN"rfl"
    )

    law(route_source(entry, rest, discovered),
      ensures:
        inventory(nil, discovered) === discovered and inventory([], discovered) === [] and
          inventory([entry | rest], discovered) === [entry | rest],
      proof: ~LEAN"simp [«route_source:ensures/3», «inventory/2»]"
    )

    law(json,
      ensures:
        compile_entry(true) === Mix.Shell.Quiet and compile_entry(false) === "compile" and
          compile_entry(nil) === "compile",
      proof: ~LEAN"rfl"
    )
  end
end
