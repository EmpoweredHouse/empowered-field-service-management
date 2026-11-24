defmodule KestrowFieldService.Repo.Migrations.CreateStockLevels do
  @moduledoc """
  The table of read model `:stock_levels` of `KestrowFieldService.Contracts.Kitting`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:stock_levels, primary_key: false) do
      add :sku, :text, primary_key: true
      add :on_hand, :bigint, null: false
      add :counted_at, :utc_datetime_usec, null: false
    end
  end
end
