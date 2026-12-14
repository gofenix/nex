defmodule AuthDemo.Api.SetTheme do
  use Nex

  def post(req) do
    with :ok <- Nex.CSRF.validate(req) do
      theme = if req.body["theme"] == "dark", do: "dark", else: "light"

      Cookie.put(:theme, theme, max_age: 86_400 * 30, http_only: false)
      Flash.put(:info, "Theme set to #{theme}!")
      Nex.redirect("/")
    else
      _ -> Nex.status(403)
    end
  end
end
