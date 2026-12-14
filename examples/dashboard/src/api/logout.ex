defmodule Dashboard.Api.Logout do
  use Nex

  def post(req) do
    with :ok <- Nex.CSRF.validate(req) do
      Session.clear()
      Flash.put(:success, "You have been signed out.")
      Nex.redirect("/")
    else
      _ -> Nex.status(403)
    end
  end
end
