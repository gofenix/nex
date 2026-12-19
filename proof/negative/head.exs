defmodule NexNegativeControlTest do
  use ExUnit.Case
  use Lynx.Case

  laws "incorrect classification of head" do
    cutoff(&String.starts_with?/2)

    law(head_is_action,
      ensures: Nex.RouteDiscovery.action?(:head) === true,
      proof: ~LEAN"""
      rfl
      """
    )
  end
end
