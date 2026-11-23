defmodule KestrowFieldService.Repo.Migrations.AddEhOsContractAuth do
  use Ecto.Migration

  def up, do: EhOsContract.Auth.Migrations.up(version: 3)

  def down, do: EhOsContract.Auth.Migrations.down()
end
