defmodule KestrowFieldService.Repo.Migrations.UpgradeEhosContractToV7 do
  use Ecto.Migration

  def up, do: EhosContract.Migrations.up(version: 7)

  def down, do: EhosContract.Migrations.down(version: 7)
end
