defmodule KestrowFieldService.Fulfilment.OrderLines do
  @moduledoc """
  `Orders`' `order_lines`: a row for each line of each order, in the order Sales sent them, as
  accepted. Written in the transaction of the acceptance; an order's lines never change after it.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :order_lines

  @impl true
  def order_accepted(%OrderAccepted{order_id: order_id, lines: lines}) do
    rows =
      for {line, position} <- Enum.with_index(lines, 1) do
        %{
          order_id: order_id,
          position: position,
          line_id: line.line_id,
          product_label: line.product_label,
          configuration: line.configuration,
          quantity: line.quantity,
          components: line.components,
          required_qualifications: line.required_qualifications,
          install_minutes_per_unit: line.install_minutes_per_unit,
          install_minutes: line.quantity * line.install_minutes_per_unit
        }
      end

    repo().insert_all(Row, rows, on_conflict: :nothing, conflict_target: [:order_id, :position])
    :ok
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end
