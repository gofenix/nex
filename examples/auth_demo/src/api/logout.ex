defmodule AuthDemo.Api.Logout do
  use Nex

  def post(req) do
    with :ok <- Nex.CSRF.validate(req) do
      Session.clear()
      Flash.put(:success, "Logged out successfully.")
      Nex.redirect("/")
    else
      _ -> Nex.status(403)
    end
  end
end
