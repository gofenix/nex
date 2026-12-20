defmodule NexTransportBranchesTest do
  use ExUnit.Case
  use Lynx.Case
  import Plug.Conn, only: [get_req_header: 2, get_resp_header: 2]

  source = fn name ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/handler/#{name}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  function = fn file, name ->
    [body] =
      for {kind, _, [{^name, _, _}, [do: body]]} when kind in [:def, :defp] <- source.(file),
          do: body

    body
  end

  compile = fn name, params, expr ->
    args = Enum.map(params, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: expr]]}, [], __ENV__)
  end

  # Preserve source alias spellings as labels.
  # Record the terminal call and its actual arguments without running I/O.
  for {:def, _, [{:route, _, _} = head, [do: body]]} <- source.("dispatch") do
    {target, args} =
      case body do
        {{:., _, [{:__aliases__, _, parts}, fun]}, _, args} -> {{Module.concat(parts), fun}, args}
        {:serve_static, _, args} -> {:serve_static, args}
      end

    Code.eval_quoted({:defp, [], [head, [do: {target, args}]]}, [], __ENV__)
  end

  {_, [context]} =
    Macro.prewalk(function.("websocket", :handle_user_websocket), [], fn
      {{:., _, [_, :initial_state]}, _, [context]} = node, acc -> {node, [context | acc]}
      node, acc -> {node, acc}
    end)

  {context, 1} =
    Macro.prewalk(context, 0, fn
      {{:., _, [{:__aliases__, _, [:Nex, :Cookie]}, :all]}, _, []}, n ->
        {Macro.var(:cookies, nil), n + 1}

      node, n ->
        {node, n}
    end)

  compile.(:ws_context, [:conn, :params, :cookies], context)

  {:__block__, _, [_, {:case, _, _} = decision]} = function.("layout", :layout_override)
  compile.(:layout_choice, [:override, :default, :mode], decision)

  {:__block__, _, statements} = function.("errors", :build_default_error_page)

  [{:if, _, [condition, _]}] =
    for {:=, _, [{:details, _, _}, {:if, _, _} = expr]} <- statements, do: expr

  compile.(:show_details?, [:is_dev, :error], condition)

  {:if, _, [accept, _]} = function.("errors", :send_error_page)
  compile.(:as_json?, [:conn], accept)

  for {:defp, _, [{:final_page?, _, _}, _]} = clause <- source.("lifecycle"),
      do: Code.eval_quoted(put_elem(clause, 0, :def), [], __ENV__)

  {:__block__, _, [_, _, _, {:if, _, [head, [do: {:send_resp, _, [_, _, ""]}, else: _]]}]} =
    function.("stream", :handle_sse_response)

  compile.(:head?, [:conn], head)

  laws "route terminals" do
    law(head_request(headers),
      ensures:
        head?(%{method: "HEAD", req_headers: headers}) and
          not head?(%{method: "GET", req_headers: headers}),
      proof: ~LEAN"rfl"
    )

    law(api(conn, method, tail),
      ensures:
        route(conn, method, ["api" | tail]) === {{Api, :handle}, [conn, method, ["api" | tail]]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(socket_path(conn, method, tail),
      ensures:
        route(conn, method, ["ws" | tail]) ===
          {{WebSocket, :handle_user_websocket}, [conn, ["ws" | tail]]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(static(conn, method, tail),
      ensures: route(conn, method, ["static" | tail]) === {:serve_static, [conn]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(reload(conn, method),
      ensures:
        route(conn, method, ["nex", "live-reload-ws"]) ===
          {{WebSockAdapter, :upgrade}, [conn, Nex.LiveReloadSocket, %{}, []]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(reload_http(conn, method),
      ensures:
        route(conn, method, ["nex", "live-reload"]) === {{WebSocket, :handle_live_reload}, [conn]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(page(conn, method, extra),
      ensures:
        route(conn, method, ["nex", "live-reload", extra]) ===
          {{Page, :handle}, [conn, method, ["nex", "live-reload", extra]]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(merge(path, cookies, id, old, other),
      ensures:
        ws_context(
          %{request_path: path, query_params: %{"id" => old, "other" => other}},
          %{"id" => id},
          cookies
        ) === %{
          cookies: cookies,
          params: %{"id" => id},
          path: path,
          query: %{"id" => id, "other" => other}
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end

  {:__block__, _, [_, {:if, _, _} = update]} = function.("responder", :normalize_header)
  compile.(:put_header, [:key, :name, :value, :headers], update)

  [branches] =
    for {:def, _,
         [{:send_response, _, _}, [do: {:__block__, _, [_, _, {:cond, _, [[do: branches]]}]}]]} <-
          source.("responder"),
        do: branches

  [_, {:->, _, [[redirect], {:send_body, _, [_, _, _, _, ""]}]}, {:->, _, [[error], _]} | _] =
    branches

  compile.(:redirect?, [:status, :headers], redirect)
  compile.(:mount_error?, [:opts, :status, :body], error)

  laws "metadata" do
    law(canonical(value, other, old),
      ensures:
        put_header("location", "location", value, %{"location" => old, "other" => other}) === %{
          "location" => value,
          "other" => other
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(noncanonical(value, other, old),
      ensures:
        put_header("Location", "location", value, %{"location" => old, "other" => other}) === %{
          "location" => old,
          "other" => other
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(alias_first(value, other),
      ensures:
        put_header("Location", "location", value, %{"other" => other}) === %{
          "other" => other,
          "location" => value
        },
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(status(location),
      ensures:
        redirect?(301, %{"location" => location}) and redirect?(302, %{"location" => location}) and
          redirect?(303, %{"location" => location}) and redirect?(307, %{"location" => location}) and
          redirect?(308, %{"location" => location}) and
          not redirect?(304, %{"location" => location}) and
          not redirect?(302, %{"other" => location}),
      proof: ~LEAN"rfl"
    )

    law(mount_error(tail),
      ensures:
        mount_error?([{:mode, :mount} | tail], 400, nil) and
          mount_error?([{:mode, :mount} | tail], 500, "") and
          not mount_error?([{:mode, :mount} | tail], 399, nil) and
          not mount_error?([{:mode, :mount} | tail], 400, "reason") and
          not mount_error?([], 500, nil),
      proof: ~LEAN"rfl"
    )

    law(layout(default),
      ensures:
        layout_choice(:none, default, :page) === nil and
          layout_choice(:none, default, :error) === :none,
      proof: ~LEAN"rfl"
    )

    law(invalid(default, value),
      ensures: layout_choice({value}, default, :page) === default,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(privacy(error), ensures: not show_details?(false, error), proof: ~LEAN"rfl")
  end

  laws "headers", options: [maxRecDepth: 8192] do
    cutoff(Enumerable)

    law(api_json(tail),
      ensures: as_json?(%{path_info: ["api" | tail]}),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(no_flash(headers, value),
      ensures:
        not final_page?(%{
          __struct__: Plug.Conn,
          method: "GET",
          status: 200,
          req_headers: [{"x-nex-prefetch", value}],
          resp_headers: headers
        }),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(page_flash(value),
      ensures:
        final_page?(%{
          __struct__: Plug.Conn,
          method: "GET",
          status: 200,
          req_headers: [{"x-other", value}],
          resp_headers: [{"content-type", "text/html"}]
        }),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(json_accept(tail),
      ensures:
        as_json?(%{
          __struct__: Plug.Conn,
          path_info: ["page" | tail],
          req_headers: [{"accept", "text/html,application/json"}]
        }),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(html_accept(tail),
      ensures:
        not as_json?(%{
          __struct__: Plug.Conn,
          path_info: ["page" | tail],
          req_headers: [{"accept", "text/html"}]
        }),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(location_flash(location),
      ensures:
        not final_page?(%{
          __struct__: Plug.Conn,
          method: "GET",
          status: 200,
          req_headers: [],
          resp_headers: [{"content-type", "text/html"}, {"location", location}]
        }),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(prefetch_flash(headers),
      ensures:
        not final_page?(%{
          __struct__: Plug.Conn,
          method: "GET",
          status: 200,
          req_headers: [{"sec-purpose", "prefetch"}],
          resp_headers: headers
        }),
      proof: ~LEAN"""
      refine ⟨32, ?_⟩
      intro depth h
      obtain ⟨k, rfl⟩ := Nat.exists_eq_add_of_le h
      rw [Nat.add_comm]
      rfl
      """
    )

    law(json_flash(value),
      ensures:
        not final_page?(%{
          __struct__: Plug.Conn,
          method: "GET",
          status: 200,
          req_headers: [{"x-other", value}],
          resp_headers: [{"content-type", "application/json"}]
        }),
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

defmodule NexFrameTransportProofTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/handler/stream.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  for {:defp, _, [head, _]} = clause <- body do
    call =
      case head do
        {:when, _, [call | _]} -> call
        call -> call
      end

    if elem(call, 0) in [:format_sse_chunk, :frame_data, :encode_sse_data],
      do: Code.eval_quoted(put_elem(clause, 0, :def), [], __ENV__)
  end

  laws "preframed streams", options: [maxRecDepth: 8192] do
    cutoff(Jason)
    cutoff(String)
    cutoff(Enum)
    cutoff(ArgumentError)
    cutoff(String.Chars)

    law(data_frame(suffix),
      requires: is_binary(suffix),
      ensures: format_sse_chunk("data: " <> suffix) === "data: " <> suffix,
      proof: ~LEAN"""
      cases suffix <;> simp [«data_frame:requires/1»] at requires
      subst_vars
      rename_i bytes _
      rcases bytes with ⟨⟨bs⟩⟩
      simp only [«data_frame:ensures/1», Lynx.Term.Bitstring.binarySegment_aligned]
      let frame := Lynx.Term.bitstring ⟨([100, 97, 116, 97, 58, 32] ++ bs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      have pass : «format_sse_chunk/1» frame = .ok frame := by
        unfold «format_sse_chunk/1» frame
        simp only [Lynx.Term.Bitstring.matchInteger_bytes [100, 97, 116, 97, 58, 32] bs _ 48 (by decide),
          Lynx.Term.Bitstring.extract_some, Lynx.Term.Bitstring.matchTail_binary]
        rfl
      change (do let value ← «format_sse_chunk/1» frame; Erlang.erlang.«=:=/2» value frame) = _
      rw [pass]
      apply Erlang.erlang.«=:=/2_self»
      """
    )

    law(event_frame(suffix),
      requires: is_binary(suffix),
      ensures: format_sse_chunk("event: " <> suffix) === "event: " <> suffix,
      proof: ~LEAN"""
      cases suffix <;> simp [«event_frame:requires/1»] at requires
      subst_vars
      rename_i bytes _
      rcases bytes with ⟨⟨bs⟩⟩
      simp only [«event_frame:ensures/1», Lynx.Term.Bitstring.binarySegment_aligned]
      let frame := Lynx.Term.bitstring ⟨([101, 118, 101, 110, 116, 58, 32] ++ bs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      have pass : «format_sse_chunk/1» frame = .ok frame := by
        unfold «format_sse_chunk/1» frame
        have first : Lynx.Term.Bitstring.matchInteger frame (.integer 48) 1 false false =
            some (.integer 111559182283834, .bitstring ⟨(32 :: bs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)) := by
          exact Lynx.Term.Bitstring.matchInteger_bytes [101, 118, 101, 110, 116, 58] (32 :: bs) _ 48 (by decide)
        unfold frame at first
        simp only [first, Lynx.Term.Bitstring.matchInteger_bytes [101, 118, 101, 110, 116, 58, 32] bs _ 56 (by decide),
          Lynx.Term.Bitstring.extract_some, Lynx.Term.Bitstring.matchTail_binary]
        rfl
      change (do let value ← «format_sse_chunk/1» frame; Erlang.erlang.«=:=/2» value frame) = _
      rw [pass]
      apply Erlang.erlang.«=:=/2_self»
      """
    )
  end
end

defmodule NexTransportSseValidationTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/handler/stream.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  [
    {:__block__, _,
     [_, {:if, _, [predicate, [do: {:raise, _, [{:__aliases__, _, [:ArgumentError]}, _]}]]}, _]}
  ] =
    for {:defp, _, [{:format_sse_chunk, _, [{:%{}, _, _}]}, [do: body]]} <- body, do: body

  Code.eval_quoted(
    {:defp, [], [{:reject?, [], [Macro.var(:name, nil)]}, [do: predicate]]},
    [],
    __ENV__
  )

  laws "line break" do
    law(cr(suffix),
      requires: is_binary(suffix),
      ensures: reject?("\r" <> suffix),
      proof: ~LEAN"""
      cases suffix <;> simp [«cr:requires/1»] at requires
      subst_vars
      rename_i bytes _
      rcases bytes with ⟨⟨bs⟩⟩
      simp only [«cr:ensures/1», Lynx.Term.Bitstring.binarySegment_aligned]
      let bytes := Lynx.Term.bitstring ⟨(13 :: bs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let cr := Lynx.Term.bitstring ⟨#[13]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let lf := Lynx.Term.bitstring ⟨#[10]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      change Elixir.String.«list_contains?/4» bytes (.integer (bs.length+1)) (.cons cr (.cons lf .nil)) .nil = _
      have le : Erlang.erlang.«>/2» (.integer 1) (.integer (bs.length+1)) = .ok Lynx.Term.false := by
        simp [Erlang.erlang.«>/2», Int.compare_eq_ite_lt] <;> split <;> simp_all <;> omega
      have single : Erlang.erlang.«byte_size/1» cr = .ok (.integer 1) := rfl
      have single' : Erlang.erlang.«byte_size/1» lf = .ok (.integer 1) := rfl
      simp only [Elixir.String.«list_contains?/4», single, single', le, Lynx.Except.ok_bind, Lynx.Except.guard]
      rfl
      """
    )

    law(lf(suffix),
      requires: is_binary(suffix),
      ensures: reject?("\n" <> suffix),
      proof: ~LEAN"""
      cases suffix <;> simp [«lf:requires/1»] at requires
      subst_vars
      rename_i bytes _
      rcases bytes with ⟨⟨bs⟩⟩
      simp only [«lf:ensures/1», Lynx.Term.Bitstring.binarySegment_aligned]
      let bytes := Lynx.Term.bitstring ⟨(10 :: bs).toArray⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let cr := Lynx.Term.bitstring ⟨#[13]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      let lf := Lynx.Term.bitstring ⟨#[10]⟩ 0 (Lynx.Term.Bitstring.valid_aligned _)
      change Elixir.String.«list_contains?/4» bytes (.integer (bs.length+1)) (.cons cr (.cons lf .nil)) .nil = _
      have le : Erlang.erlang.«>/2» (.integer 1) (.integer (bs.length+1)) = .ok Lynx.Term.false := by
        simp [Erlang.erlang.«>/2», Int.compare_eq_ite_lt] <;> split <;> simp_all <;> omega
      have single : Erlang.erlang.«byte_size/1» cr = .ok (.integer 1) := rfl
      have single' : Erlang.erlang.«byte_size/1» lf = .ok (.integer 1) := rfl
      simp only [Elixir.String.«list_contains?/4», single, single', le, Lynx.Except.ok_bind, Lynx.Except.guard]
      rfl
      """
    )
  end
end

defmodule NexTransportLiveProofTest do
  use ExUnit.Case
  use Lynx.Case
  use Nex.Page
  events([:choose])

  def render(), do: ~H"<button phx-click={@event}>Choose</button>"
  def mount(), do: %{count: 0}
  def choose(%{"item" => item}, _state), do: %{live_action: item}

  defp socket(assigns), do: %{__struct__: Phoenix.LiveView.Socket, assigns: assigns}

  laws "external binding" do
    cutoff(&Kernel.inspect/1)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(IO)
    cutoff(Range)
    cutoff(Enumerable)
    cutoff(String.Chars)

    law(initial(params, session, user),
      ensures:
        mount(params, session, socket(%{__changed__: nil, user: user})) ===
          {:ok, socket(%{__changed__: nil, user: user, count: 0})},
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

    law(selection(item, user, extra),
      ensures:
        handle_event(
          "choose",
          %{"item" => item, "extra" => extra},
          socket(%{__changed__: nil, user: user})
        ) === {:noreply, socket(%{__changed__: nil, user: user, live_action: item})},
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
  end
end

defmodule NexTransportPatchProofTest do
  use ExUnit.Case
  use Lynx.Case

  {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
    Path.expand("../framework/lib/nex/page.ex", __DIR__)
    |> File.read!()
    |> Code.string_to_quoted!()

  # Record the selected terminal without constructing an exception or assigning.
  for {:def, _, [head, [do: expr]]} <- body,
      call = if(elem(head, 0) == :when, do: hd(elem(head, 2)), else: head),
      elem(call, 0) == :patch do
    terminal =
      case expr do
        {:raise, _, [{:__aliases__, _, [:ArgumentError]}, message]} ->
          {:invalid, message}

        {:raise, _,
         [{:%, _, [{:__aliases__, _, [:ArgumentError]}, {:%{}, _, [message: message]}]}]} ->
          {:protected, message}

        {{:., _, [{:__aliases__, _, [:Phoenix, :Component]}, :assign]}, _, args} ->
          {:assign, args}
      end

    Code.eval_quoted({:def, [], [head, [do: terminal]]}, [], __ENV__)
  end

  laws "patch guard" do
    law(structure(socket, value),
      ensures:
        patch(socket, %{__struct__: URI, path: value}) ===
          {:invalid, "Nex.Page callbacks must return a plain map"},
      proof: ~LEAN"rfl"
    )

    law(pair(socket, value),
      ensures:
        patch(socket, {:ok, value}) === {:invalid, "Nex.Page callbacks must return a plain map"},
      proof: ~LEAN"rfl"
    )

    law(protected_first(socket, value),
      ensures:
        patch(socket, %{__struct__: URI, __changed__: value}) ===
          {:protected, ":__changed__ is managed by LiveView and cannot be set by a page patch"},
      proof: ~LEAN"rfl"
    )

    law(plain(socket, value),
      ensures: patch(socket, %{x: value}) === {:assign, [socket, %{x: value}]},
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )
  end
end
