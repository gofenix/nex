defmodule Nex.Utils do
  @moduledoc "Shared utility functions used across the Nex framework."
  @doc "Safely converts a string to an existing atom."
  @spec safe_to_existing_atom(String.t()) :: {:ok, atom()} | :error
  def safe_to_existing_atom(string) do
    {:ok, String.to_existing_atom(string)}
  rescue
    ArgumentError -> :error
  end

  @doc "Normalizes a module name into a dotted Elixir module string."
  @spec normalize_module_name(module() | String.t()) :: String.t()
  def normalize_module_name(module_name) when is_atom(module_name) do
    module_name
    |> Module.split()
    |> Enum.join(".")
  end

  def normalize_module_name(module_name) when is_binary(module_name) do
    String.trim_leading(module_name, "Elixir.")
  end

  @doc "Safely converts a module name string to an existing module."
  @spec safe_to_existing_module(module() | String.t()) :: {:ok, module()} | :error
  def safe_to_existing_module(module_name) do
    with {:ok, module} <- safe_to_existing_atom("Elixir.#{normalize_module_name(module_name)}"),
         true <- Code.ensure_loaded?(module),
         do: {:ok, module},
         else: (_ -> :error)
  end

  @doc "Generates a cryptographically secure random token."
  @spec generate_token(pos_integer()) :: String.t()
  def generate_token(length \\ 24) do
    length
    |> :crypto.strong_rand_bytes()
    |> Base.url_encode64(padding: false)
  end

  @doc "Generates a cryptographically secure random hex string."
  @spec generate_hex(pos_integer()) :: String.t()
  def generate_hex(length), do: :crypto.strong_rand_bytes(length) |> Base.encode16(case: :lower)
end
