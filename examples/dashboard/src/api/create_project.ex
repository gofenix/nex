defmodule Dashboard.Api.CreateProject do
  use Nex
  alias Dashboard.{Accounts, Workspace}

  def post(req) do
    with :ok <- Nex.CSRF.validate(req),
         %{"id" => id} <- Accounts.current_user() do
      case Workspace.create_project(id, req.body) do
        {:ok, _} -> Flash.put(:success, "Project created.")
        {:error, message} when is_binary(message) -> Flash.put(:error, message)
        {:error, _} -> Flash.put(:error, "Could not update the project.")
      end

      Nex.redirect("/dashboard")
    else
      nil -> Nex.redirect("/login")
      _ -> Nex.status(403)
    end
  end
end
