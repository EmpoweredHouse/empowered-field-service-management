defmodule KestrowFieldService.Repo.Migrations.CreateOrderTimeline do
  @moduledoc """
  The table of read model `:order_timeline` of `KestrowFieldService.Contracts.Orders`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:order_timeline, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :stage, :text, primary_key: true
      add :position, :bigint, null: false
      add :planned_at, :utc_datetime_usec
      add :reached_at, :utc_datetime_usec
    end
  end
end
