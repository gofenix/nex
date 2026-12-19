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
    cutoff(RuntimeError)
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

  def render() do
    ~H"""
    <button PHX-TARGET="#other" phx-click="helper">Child</button>
    <textarea><button phx-click="ghost">Text</button></textarea>
    """
  end

  def ghost(_state), do: %{updated: true}
  def helper(_state), do: %{updated: true}

  laws "unbound page" do
    law(ignores_every_event(event, params, socket),
      ensures: handle_event(event, params, socket) === {:noreply, socket},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end
end

defmodule NexLiveTrackingProofTest do
  use ExUnit.Case
  use Lynx.Case
  use Nex.Page

  def render(), do: ~H"<button phx-click='replace'>Replace</button>"
  def mount(req), do: %{__changed__: req.query}
  def replace(params, _state), do: %{__changed__: params, count: 1}

  defp rejected_mount(query) do
    mount(%{}, %{"nex_query" => query}, %{})
    false
  catch
    :error, %ArgumentError{} -> true
  end

  defp rejected_event(params) do
    handle_event("replace", params, %{assigns: %{__changed__: %{}}})
    false
  catch
    :error, %ArgumentError{} -> true
  end

  laws "change tracking protection" do
    cutoff(Phoenix.Component)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Kernel)
    cutoff(IO)
    cutoff(Range)
    cutoff(Enumerable)
    cutoff(String.Chars)

    law(reject_mount(query),
      ensures: rejected_mount(query),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(reject_event(params),
      ensures: rejected_event(params),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )
  end
end
