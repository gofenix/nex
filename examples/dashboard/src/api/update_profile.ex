defmodule Dashboard.Api.UpdateProfile do
  use Nex
  alias Dashboard.Accounts

  def post(req) do
    with :ok <- Nex.CSRF.validate(req),
         %{"id" => id} <- Accounts.current_user() do
      case Accounts.update_profile(id, req.body["name"]) do
        {:ok, _} -> Flash.put(:success, "Profile saved.")
        {:error, reason} when is_binary(reason) -> Flash.put(:error, reason)
        _ -> Flash.put(:error, "Could not save your profile.")
      end

      Nex.redirect("/settings")
    else
      nil -> Nex.redirect("/login")
      _ -> Nex.status(403)
    end
  end
end
