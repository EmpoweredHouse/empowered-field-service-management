defmodule KestrowFieldService.ClockTest do
  # The real clock, held to its behaviour's types by Hammox.
  use ExUnit.Case, async: true
  use Hammox.Protect, module: KestrowFieldService.ClockImpl, behaviour: KestrowFieldService.Clock

  alias KestrowFieldService.Clock

  test "tells the time in UTC and the date in London" do
    assert %DateTime{time_zone: "Etc/UTC"} = now()
    assert today() == Clock.date_of(DateTime.utc_now())
  end

  test "a day is London's: the same as UTC's in winter, an hour ahead in summer" do
    assert Clock.date_of(~U[2026-11-25 23:30:00Z]) == ~D[2026-11-25]
    assert Clock.date_of(~U[2027-06-30 23:30:00Z]) == ~D[2027-07-01]
  end

  test "a day starts at midnight in London, which is 23:00 UTC the day before in summer" do
    assert Clock.midnight(~D[2026-11-25]) == ~U[2026-11-25 00:00:00Z]
    assert Clock.midnight(~D[2027-07-01]) == ~U[2027-06-30 23:00:00Z]
  end
end
