defmodule NexResponsesProofTest do
  use ExUnit.Case
  use Lynx.Case

  laws "websocket adapter messages" do
    law(broadcast(handler, state, message),
      ensures:
        Nex.WebSocket.Adapter.handle_info({:ws_broadcast, message}, {handler, state}) ===
          {:reply, :ok, {:text, message}, {handler, state}},
      proof: ~LEAN"""
      simp [«broadcast:ensures/3», Elixir.Nex.WebSocket.Adapter.«handle_info/2»]
      """
    )

    law(ignore(state),
      ensures: Nex.WebSocket.Adapter.handle_info(:other, state) === {:ok, state},
      proof: ~LEAN"""
      simp [«ignore:ensures/1», Elixir.Nex.WebSocket.Adapter.«handle_info/2»]
      """
    )
  end

  laws "live reload" do
    law(inert_incoming(msg, opts, state),
      ensures: Nex.LiveReloadSocket.handle_in({msg, opts}, state) === {:ok, state},
      proof: ~LEAN"""
      simp [«inert_incoming:ensures/3», Elixir.Nex.LiveReloadSocket.«handle_in/2»]
      """
    )

    law(push_reload(path, state),
      ensures:
        Nex.LiveReloadSocket.handle_info({:reload, path}, state) ===
          {:push, {:text, ~s({"reload":true})}, state},
      proof: ~LEAN"""
      simp [«push_reload:ensures/2», Elixir.Nex.LiveReloadSocket.«handle_info/2»]
      """
    )

    law(ignore_other(msg, state),
      ensures: Nex.LiveReloadSocket.handle_info({:other, msg}, state) === {:ok, state},
      proof: ~LEAN"""
      simp [«ignore_other:ensures/2», Elixir.Nex.LiveReloadSocket.«handle_info/2»]
      """
    )

    law(terminate(reason, state),
      ensures: Nex.LiveReloadSocket.terminate(reason, state) === :ok,
      proof: ~LEAN"""
      rfl
      """
    )
  end

  laws "HTTP constructors" do
    cutoff(&Jason.encode!/1)

    law(html(body, status, headers),
      ensures:
        Nex.html(body, status: status, headers: headers) === %Nex.Response{
          body: body,
          status: status,
          headers: headers,
          content_type: "text/html"
        },
      proof: ~LEAN"""
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(empty(content, status, headers),
      ensures:
        Nex.empty(status: status, headers: headers, content_type: content) === %Nex.Response{
          body: "",
          status: status,
          headers: headers,
          content_type: content
        },
      proof: ~LEAN"""
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(redirect_override(to, old, value),
      ensures:
        Nex.redirect(to, status: 307, headers: %{"location" => old, "x" => value}) ===
          %Nex.Response{
            body: "",
            status: 307,
            headers: %{"location" => to, "x" => value},
            content_type: "text/html"
          },
      proof: ~LEAN"""
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(status_body(code, body),
      requires: is_integer(code),
      ensures: Nex.status(code, body) === Nex.text(body, status: code),
      proof: ~LEAN"""
      cases code <;> simp [«status_body:requires/2»] at requires
      cases body <;> exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(status_update(body, code),
      requires: is_integer(code),
      ensures: Nex.status(Nex.text(body), code) === Nex.text(body, status: code),
      proof: ~LEAN"""
      cases code <;> simp [«status_update:requires/2»] at requires
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(raw_json(body),
      requires: is_binary(body),
      ensures:
        Nex.raw_json(body) === %Nex.Response{
          body: body,
          status: 200,
          headers: %{},
          content_type: "application/json"
        },
      proof: ~LEAN"""
      cases body <;> simp [«raw_json:requires/1»] at requires
      rename_i bits tail valid
      cases tail <;> simp_all
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(text(body),
      ensures:
        Nex.text(body) === %Nex.Response{
          body: body,
          status: 200,
          headers: %{},
          content_type: "text/plain"
        },
      proof: ~LEAN"""
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(redirect(to),
      ensures:
        Nex.redirect(to) === %Nex.Response{
          body: "",
          status: 302,
          headers: %{"location" => to},
          content_type: "text/html"
        },
      proof: ~LEAN"""
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(json(value),
      ensures: Nex.json([value]) === %Nex.Response{body: [value]},
      proof: ~LEAN"""
      simp [«json:ensures/1», Elixir.Nex.«json/1», Elixir.Nex.«json/2»]
      """
    )
  end
end

defmodule NexSocketDefaultsProofTest do
  use ExUnit.Case
  use Lynx.Case
  use Nex.WebSocket

  def handle_message(_, state), do: {:ok, state}

  laws "defaults" do
    law(initial(req),
      ensures: initial_state(req) === %{},
      proof: ~LEAN"""
      rfl
      """
    )

    law(connected(state),
      ensures: handle_connect(state) === {:ok, state},
      proof: ~LEAN"""
      simp [«connected:ensures/1», «handle_connect/1»]
      """
    )

    law(disconnected(state),
      ensures: handle_disconnect(state) === {:ok, state},
      proof: ~LEAN"""
      simp [«disconnected:ensures/1», «handle_disconnect/1»]
      """
    )
  end

  laws "empty session" do
    cutoff(&Nex.Session.load_from_conn/1)

    law(no_cookie(other),
      ensures: Nex.Live.restore_session(%{"other" => other}) === :ok,
      proof: ~LEAN"""
      rfl
      """
    )
  end
end

defmodule NexAdapterInputProofTest do
  use ExUnit.Case
  use Lynx.Case

  laws "binary frame" do
    law(ignore(data, state),
      ensures: Nex.WebSocket.Adapter.handle_in({data, [opcode: :binary]}, state) === {:ok, state},
      proof: ~LEAN"""
      refine ⟨0, ?_⟩
      intro depth _
      exact Erlang.erlang.«=:=/2_self» _
      """
    )
  end
end

defmodule NexWireProofTest do
  use ExUnit.Case
  use Lynx.Case

  import Plug.Conn, only: [get_req_header: 2, get_resp_header: 2]

  for {file, names} <- [
        {"lifecycle", [:final_page?]},
        {"responder", [:encode, :normalize_headers, :normalize_header, :status_message]},
        {"stream", [:format_sse_chunk, :encode_sse_data, :frame_data]}
      ] do
    {:defmodule, _, [_, [do: {:__block__, _, body}]]} =
      Path.expand("../framework/lib/nex/handler/#{file}.ex", __DIR__)
      |> File.read!()
      |> Code.string_to_quoted!()

    found =
      for {:defp, _, [head, _]} = form <- body, reduce: [] do
        acc ->
          fun =
            case head do
              {:when, _, [call | _]} -> elem(call, 0)
              call -> elem(call, 0)
            end

          if fun in names do
            Code.eval_quoted(put_elem(form, 0, :def), [], __ENV__)
            [fun | acc]
          else
            acc
          end
      end

    [] = names -- found
  end

  laws "flash eligibility" do
    cutoff(&Plug.Conn.get_req_header/2)
    cutoff(&Plug.Conn.get_resp_header/2)

    law(post(status),
      ensures: final_page?(%{method: "POST", status: status}) === false,
      proof: ~LEAN"""
      cases status <;> rfl
      """
    )

    law(redirect(headers),
      ensures: final_page?(%{method: "GET", status: 302, resp_headers: headers}) === false,
      proof: ~LEAN"""
      rfl
      """
    )
  end

  laws "encoding" do
    cutoff(&Jason.encode!/1)
    cutoff(&Plug.Conn.Status.reason_phrase/1)
    cutoff(&Enum.reduce/3)
    cutoff(&String.downcase/1)
    cutoff(&String.Chars.to_string/1)

    law(fallbacks(body),
      requires: is_binary(body),
      ensures:
        encode("text/html", nil) === "" and encode("text/plain", false) === "" and
          status_message(404) === "Page Not Found" and normalize_headers(%{}) === %{} and
          encode("application/json", body) === body,
      proof: ~LEAN"""
      cases body <;> simp [«fallbacks:requires/1»] at requires
      rename_i bits tail valid
      cases tail <;> simp_all
      exact Erlang.erlang.«=:=/2_self» _
      """
    )
  end

  laws "SSE" do
    cutoff(&Jason.encode!/1)
    cutoff(&String.split/2)
    cutoff(&Enum.join/2)
    cutoff(&String.contains?/2)
    cutoff(&ArgumentError.exception/1)
    cutoff(&String.Chars.to_string/1)

    law(sse_binary(data),
      requires: is_binary(data),
      ensures: encode_sse_data(data) === data,
      proof: ~LEAN"""
      cases data <;> simp [«sse_binary:requires/1»] at requires
      rename_i bits tail valid
      cases tail <;> simp_all
      exact Erlang.erlang.«=:=/2_self» _
      """
    )

    law(preframed(),
      ensures:
        format_sse_chunk("data: a\n\n") === "data: a\n\n" and
          format_sse_chunk("event: x\ndata: b\n\n") === "event: x\ndata: b\n\n",
      proof: ~LEAN"""
      set_option maxRecDepth 8192 in rfl
      """
    )

    law(raw(data),
      requires: is_binary(data),
      ensures: format_sse_chunk({:raw, data}) === data,
      proof: ~LEAN"""
      cases data <;> simp [«raw:requires/1»] at requires
      rename_i bits tail valid
      cases tail <;> simp_all
      exact Erlang.erlang.«=:=/2_self» _
      """
    )
  end
end

defmodule NexCookieProofTest do
  use ExUnit.Case
  use Lynx.Case

  def isolation do
    parent = self()
    Nex.Cookie.load_from_conn(%{cookies: %{viewer: :parent}})

    spawn(fn ->
      no_inheritance = Nex.Cookie.all() === %{}
      Nex.Cookie.load_from_conn(%{cookies: %{viewer: :child}})
      send(parent, no_inheritance and Nex.Cookie.all() === %{viewer: :child})
    end)

    receive do
      result -> result and Nex.Cookie.all() === %{viewer: :parent} and clear()
    end
  end

  def clear do
    Nex.Cookie.load_from_conn(%{cookies: %{viewer: :current}})
    Process.put(:nex_pending_cookies, [:pending])
    Nex.Cookie.clear_process_state()
    Nex.Cookie.all() === %{} and Process.get(:nex_pending_cookies) === nil
  end

  laws "request cookies" do
    cutoff(&Plug.Conn.fetch_cookies/1)
    law(no_inheritance, ensures: isolation(), proof: ~LEAN"lynx_check")
  end

  laws "page identification" do
    cutoff(&Nex.Utils.generate_hex/1)

    law(header_wins(other),
      ensures:
        Nex.Handler.Page.page_id_from_request(%{
          req_headers: [{"x-nex-page-id", "first"}, {"x-nex-page-id", "next"}],
          body_params: %{"_nex_page_id" => other}
        }) === "first",
      proof: ~LEAN"""
      rfl
      """
    )
  end
end
