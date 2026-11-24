defmodule KestrowFieldService.Fulfilment.OrderNumbering do
  @moduledoc """
  `Orders`' `order_numbering`: a row for each series, with its first number, the last reference
  given and the one the next order accepted takes. Written in the transaction of each event.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :order_numbering

  alias KestrowFieldService.Fulfilment.OrderNumbers

  @impl true
  def numbering_started(%NumberingStarted{series: series, first_number: first}) do
    row = %{
      series: series,
      first_number: first,
      last_reference: nil,
      next_reference: OrderNumbers.reference(series, first)
    }

    repo().insert_all(Row, [row],
      on_conflict: {:replace, [:first_number, :next_reference]},
      conflict_target: [:series]
    )

    :ok
  end

  # A series nobody started begins at 1, as `order_numbers` numbers it.
  @impl true
  def order_numbered(%OrderNumbered{series: series, number: number} = event) do
    row = %{
      series: series,
      first_number: 1,
      last_reference: event.order_reference,
      next_reference: OrderNumbers.reference(series, number + 1)
    }

    repo().insert_all(Row, [row],
      on_conflict: {:replace, [:last_reference, :next_reference]},
      conflict_target: [:series]
    )

    :ok
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end
