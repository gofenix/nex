defmodule Nex.New.Messages do
  @moduledoc false

  defdelegate success_message(name, starter, deps_installed, base_path \\ "."), to: Nex.New.Legacy
end
