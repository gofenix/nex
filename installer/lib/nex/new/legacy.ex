defmodule Nex.New.Legacy do
  @moduledoc false

  def normalize_starter(nil), do: :basic
  def normalize_starter("basic"), do: :basic
  def normalize_starter("saas"), do: :saas

  def normalize_starter(other) do
    Mix.raise("Unknown starter #{inspect(other)}. Available starters: basic, saas")
  end

  def starter_label(:basic), do: ""
  def starter_label(:saas), do: " (starter: saas)"

  def skip_deps_install?, do: System.get_env("NEX_NEW_SKIP_DEPS") == "1"

  defp cd_instructions(name, base_path) when base_path in [".", nil], do: name
  defp cd_instructions(name, base_path), do: Path.join(base_path, name)

  def success_message(name, starter, deps_installed, base_path \\ ".")
      when starter in [:basic, :saas] and is_boolean(deps_installed) do
    {title, starter_note} =
      case starter do
        :basic -> {"Project created successfully!", ""}
        :saas ->
          {"SaaS starter created successfully!",
           "The starter will bootstrap its SQLite schema on first run.\n"}
      end

    deps_note = unless deps_installed, do: "\nDependencies were not installed automatically.\n"
    deps_command = unless deps_installed, do: "    mix deps.get\n"

    """

    ✅ #{title}
    #{deps_note}
    Next steps:

        cd #{cd_instructions(name, base_path)}
    #{deps_command}    mix nex.dev

    #{starter_note}Then open http://localhost:4000 in your browser.
    """
  end

  def valid_name?(name) do
    reserved = ["elixir", "mix", "nex", "nex_core", "node", "phoenix", "proxy"]
    Regex.match?(~r/^[a-z][a-z0-9_]*$/, name) and name not in reserved
  end

  def nex_core_version do
    case Application.spec(:nex_new, :vsn) do
      nil -> "0.4.2"
      vsn -> List.to_string(vsn)
    end
  end

  def project_skill_path, do: ".agents/skills/nex-project/SKILL.md"
end
