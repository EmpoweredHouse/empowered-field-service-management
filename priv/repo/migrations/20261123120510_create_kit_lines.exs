defmodule KestrowFieldService.Repo.Migrations.CreateKitLines do
  @moduledoc """
  The table of read model `:kit_lines` of `KestrowFieldService.Contracts.Kitting`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:kit_lines, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :sku, :text, primary_key: true
      add :label, :text, null: false
      add :quantity, :bigint, null: false
      add :lead_days, :bigint, null: false
      add :from_stock, :boolean, null: false
      add :status, :text, null: false
      add :ready_by, :date, null: false
      add :expected_on, :date
    end
  end
end
