defmodule KestrowFieldService.Kitting.ReadyBy do
  @moduledoc """
  The day a kit line can be ready, and an order's kit, counted from today while a line is still
  open: a line to pick is ready today, one to order today plus its lead days. A line opened weeks
  ago and still not ordered is not ready by a day long past, so its date moves with today until
  someone marks it. A line in stock, ordered or received keeps the day the warehouse gave it.

  The kit lines' query and the order's `kit_ready_by` (`order_status`, `schedule_board`, and the
  kitted stage the timeline plans) read it, so every page counts the same way.
  """

  alias KestrowFieldService.Kitting.KitLines

  @doc "The day `line` can be ready, on `today`."
  @spec line(map(), Date.t()) :: Date.t()
  def line(%{status: :open, from_stock: true, ready_by: day}, today), do: later(day, today)

  def line(%{status: :open, lead_days: lead_days, ready_by: day}, today),
    do: later(day, Date.add(today, lead_days))

  def line(%{ready_by: day}, _today), do: day

  @doc """
  The day each of `order_ids`' kits can be ready, on `today`: its latest line's. An order with no
  kit line is left out.
  """
  @spec orders([String.t()], Date.t()) :: %{String.t() => Date.t()}
  def orders(order_ids, today) do
    order_ids
    |> KitLines.of_orders()
    |> Enum.group_by(& &1.order_id, &line(&1, today))
    |> Map.new(fn {order_id, days} -> {order_id, Enum.max(days, Date)} end)
  end

  defp later(a, b), do: Enum.max([a, b], Date)
end
