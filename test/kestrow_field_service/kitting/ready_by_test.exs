defmodule KestrowFieldService.Kitting.ReadyByTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Kitting.ReadyBy

  @today ~D[2026-11-25]

  test "a line to order is ready its lead days from today, however long ago it opened" do
    line = %{status: :open, from_stock: false, lead_days: 14, ready_by: ~D[2026-11-03]}
    assert ReadyBy.line(line, @today) == ~D[2026-12-09]
  end

  test "a line to pick is ready today, however long ago it opened" do
    line = %{status: :open, from_stock: true, lead_days: 14, ready_by: ~D[2026-10-29]}
    assert ReadyBy.line(line, @today) == @today
  end

  test "a line opened today keeps the day it opened with" do
    line = %{status: :open, from_stock: false, lead_days: 14, ready_by: ~D[2026-12-09]}
    assert ReadyBy.line(line, @today) == ~D[2026-12-09]
  end

  test "a line the warehouse marked keeps the day it gave" do
    for status <- [:in_stock, :ordered, :received] do
      line = %{status: status, from_stock: false, lead_days: 14, ready_by: ~D[2026-11-20]}
      assert ReadyBy.line(line, @today) == ~D[2026-11-20]
    end
  end
end
