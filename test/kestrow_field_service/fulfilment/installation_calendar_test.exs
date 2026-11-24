defmodule KestrowFieldService.Fulfilment.InstallationCalendarTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Fulfilment.InstallationCalendar

  test "the bank holidays GOV.UK publishes for 2026 to 2028, by their rules" do
    assert InstallationCalendar.bank_holidays(2026) ==
             ~w(2026-01-01 2026-04-03 2026-04-06 2026-05-04 2026-05-25 2026-08-31 2026-12-25 2026-12-28)
             |> Enum.map(&Date.from_iso8601!/1)

    assert InstallationCalendar.bank_holidays(2027) ==
             ~w(2027-01-01 2027-03-26 2027-03-29 2027-05-03 2027-05-31 2027-08-30 2027-12-27 2027-12-28)
             |> Enum.map(&Date.from_iso8601!/1)

    assert InstallationCalendar.bank_holidays(2028) ==
             ~w(2028-01-03 2028-04-14 2028-04-17 2028-05-01 2028-05-29 2028-08-28 2028-12-25 2028-12-26)
             |> Enum.map(&Date.from_iso8601!/1)
  end

  test "a year no list reached has its own: 2031's Christmas on a Thursday, Easter on 13 April" do
    assert InstallationCalendar.bank_holidays(2031) ==
             ~w(2031-01-01 2031-04-11 2031-04-14 2031-05-05 2031-05-26 2031-08-25 2031-12-25 2031-12-26)
             |> Enum.map(&Date.from_iso8601!/1)

    refute InstallationCalendar.working_day(~D[2031-04-11])
    assert InstallationCalendar.working_day(~D[2031-04-15])
  end

  test "New Year's Day on a Sunday moves to the Monday" do
    assert hd(InstallationCalendar.bank_holidays(2034)) == ~D[2034-01-02]
  end
end
