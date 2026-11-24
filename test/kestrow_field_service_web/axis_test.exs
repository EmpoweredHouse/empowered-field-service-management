defmodule KestrowFieldServiceWeb.AxisTest do
  use ExUnit.Case, async: true

  alias KestrowFieldServiceWeb.Axis

  # Two weeks from Monday 4 January 2027, at 14 px a day.
  @days Axis.weekdays(~D[2027-01-04], 2)

  describe "clip/4" do
    test "a bar inside the axis is the span" do
      assert Axis.clip(@days, ~D[2027-01-05], ~D[2027-01-07], 14) == {14, 40}
    end

    test "a bar that starts before the axis starts at its edge" do
      assert Axis.clip(@days, ~D[2026-12-28], ~D[2027-01-05], 14) == {0, 26}
    end

    test "a bar that ends after the axis ends at its edge" do
      assert Axis.clip(@days, ~D[2027-01-14], ~D[2027-01-22], 14) == {112, 26}
    end

    test "a bar wider than the axis fills it" do
      assert Axis.clip(@days, ~D[2026-12-01], ~D[2027-02-01], 14) == {0, 10 * 14 - 2}
    end

    test "a bar off the axis is not drawn" do
      assert Axis.clip(@days, ~D[2026-12-14], ~D[2027-01-03], 14) == nil
      assert Axis.clip(@days, ~D[2027-01-16], ~D[2027-01-29], 14) == nil
      assert Axis.clip(@days, ~D[2027-01-07], ~D[2027-01-05], 14) == nil
      assert Axis.clip([], ~D[2027-01-05], ~D[2027-01-07], 14) == nil
    end

    test "a bar with a day missing is a mistake, not a bar off the axis" do
      # Read at run time, as a row's missing day is: the compiler refuses a literal nil here.
      missing = Application.get_env(:kestrow_field_service, :no_such_day)

      assert_raise FunctionClauseError, fn -> Axis.clip(@days, ~D[2027-01-05], missing, 14) end
    end
  end

  describe "monday/1" do
    test "names the Monday of the week of the date" do
      assert Axis.monday("2027-01-04") == ~D[2027-01-04]
      assert Axis.monday("2027-01-07") == ~D[2027-01-04]
      assert Axis.monday("2027-01-10") == ~D[2027-01-04]
    end

    test "names nothing for anything that is not a date" do
      assert Axis.monday(nil) == nil
      assert Axis.monday("") == nil
      assert Axis.monday("next week") == nil
      assert Axis.monday("2027-02-30") == nil
    end

    test "names nothing outside the years the charts draw" do
      assert Axis.monday("-0002-01-04") == nil
      assert Axis.monday("1999-12-27") == nil
      assert Axis.monday("2101-01-03") == nil
      assert Axis.monday("2100-12-31") == ~D[2100-12-27]
    end
  end
end
