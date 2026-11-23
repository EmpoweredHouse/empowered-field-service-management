defmodule KestrowFieldService.Kitting.StockItem do
  @moduledoc "What `Kitting`'s `stock_item` decides: a count is recorded unless it is below zero."

  use KestrowFieldService.Contracts.Kitting, aggregate: :stock_item

  @impl true
  def record_stock(%RecordStock{on_hand: on_hand}, _state) when on_hand < 0,
    do: reject(:count_not_negative)

  def record_stock(%RecordStock{sku: sku, on_hand: on_hand}, _state),
    do: emit(%StockCounted{sku: sku, on_hand: on_hand})
end
