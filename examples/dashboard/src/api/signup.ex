defmodule Dashboard.Api.Signup do
  use Nex
  alias Dashboard.Accounts

  def post(req) do
    case Nex.CSRF.validate(req) do
      :ok -> authenticate(req)
      _ -> Nex.status(403)
    end
  end

  defp authenticate(req) do
    with {:ok, user} <- Accounts.register_user(req.body),
         attrs = %{"name" => user["name"] <> "'s first project"},
         {:ok, _result} <- Dashboard.Workspace.create_project(user["id"], attrs) do
      sign_in(user, "Account created. Your workspace is ready.")
    else
      {:error, message} ->
        Flash.put(
          :error,
          if(is_binary(message), do: message, else: "Could not create your account.")
        )

        Nex.redirect("/signup")
    end
  end

  defp sign_in(user, message) do
    Session.clear()
    Session.put(:user_id, user["id"])
    Flash.put(:success, message)
    Nex.redirect("/dashboard")
  end
end
