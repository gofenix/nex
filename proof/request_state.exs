defmodule NexRequestStateProofTest do
  use ExUnit.Case
  use Lynx.Case

  source = fn file ->
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    body
  end

  csrf = source.("csrf")

  for {:@, _, [{key, _, _}]} = attr <- csrf,
      key in [:token_key, :header_name],
      do: Code.eval_quoted(attr, [], __ENV__)

  for {:defp, _, [{name, _, _}, _]} = clause <- csrf,
      name in [:submitted_token, :token_param],
      do: Code.eval_quoted(clause, [], __ENV__)

  laws "submitted input" do
    law(request_header(body),
      ensures:
        submitted_token(%Nex.Req{headers: %{"x-csrf-token" => "header"}, body: body}) === "header",
      proof: ~LEAN"rfl"
    )

    law(request_empty(value),
      ensures:
        submitted_token(%Nex.Req{
          headers: %{"x-csrf-token" => ""},
          body: %{"_csrf_token" => value}
        }) === value,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(request_missing(value),
      ensures: submitted_token(%Nex.Req{body: %{"_csrf_token" => value}}) === value,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(request_malformed(body),
      ensures:
        submitted_token(%Nex.Req{headers: %{"x-csrf-token" => false}, body: body}) === false,
      proof: ~LEAN"rfl"
    )

    law(first_header(other, params),
      ensures:
        submitted_token(%{
          req_headers: [{"other", other}, {"x-csrf-token", "first"}, {"x-csrf-token", "second"}],
          params: params
        }) === "first",
      proof: ~LEAN"rfl"
    )

    law(empty_first(value),
      ensures:
        submitted_token(%{
          req_headers: [{"x-csrf-token", ""}, {"x-csrf-token", "second"}],
          params: %{"_csrf_token" => value}
        }) === value,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(malformed_plug(value),
      ensures:
        submitted_token(%{
          req_headers: [{"x-csrf-token", false}],
          params: %{"_csrf_token" => value}
        }) === value,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(unfetched(aspect),
      ensures:
        submitted_token(%{req_headers: [], params: %Plug.Conn.Unfetched{aspect: aspect}}) === nil,
      proof: ~LEAN"rfl"
    )
  end

  [
    {:defp, _, [{:when, _, [{:check_secret, _, [arg, :session]}, guard]}, [do: {:raise, _, _}]]},
    {:defp, _, [{:check_secret, _, [fallback, _]}, [do: fallback]]}
  ] =
    Enum.filter(source.("token"), fn
      {:defp, _, [{:when, _, [{:check_secret, _, _}, _]}, _]} -> true
      {:defp, _, [{:check_secret, _, _}, _]} -> true
      _ -> false
    end)

  Code.eval_quoted({:defp, [], [{:too_short, [], [arg]}, [do: guard]]}, [], __ENV__)

  laws "configured session byte length" do
    law(short(value),
      requires: is_binary(value) and byte_size(value) <= 31,
      ensures: too_short(value),
      proof: ~LEAN"""
      cases value <;> simp [«short:requires/1», Erlang.erlang.«byte_size/1»] at requires
      simp [«short:ensures/1», «too_short/1», Erlang.erlang.«byte_size/1»] <;> omega
      """
    )

    law(long_enough(value),
      requires: is_binary(value) and byte_size(value) >= 32,
      ensures: not too_short(value),
      proof: ~LEAN"""
      cases value <;> simp [«long_enough:requires/1», Erlang.erlang.«byte_size/1»] at requires
      simp [«long_enough:ensures/1», «too_short/1», Erlang.erlang.«byte_size/1», Int.not_lt.mpr requires.2] <;> rfl
      """
    )
  end

  private_body = fn file, name ->
    [expr] = for {:defp, _, [{^name, _, _}, [do: expr]]} <- source.(file), do: expr
    expr
  end

  define = fn name, names, expr ->
    args = Enum.map(names, &Macro.var(&1, nil))
    Code.eval_quoted({:defp, [], [{name, [], args}, [do: expr]]}, [], __ENV__)
  end

  {:__block__, _, [_, {:=, _, [_, {{:., _, [_, :merge]}, _, [_, {:%{}, _, entries}]}]}, _]} =
    private_body.("cookie", :queue)

  define.(:age, [:delete?, :opts], Keyword.fetch!(entries, :max_age))

  {:case, meta, [{{:., _, [_, :verify]}, _, _}, clauses]} =
    private_body.("session", :verify_session_cookie)

  define.(:session_result, [:result], {:case, meta, [Macro.var(:result, nil), clauses]})

  laws "response lifetime and session input" do
    law(expire(age), ensures: age(true, max_age: age) === 0, proof: ~LEAN"rfl")

    law(retain(age, later),
      ensures: age(false, max_age: age, max_age: later) === age,
      proof: ~LEAN"apply Erlang.erlang.«=:=/2_self»"
    )

    law(no_age(domain), ensures: age(false, domain: domain) === nil, proof: ~LEAN"rfl")

    law(binary_id(id),
      requires: is_binary(id),
      ensures: session_result({:ok, id}) === id,
      proof: ~LEAN"""
      cases id <;> simp [«binary_id:requires/1»] at requires
      simp [«binary_id:ensures/1», «session_result/1», requires] <;> rfl
      """
    )

    law(invalid_id(id),
      requires: not is_binary(id),
      ensures: session_result({:ok, id}) === nil,
      proof: ~LEAN"""
      cases id <;> try rfl
      rename_i bytes bits valid
      cases bits using Fin.cases
      · change (Except.ok Lynx.Term.false : Except Lynx.Exception Lynx.Term) = Except.ok Lynx.Term.true at requires
        simp [Lynx.Term.false, Lynx.Term.true] at requires
      · rfl
      """
    )

    law(failed(reason), ensures: session_result({:error, reason}) === nil, proof: ~LEAN"rfl")
  end

  [{:__block__, _, [_, {:if, _, [persist, _]}, _]}] =
    for {:def, _, [{:persist_to_conn, _, _}, [do: expr]]} <- source.("session"), do: expr

  {:&&, meta, [id, {{:., _, [_, :get]}, _, [{:@, _, [{:dirty_key, _, _}]}, true]}]} = persist
  define.(:persist?, [:session_id, :dirty], {:&&, meta, [id, Macro.var(:dirty, nil)]})

  laws "session persistence gate" do
    law(absent(dirty), ensures: persist?(nil, dirty) === nil, proof: ~LEAN"rfl")

    law(clean(id),
      requires: is_binary(id),
      ensures: persist?(id, false) === false,
      proof: ~LEAN"""
      cases id <;> simp [«clean:requires/1»] at requires
      rfl
      """
    )

    law(dirty(id),
      requires: is_binary(id),
      ensures: persist?(id, true) === true,
      proof: ~LEAN"""
      cases id <;> simp [«dirty:requires/1»] at requires
      rfl
      """
    )
  end

  {:__block__, meta, [_, _, {:=, _, [_, {:if, _, [skip, _]}]} | tail]} =
    private_body.("handler/lifecycle", :cleanup)

  {skip, 1} =
    Macro.prewalk(skip, 0, fn
      {{:., _, [{:__aliases__, _, [:Process]}, :get]}, _, [:nex_pending_cookies]}, n ->
        {Macro.var(:pending, nil), n + 1}

      ast, n ->
        {ast, n}
    end)

  define.(:skip?, [:pending], skip)

  laws "cookie application gate" do
    law(nonempty(first, rest), ensures: skip?([first | rest]) === false, proof: ~LEAN"rfl")

    law(empty(pending),
      requires: pending === nil or pending === [],
      ensures: skip?(pending),
      proof: ~LEAN"""
      cases pending <;> simp [«empty:requires/1»] at requires <;> subst_vars <;> rfl
      """
    )
  end

  define.(:finish, [:conn], {:__block__, meta, tail})

  defp end_request(old) do
    Nex.Store.set_page_id(:old)
    Process.put(:nex_session_id, :old)
    Process.put(:nex_flash_snapshot, :old)
    Process.put(:nex_session_dirty, true)
    Process.put(:nex_pending_cookies, [old])
    Process.put(:nex_incoming_cookies, %{old: true})
    Process.put(:unrelated, :keep)

    finish(:response) === :response and Process.get(:nex_page_id) === nil and
      Process.get(:nex_session_id) === nil and Process.get(:nex_flash_snapshot) === nil and
      Process.get(:nex_session_dirty) === nil and Process.get(:nex_pending_cookies) === nil and
      Process.get(:nex_incoming_cookies) === nil and Process.get(:unrelated) === :keep
  end

  defp overlapping_requests do
    parent = self()
    Nex.Store.set_page_id(:parent)
    Process.put(:nex_pending_cookies, [:parent])
    spawn(fn -> send(parent, end_request(:child)) end)

    receive do
      cleared ->
        cleared and Process.get(:nex_page_id) === :parent and
          Process.get(:nex_pending_cookies) === [:parent] and end_request(:parent)
    end
  end

  laws "before send cleanup" do
    law(finish_request, ensures: overlapping_requests(), proof: ~LEAN"lynx_check (depth := 4)")
  end

  # Supply the four header lookup results directly.
  for {:defp, _, [{:final_page?, _, _}, _]} = clause <- source.("handler/lifecycle") do
    clause =
      Macro.prewalk(clause, fn
        {:get_req_header, _, [conn, "x-nex-prefetch"]} -> quote(do: unquote(conn).prefetch)
        {:get_req_header, _, [conn, "sec-purpose"]} -> quote(do: unquote(conn).purpose)
        {:get_resp_header, _, [conn, "content-type"]} -> quote(do: unquote(conn).types)
        {:get_resp_header, _, [conn, "location"]} -> quote(do: unquote(conn).location)
        ast -> ast
      end)

    Code.eval_quoted(clause, [], __ENV__)
  end

  defp page(prefetch, purpose, types, location) do
    final_page?(%{
      method: "GET",
      status: 200,
      prefetch: prefetch,
      purpose: purpose,
      types: types,
      location: location
    })
  end

  laws "flash consumption eligibility" do
    law(html(extra),
      ensures: page([], [], ["text/html; charset=utf-8", extra], []),
      proof: ~LEAN"set_option maxRecDepth 16000 in rfl"
    )

    law(purpose(types),
      ensures: page([], ["prefetch"], types, []) === false,
      proof: ~LEAN"set_option maxRecDepth 16000 in rfl"
    )

    law(redirect(url),
      ensures: page([], [], ["text/html"], [url]) === false,
      proof: ~LEAN"set_option maxRecDepth 16000 in rfl"
    )

    law(json(extra),
      ensures: page([], [], ["application/json", extra], []) === false,
      proof: ~LEAN"set_option maxRecDepth 16000 in rfl"
    )

    law(post(status),
      ensures: final_page?(%{method: "POST", status: status}) === false,
      proof: ~LEAN"rfl"
    )

    law(error(headers),
      ensures: final_page?(%{method: "GET", status: 500, types: headers}) === false,
      proof: ~LEAN"rfl"
    )
  end
end
