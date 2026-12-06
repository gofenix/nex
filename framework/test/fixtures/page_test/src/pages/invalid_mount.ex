defmodule PageTestApp.Pages.InvalidMount do
  def mount(req), do: PageTestApp.Api.Response.get(req)
end
