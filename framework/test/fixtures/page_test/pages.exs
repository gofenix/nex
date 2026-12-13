Code.require_file("src/api/health.ex", __DIR__)
Code.require_file("src/pages/action.ex", __DIR__)
Code.require_file("src/pages/index.ex", __DIR__)
Code.require_file("src/api/response.ex", __DIR__)
Code.require_file("src/pages/invalid_mount.ex", __DIR__)
Code.require_file("src/pages/users/[id].ex", __DIR__)
Code.require_file("src/api/users/[id].ex", __DIR__)

defmodule PageTestApp.Pages.RedirectTest do
  use Nex

  def mount(_req), do: Nex.redirect("/login", headers: %{"X-Navigation" => "navigating"})
  def render(_assigns), do: "should not see this"
end

defmodule PageTestApp.Pages.RedirectStatus do
  use Nex

  def mount(_req),
    do: Nex.redirect("/moved", status: 301, headers: %{"X-Navigation" => "navigating"})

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
     <form action="/search"></form>
     <form method="get"></form>
     <FORM method="post" action="/users/42/save"><input name="name" value="Alice"></FORM>
     """}
  end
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
