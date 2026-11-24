defmodule KestrowFieldService.Repo.Migrations.CreateOrderLines do
  @moduledoc """
  The table of read model `:order_lines` of `KestrowFieldService.Contracts.Orders`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:order_lines, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :position, :bigint, primary_key: true
      add :line_id, :text, null: false
      add :product_label, :text, null: false
      add :configuration, :map, null: false
      add :quantity, :bigint, null: false
      add :components, :map, null: false
      add :required_qualifications, {:array, :text}, null: false
      add :install_minutes_per_unit, :bigint, null: false
      add :install_minutes, :bigint, null: false
    end
  end
end
