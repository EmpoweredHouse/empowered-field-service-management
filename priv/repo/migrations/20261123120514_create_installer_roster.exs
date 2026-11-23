defmodule KestrowFieldService.Repo.Migrations.CreateInstallerRoster do
  @moduledoc """
  The table of read model `:installer_roster` of `KestrowFieldService.Contracts.Workforce`,
  generated from its declaration by `mix eh_os_contract.gen.migration`. Edit it as any
  migration; `EhOsContract.Testing.assert_read_model_tables/1` holds the table to the
  contract from here on.
  """

  use Ecto.Migration

  def change do
    create table(:installer_roster, primary_key: false) do
      add :installer_id, :text, primary_key: true
      add :name, :text, null: false
      add :region, :text, null: false
      add :qualifications, :map, null: false
      add :unavailable, :map, null: false
    end
  end
end
