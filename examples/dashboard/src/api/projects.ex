defmodule Dashboard.Api.Projects do
  use Nex
  alias Dashboard.{Accounts, Workspace}

  def get(_req) do
    with %{"id" => id} <- Accounts.current_user(),
         {:ok, projects} <- Workspace.list_projects(id) do
      Nex.json(%{projects: Enum.map(projects, &Map.take(&1, ~w(id name plan)))})
    else
      nil -> Nex.json(%{error: "Sign in required."}, status: 401)
      _ -> Nex.json(%{error: "Could not load projects."}, status: 500)
    end
  end
end
