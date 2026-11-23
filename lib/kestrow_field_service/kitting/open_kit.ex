defmodule KestrowFieldService.Kitting.OpenKit do
  @moduledoc """
  `Kitting`'s `open_kit`: an accepted order opens a kit line for each SKU its components name.
  `KestrowFieldService.Kitting.Kit.lines_for/1` says which lines.

  Delivered after the order is committed, since it issues a command per SKU and an order's
  acceptance must not fail with its kit; the engine keys each command by the event, so a second
  delivery opens nothing twice.
  """

  use KestrowFieldService.Contracts.Kitting, policy: :open_kit

  alias KestrowFieldService.Kitting.Kit

  @impl true
  def order_accepted(%OrderAccepted{order_id: order_id, lines: lines}) do
    issue(
      for {sku, label, quantity, lead_days} <- Kit.lines_for(lines),
          do: %OpenKitLine{
            order_id: order_id,
            sku: sku,
            label: label,
            quantity: quantity,
            lead_days: lead_days
          }
    )
  end
end
