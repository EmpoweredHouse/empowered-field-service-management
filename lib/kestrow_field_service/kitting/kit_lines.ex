defmodule KestrowFieldService.Kitting.KitLines do
  @moduledoc """
  `Kitting`'s `kit_lines`: a row for each line of each kit, as the warehouse last marked it.
  Written in the transaction of the line's event.
  """

  use KestrowFieldService.Contracts.Kitting, read_model: :kit_lines

  import Ecto.Query

  @impl true
  def line_opened(%LineOpened{} = event) do
    row = %{
      order_id: event.order_id,
      order_reference: event.order_reference,
      sku: event.sku,
      label: event.label,
      quantity: event.quantity,
      lead_days: event.lead_days,
      from_stock: event.from_stock,
      status: :open,
      ready_by: event.ready_by,
      expected_on: nil
    }

    repo().insert_all(Row, [row], on_conflict: :nothing, conflict_target: [:order_id, :sku])
    :ok
  end

  @impl true
  def line_confirmed_in_stock(%LineConfirmedInStock{} = event),
    do: set(event, status: :in_stock, ready_by: day_of(event))

  @impl true
  def line_ordered(%LineOrdered{} = event),
    do: set(event, status: :ordered, expected_on: event.expected_on, ready_by: event.expected_on)

  @impl true
  def line_received(%LineReceived{} = event),
    do: set(event, status: :received, ready_by: day_of(event))

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  @doc "The kit lines of `order_ids`, as the table keeps them."
  @spec of_orders([String.t()]) :: [Row.t()]
  def of_orders(order_ids),
    do: repo().all(from(r in Row, where: r.order_id in ^Enum.uniq(order_ids)))

  defp set(event, changes) do
    repo().update_all(
      from(r in Row, where: r.order_id == ^event.order_id and r.sku == ^event.sku),
      set: changes
    )

    :ok
  end

  defp day_of(event), do: KestrowFieldService.Clock.date_of(event.__meta__.occurred_at)
  defp repo, do: EhOsContract.Config.fetch!(:repo)
end
