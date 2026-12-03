defmodule KestrowFieldService.Kitting.StockLevels do
  @moduledoc """
  `Kitting`'s `stock_levels`: the last count of each SKU. Written in the transaction of the
  count.
  """

  use KestrowFieldService.Contracts.Kitting, read_model: :stock_levels

  @impl true
  def stock_counted(%StockCounted{} = event) do
    row = %{sku: event.sku, on_hand: event.on_hand, counted_at: event.__meta__.occurred_at}

    repo().insert_all(Row, [row],
      on_conflict: {:replace, [:on_hand, :counted_at]},
      conflict_target: [:sku]
    )

    :ok
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp repo, do: EhosContract.Config.fetch!(:repo)
end
