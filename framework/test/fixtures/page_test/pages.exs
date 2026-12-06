Code.require_file("src/api/response.ex", __DIR__)
Code.require_file("src/pages/invalid_mount.ex", __DIR__)
Code.require_file("src/pages/users/[id].ex", __DIR__)
Code.require_file("src/api/users/[id].ex", __DIR__)

defmodule PageTestApp.Pages.Index do
  use Nex

  def mount(_req), do: %{title: "Home"}
  def render(assigns), do: {:safe, "<h1>#{assigns.title}</h1>"}

  def increment(_req) do
    Nex.html("<p>incremented</p>")
  end

  def redirect_action(_req), do: Nex.redirect("/home")

  def refresh_action(_req), do: Nex.refresh()

  def empty_action(_req), do: Nex.empty()

  def json_action(_req), do: Nex.json(%{ok: true})

  def response_action(req), do: PageTestApp.Api.Response.get(req)
end

defmodule PageTestApp.Pages.RedirectTest do
  use Nex

  def mount(_req), do: Nex.redirect("/login", headers: %{"HX-Trigger" => "navigating"})
  def render(_assigns), do: "should not see this"
end

defmodule PageTestApp.Pages.RedirectStatus do
  use Nex

  def mount(_req),
    do: Nex.redirect("/moved", status: 301, headers: %{"HX-Trigger" => "navigating"})

  def render(_assigns), do: "should not see this"
end

defmodule PageTestApp.Pages.NotFound do
  use Nex

  def mount(_req), do: Nex.status(404)
  def render(_assigns), do: "should not see this"
end

defmodule PageTestApp.Pages.NoMount do
  use Nex
  # Intentionally no mount/1 — should default to %{}

  def render(assigns) do
    assigns = Map.put_new(assigns, :name, "world")

    {:safe,
     """
     <p>Hello #{assigns.name}</p>
     <FoRm method="POST"></FoRm>
     <form hx-delete="/todos"></form>
     <form method="get"></form>
     <FORM method="post" hx-post="/todos"></FORM>
     """}
  end
end

defmodule PageTestApp.Pages.Action do
  use Nex

  def mount(_req), do: %{count: 0}
  def render(assigns), do: "Count: #{assigns.count}"

  def increment(_req) do
    Nex.html("<p>incremented</p>")
  end

  def redirect_action(_req), do: Nex.redirect("/home")

  def refresh_action(_req), do: Nex.refresh()

  def empty_action(_req), do: Nex.empty()

  def json_action(_req), do: Nex.json(%{ok: true})
end

defmodule PageTestApp.Api.Health do
  use Nex

  def get(_req), do: Nex.json(%{status: "ok"})
  def post(_req), do: Nex.json(%{created: true}, status: 201)
end

defmodule PageTestApp.Pages.App do
  def render(assigns) do
    "<app>#{assigns.inner_content}</app>"
  end
end

defmodule PageTestApp.Pages.Document do
  def render(assigns) do
    "<!DOCTYPE custom><head><title>#{assigns.title}</title></head><body>#{assigns.inner_content}</body>"
  end
end
