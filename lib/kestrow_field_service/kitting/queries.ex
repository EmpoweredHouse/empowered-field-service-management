defmodule KestrowFieldService.Kitting.KitLinesQuery do
  @moduledoc """
  `Kitting`'s `kit_lines` query: one order's kit, or every kit, line by line, each line still
  open ready by a day counted from today (`KestrowFieldService.Kitting.ReadyBy`).
  """

  use KestrowFieldService.Contracts.Kitting, query: :kit_lines

  import Ecto.Query

  alias KestrowFieldService.Clock
  alias KestrowFieldService.Kitting.ReadyBy

  @impl true
  def kit_lines(%KitLines{order_id: order_id, from: from}, _ctx) do
    today = Clock.current().today()

    Row
    |> for_order(order_id, from || Date.add(today, -28))
    |> order_by([r], [r.order_id, r.sku])
    |> EhosContract.Config.fetch!(:repo).all()
    |> Enum.map(&%{&1 | ready_by: ReadyBy.line(&1, today)})
  end

  # Without an order: every line still open or ordered, and those settled since `from`.
  defp for_order(query, nil, from),
    do: where(query, [r], r.status in ^[:open, :ordered] or r.ready_by >= ^from)

  defp for_order(query, order_id, _from), do: where(query, [r], r.order_id == ^order_id)
end

defmodule KestrowFieldService.Kitting.StockLevelsQuery do
  @moduledoc "`Kitting`'s `stock_levels` query: the last count of every SKU, by SKU."

  use KestrowFieldService.Contracts.Kitting, query: :stock_levels

  import Ecto.Query

  @impl true
  def stock_levels(%StockLevels{}, _ctx),
    do: EhosContract.Config.fetch!(:repo).all(from(r in Row, order_by: r.sku))
end
