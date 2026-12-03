defmodule KestrowFieldService.Fulfilment.AcceptHandedOverOrders do
  @moduledoc """
  `Orders`' `accept_handed_over_orders`: an order Sales hands over, published as
  `kestrow-sales.order_handed_over.v1`, is accepted field for field as Sales sent it, by the
  `accept_order` Sales called before. The inbox runs it in the transaction that takes the
  message, so `number_each_order` numbers the order there too; a rejection of the order is the
  answer, and the inbox takes the message.
  """

  use KestrowFieldService.Contracts.Orders, policy: :accept_handed_over_orders

  @impl true
  def order_handed_over(%OrderHandedOver{} = order) do
    issue(%AcceptOrder{
      order_id: order.order_id,
      quote_reference: order.quote_reference,
      customer_name: order.customer_name,
      site_address: order.site_address,
      postcode: order.postcode,
      requested_from: order.requested_from,
      requested_to: order.requested_to,
      lines: order.lines
    })
  end
end
