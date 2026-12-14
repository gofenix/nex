defmodule Dashboard.Api.Login do
  use Nex
  alias Dashboard.Accounts

  def post(req) do
    case Nex.CSRF.validate(req) do
      :ok -> authenticate(req)
      _ -> Nex.status(403)
    end
  end

  defp authenticate(req) do
    case Accounts.authenticate_user(req.body["email"], req.body["password"]) do
      {:ok, user} ->
        sign_in(user, "Welcome back, #{user["name"]}.")

      {:error, message} ->
        Flash.put(:error, message)
        Nex.redirect("/login")
    end
  end

  defp sign_in(user, message) do
    Session.clear()
    Session.put(:user_id, user["id"])
    Flash.put(:success, message)
    Nex.redirect("/dashboard")
  end
end
