defmodule KestrowFieldService.ClockTest do
  # The real clock, held to its behaviour's types by Hammox.
  use ExUnit.Case, async: true
  use Hammox.Protect, module: KestrowFieldService.ClockImpl, behaviour: KestrowFieldService.Clock

  test "tells the time and the date in UTC" do
    assert %DateTime{time_zone: "Etc/UTC"} = now()
    assert %Date{} = today()
  end
end
