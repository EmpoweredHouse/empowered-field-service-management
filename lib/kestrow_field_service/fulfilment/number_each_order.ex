defmodule KestrowFieldService.Fulfilment.NumberEachOrder do
  @moduledoc """
  `Orders`' `number_each_order`: an accepted order takes the next reference of the series, in the
  transaction that accepts it, so the receipt of `accept_order` and the `order_status` read right
  after it carry the reference. An order accepted again with no event is not numbered again.
  """

  use KestrowFieldService.Contracts.Orders, policy: :number_each_order

  alias KestrowFieldService.Fulfilment.OrderNumbers

  @impl true
  def order_accepted(%OrderAccepted{order_id: order_id}),
    do: issue(%NumberOrder{series: OrderNumbers.series(), order_id: order_id})
end
