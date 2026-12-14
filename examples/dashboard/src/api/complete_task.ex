defmodule Dashboard.Api.CompleteTask do
  use Nex
  alias Dashboard.{Accounts, Workspace}

  def post(req) do
    with :ok <- Nex.CSRF.validate(req),
         %{"id" => id} <- Accounts.current_user() do
      case Workspace.complete_task(id, req.body || %{}) do
        {:ok, project_id} ->
          Nex.redirect("/dashboard?project=#{project_id}")

        {:error, message} ->
          Flash.put(:error, message)
          Nex.redirect("/dashboard")
      end
    else
      nil -> Nex.redirect("/login")
      _ -> Nex.status(403)
    end
  end
end
