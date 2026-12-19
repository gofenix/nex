defmodule NexLivePageProofTest do
  use ExUnit.Case
  use Lynx.Case
  use Nex.Page

  def render() do
    ~H"""
    <form phx-submit="save"><button phx-click="copy">Copy</button></form>
    <button phx-target="#other" phx-click="helper">Other</button>
    """
  end

  def mount(req), do: %{location: {req.path, req.query}}
  def copy(state), do: %{copied: state}
  def save(params, state), do: %{saved: {params, state}}
  def helper(_state), do: %{leak: true}

  laws "event boundary" do
    cutoff(&Nex.Page.patch/2)
    cutoff(Map)
    law(registered, ensures: __nex_events__() === [:copy, :save], proof: ~LEAN"rfl")

    law(ignored(params, socket),
      ensures: handle_event("helper", params, socket) === {:noreply, socket},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end

  defp socket(assigns), do: %{__struct__: Phoenix.LiveView.Socket, assigns: assigns}

  laws "event application" do
    cutoff(&Kernel.inspect/1)
    cutoff(ArgumentError)
    cutoff(IO)
    cutoff(Range)
    cutoff(Enumerable)
    cutoff(String.Chars)

    law(bootstrap(path, query),
      ensures:
        mount(%{}, %{"nex_path" => path, "nex_query" => query}, socket(%{__changed__: nil})) ===
          {:ok, socket(%{__changed__: nil, location: {path, query}})},
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern «mount/3» _ _ _ _
        whnf
        pattern Elixir.Nex.Page.«patch/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(submission(params, user),
      ensures:
        handle_event("save", params, socket(%{__changed__: nil, user: user})) ===
          {:noreply, socket(%{__changed__: nil, user: user, saved: {params, %{user: user}}})},
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern «handle_event/3» _ _ _ _
        whnf
        pattern Elixir.Nex.Page.«patch/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(copy_omits_internal(params, user, flash, live_action, streams),
      ensures:
        handle_event(
          "copy",
          params,
          socket(%{
            __changed__: %{},
            user: user,
            flash: flash,
            live_action: live_action,
            streams: streams
          })
        )
        |> elem(1)
        |> Map.fetch!(:assigns)
        |> Map.fetch!(:copied) === %{user: user},
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern «handle_event/3» _ _ _ _
        whnf
        pattern Elixir.Nex.Page.«patch/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(keeps_dirty(user, old),
      ensures:
        Nex.Page.patch(socket(%{__changed__: %{x: old}, x: 1, user: user}), %{x: 2}) ===
          socket(%{__changed__: %{x: old}, x: 2, user: user}),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern Elixir.Nex.Page.«patch/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(no_change(user),
      ensures:
        Nex.Page.patch(socket(%{__changed__: %{}, x: 1, user: user}), %{x: 1}) ===
          socket(%{__changed__: %{}, x: 1, user: user}),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern Elixir.Nex.Page.«patch/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(preserve_original(user),
      ensures:
        Nex.Page.patch(socket(%{__changed__: %{}, x: {user}}), %{x: 2}) ===
          socket(%{__changed__: %{x: {user}}, x: 2}),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      conv =>
        lhs
        whnf
        pattern Elixir.Nex.Page.«patch/2» _ _ _
        whnf
      simp only [Lynx.Term.mapEntries_singleton]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end

defmodule NexStaticFillProofTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/static.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  [fill] = for {:defp, _, [{:fill, _, _}, _]} = form <- body, do: form
  Code.eval_quoted(fill, [], __ENV__)

  laws "cache slots" do
    cutoff(Enumerable)

    law(fill_slots(page, token),
      ensures:
        fill("aXXbYYYc", [{1, 3, true}, {4, 7, false}], page, token) === [
          [["a", page], ["b", token]],
          "c"
        ],
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end

defmodule NexUnboundPageProofTest do
  use ExUnit.Case
  use Lynx.Case
  use Nex.Page

  def render(), do: ~H"<p>Read only</p>"
  def helper(_state), do: %{updated: true}

  laws "unbound page" do
    law(ignores_every_event(event, params, socket),
      ensures: handle_event(event, params, socket) === {:noreply, socket},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end
end
