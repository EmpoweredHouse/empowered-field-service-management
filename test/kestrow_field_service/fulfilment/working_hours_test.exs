defmodule KestrowFieldService.Fulfilment.WorkingHoursTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Fulfilment.WorkingHours

  describe "answer_due/1" do
    test "four hours on, inside one working day" do
      # Tuesday 24 November 2026, 09:30 in London (GMT).
      assert WorkingHours.answer_due(~U[2026-11-24 09:30:00Z]) == ~U[2026-11-24 13:30:00Z]
      assert WorkingHours.answer_due(~U[2026-11-24 13:00:00Z]) == ~U[2026-11-24 17:00:00Z]
    end

    test "the hours left at the close carry to the next working day's opening" do
      assert WorkingHours.answer_due(~U[2026-11-24 15:00:00Z]) == ~U[2026-11-25 11:00:00Z]
    end

    test "a Friday afternoon's carry to Monday" do
      assert WorkingHours.answer_due(~U[2026-11-27 16:00:00Z]) == ~U[2026-11-30 12:00:00Z]
    end

    test "outside working hours, the clock starts at the next opening" do
      assert WorkingHours.answer_due(~U[2026-11-24 07:12:00Z]) == ~U[2026-11-24 13:00:00Z]
      assert WorkingHours.answer_due(~U[2026-11-24 17:00:00Z]) == ~U[2026-11-25 13:00:00Z]
      assert WorkingHours.answer_due(~U[2026-11-28 10:00:00Z]) == ~U[2026-11-30 13:00:00Z]
    end

    test "bank holidays are not working days" do
      # Christmas falls on a Friday in 2026, Boxing Day's holiday on Monday 28 December.
      assert WorkingHours.answer_due(~U[2026-12-24 16:00:00Z]) == ~U[2026-12-29 12:00:00Z]

      # The Thursday evening before Easter 2027 to 13:00 on the Tuesday after, in summer time by
      # then: the longest wait there is.
      assert WorkingHours.answer_due(~U[2027-03-25 17:30:00Z]) == ~U[2027-03-30 12:00:00Z]
    end

    test "the hours are London's in British summer time" do
      # 08:30 UTC is 09:30 in London on 1 June 2027.
      assert WorkingHours.answer_due(~U[2027-06-01 08:30:00Z]) == ~U[2027-06-01 12:30:00Z]
      assert WorkingHours.answer_due(~U[2027-06-01 07:30:00Z]) == ~U[2027-06-01 12:00:00Z]
    end

    test "to the second, in UTC" do
      assert WorkingHours.answer_due(~U[2026-11-24 09:30:15.123456Z]) == ~U[2026-11-24 13:30:15Z]
    end
  end
end
