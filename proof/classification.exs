defmodule NexClassificationProofTest do
  use ExUnit.Case
  use Lynx.Case

  laws "page callbacks are not actions" do
    cutoff(&String.starts_with?/2)

    law(callbacks(name),
      requires:
        name in [
          :mount,
          :render,
          :layout,
          :head,
          :paths,
          :render_mode,
          :module_info,
          :behaviour_info
        ],
      ensures: Nex.RouteDiscovery.action?(name) === false,
      proof: ~LEAN"""
      simp [«callbacks:requires/1»] at requires
      by_cases h0 : name = Lynx.Term.atom "mount"
      · subst name; rfl
      by_cases h1 : name = Lynx.Term.atom "render"
      · subst name; rfl
      by_cases h2 : name = Lynx.Term.atom "layout"
      · subst name; rfl
      by_cases h3 : name = Lynx.Term.atom "head"
      · subst name; rfl
      by_cases h4 : name = Lynx.Term.atom "paths"
      · subst name; rfl
      by_cases h5 : name = Lynx.Term.atom "render_mode"
      · subst name; rfl
      by_cases h6 : name = Lynx.Term.atom "module_info"
      · subst name; rfl
      have h := requires h0 h1 h2 h3 h4 h5 h6
      subst name; rfl
      """
    )
  end

  laws "atom request methods" do
    cutoff(&String.downcase/1)

    law(atom_method(method),
      requires: is_atom(method),
      ensures:
        Nex.CSRF.protected_method?(method) ===
          method in [:delete, :patch, :put, :post],
      proof: ~LEAN"""
      cases method <;> simp [«atom_method:requires/1»] at requires
      rename_i name
      by_cases hp : name = "post" <;> by_cases hu : name = "put" <;>
        by_cases ha : name = "patch" <;> by_cases hd : name = "delete" <;>
        simp [«atom_method:ensures/1», Elixir.Nex.CSRF.«protected_method?/1», hp, hu, ha, hd]
      """
    )
  end
end
