defmodule KestrowFieldService.Repo.Migrations.AddEhosContractAuth do
  use Ecto.Migration

  def up, do: EhosContract.Auth.Migrations.up(version: 3)

  def down, do: EhosContract.Auth.Migrations.down()
end
