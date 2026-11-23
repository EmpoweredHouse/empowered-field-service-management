defmodule KestrowFieldService.Repo.Migrations.CreateOrderHistory do
  @moduledoc """
  The table of read model `:order_history` of `KestrowFieldService.Contracts.Orders`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:order_history, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :position, :bigint, primary_key: true
      add :occurred_at, :utc_datetime_usec, null: false
      add :fact, :text, null: false
      add :actor_role, :text
      add :actor_subject, :text
      add :order_reference, :text
      add :window_from, :date
      add :window_to, :date
      add :replaced_from, :date
      add :replaced_to, :date
      add :reschedule_reason, :text
      add :site_problem, :text
      add :installer_id, :text
      add :installer_name, :text
      add :release_reason, :text
      add :sku, :text
      add :expected_on, :date
      add :kit_status, :text
    end
  end
end
