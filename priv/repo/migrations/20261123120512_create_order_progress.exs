defmodule KestrowFieldService.Repo.Migrations.CreateOrderProgress do
  @moduledoc """
  The table of read model `:order_progress` of `KestrowFieldService.Contracts.Orders`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:order_progress, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :quote_reference, :text, null: false
      add :customer_name, :text, null: false
      add :site_address, :text, null: false
      add :postcode, :text, null: false
      add :requested_from, :date, null: false
      add :requested_to, :date, null: false
      add :required_qualifications, {:array, :text}, null: false
      add :install_minutes, :bigint, null: false
      add :status, :text, null: false
      add :stage, :text, null: false
      add :proposed_from, :date
      add :proposed_to, :date
      add :confirmed_from, :date
      add :confirmed_to, :date
      add :kit_status, :text
      add :kit_ready_by, :date
      add :crew, :map, null: false
      add :crew_assigned, :boolean, null: false
      add :received_at, :utc_datetime_usec, null: false
      add :window_confirmed_at, :utc_datetime_usec
      add :kitting_at, :utc_datetime_usec
      add :kitted_at, :utc_datetime_usec
      add :scheduled_at, :utc_datetime_usec
      add :on_site_at, :utc_datetime_usec
      add :installed_at, :utc_datetime_usec
    end
  end
end
