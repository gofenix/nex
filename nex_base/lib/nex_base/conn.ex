defmodule NexBase.Conn do
  @moduledoc "Database connection configuration created by NexBase.init/1."

  @type t :: %__MODULE__{
          name: atom(),
          adapter: :postgres | :sqlite,
          repo_module: module(),
          repo_config: keyword()
        }

  defstruct [:name, :adapter, :repo_module, :repo_config]
end
