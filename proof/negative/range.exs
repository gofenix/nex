defmodule NexRangeNegativeControlTest do
  use ExUnit.Case
  use Lynx.Case
  alias NexBase.Query

  # Keep the production pagination calculation but deliberately drop its row filter.
  defp broken_range(q), do: %{NexBase.range(q, 1, 2) | filters: []}

  laws "range must preserve a nonempty filter" do
    cutoff(Enumerable)
    cutoff(ArgumentError)
    cutoff(RuntimeError)
    cutoff(Exception)
    cutoff(Kernel)
    cutoff(&Access.fetch/2)

    law(dropped_filter,
      ensures: broken_range(NexBase.eq(%Query{}, :team, "red")).filters === [{:eq, :team, "red"}],
      proof: ~LEAN"""
      refine ⟨0, fun depth _ => ?_⟩
      rfl
      """
    )
  end
end
