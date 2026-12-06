defmodule Nex.HTMXTest do
  use ExUnit.Case, async: true
  import Phoenix.Component
  import Nex.HTMX

  alias Nex.{Req, Response}

  describe "HTMX request inspection" do
    test "reads all six headers from requests with mixed-case names" do
      conn = %Plug.Conn{
        req_headers: [
          {"HX-Request", "true"},
          {"hX-BoOsTeD", "true"},
          {"HX-Target", "results"},
          {"HX-Trigger-Name", "search"},
          {"HX-Trigger", "submit-search"},
          {"HX-Current-URL", "https://example.com/search?q=Nex"}
        ]
      }

      req = Req.from_plug_conn(conn)

      assert request?(req)
      assert boosted?(req)
      assert target(req) == "results"
      assert trigger_name(req) == "search"
      assert trigger_id(req) == "submit-search"
      assert current_url(req) == "https://example.com/search?q=Nex"
    end

    test "handles absent headers" do
      req = Req.from_plug_conn(%Plug.Conn{})

      refute request?(req)
      refute boosted?(req)
      assert target(req) == nil
      assert trigger_name(req) == nil
      assert trigger_id(req) == nil
      assert current_url(req) == nil
    end

    test "request?/1 accepts any non-empty binary except false" do
      assert request?(%Req{headers: %{"hx-request" => "custom"}})

      for value <- ["", "false", true] do
        refute request?(%Req{headers: %{"hx-request" => value}})
      end
    end

    test "boosted?/1 requires the exact true value" do
      for value <- ["", "false", "TRUE", true] do
        refute boosted?(%Req{headers: %{"hx-boosted" => value}})
      end
    end
  end

  describe "HTMX header helpers" do
    test "push_url/2 adds hx-push-url header to HEEx" do
      assigns = %{}
      heex = ~H"<div>Hello</div>"
      resp = push_url(heex, "/new-path")

      assert %Response{} = resp
      assert resp.status == 200
      assert resp.headers["hx-push-url"] == "/new-path"
      assert is_struct(resp.body, Phoenix.LiveView.Rendered)
    end

    test "push_url/2 adds hx-push-url header to existing Response" do
      resp = %Response{status: 201, body: "OK"}
      updated_resp = push_url(resp, "/new-path")

      assert updated_resp.status == 201
      assert updated_resp.headers["hx-push-url"] == "/new-path"
    end

    test "replace_url/2 adds hx-replace-url header" do
      assigns = %{}
      resp = replace_url(~H"<div>Hello</div>", "/replace")
      assert resp.headers["hx-replace-url"] == "/replace"
    end

    test "retarget/2 adds hx-retarget header" do
      assigns = %{}
      resp = retarget(~H"<div>Hello</div>", "#target-id")
      assert resp.headers["hx-retarget"] == "#target-id"
    end

    test "reswap/2 adds hx-reswap header" do
      assigns = %{}
      resp = reswap(~H"<div>Hello</div>", "beforeend")
      assert resp.headers["hx-reswap"] == "beforeend"
    end
  end

  describe "HTMX trigger merging" do
    test "trigger/2 with simple string" do
      assigns = %{}
      resp = trigger(~H"<div></div>", "event-one")
      assert resp.headers["hx-trigger"] == "event-one"
    end

    test "trigger/3 with details map encodes as JSON" do
      assigns = %{}
      resp = trigger(~H"<div></div>", "event-two", %{id: 1})
      assert Jason.decode!(resp.headers["hx-trigger"]) == %{"event-two" => %{"id" => 1}}
    end

    test "trigger/2 merges multiple string events" do
      assigns = %{}
      resp =
        ~H"<div></div>"
        |> trigger("event-one")
        |> trigger("event-two")

      assert resp.headers["hx-trigger"] == "event-one, event-two"
    end

    test "trigger/3 merges string and map events into JSON" do
      assigns = %{}
      resp =
        ~H"<div></div>"
        |> trigger("event-one")
        |> trigger("event-two", %{foo: "bar"})

      assert Jason.decode!(resp.headers["hx-trigger"]) == %{
               "event-one" => %{},
               "event-two" => %{"foo" => "bar"}
             }
    end

    test "trigger/3 merges multiple map events into JSON" do
      assigns = %{}
      resp =
        ~H"<div></div>"
        |> trigger("event-one", %{a: 1})
        |> trigger("event-two", %{b: 2})

      assert Jason.decode!(resp.headers["hx-trigger"]) == %{
               "event-one" => %{"a" => 1},
               "event-two" => %{"b" => 2}
             }
    end

    test "trigger_after_swap/2 adds HX-Trigger-After-Swap header" do
      assigns = %{}
      resp = trigger_after_swap(~H"<div></div>", "after-swap-event")
      assert resp.headers["hx-trigger-after-swap"] == "after-swap-event"
    end

    test "trigger_after_swap/3 with detail map encodes as JSON" do
      assigns = %{}
      resp = trigger_after_swap(~H"<div></div>", "after-swap-evt", %{x: 1})
      assert Jason.decode!(resp.headers["hx-trigger-after-swap"]) == %{"after-swap-evt" => %{"x" => 1}}
    end

    test "trigger_after_settle/2 adds HX-Trigger-After-Settle header" do
      assigns = %{}
      resp = trigger_after_settle(~H"<div></div>", "after-settle-event")
      assert resp.headers["hx-trigger-after-settle"] == "after-settle-event"
    end

    test "trigger_after_settle/3 merges with existing string trigger" do
      assigns = %{}
      resp =
        ~H"<div></div>"
        |> trigger_after_settle("evt-a")
        |> trigger_after_settle("evt-b", %{data: true})

      assert Jason.decode!(resp.headers["hx-trigger-after-settle"]) == %{
               "evt-a" => %{},
               "evt-b" => %{"data" => true}
             }
    end
  end
end
