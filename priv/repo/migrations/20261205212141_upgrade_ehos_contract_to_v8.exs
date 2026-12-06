defmodule KestrowFieldService.Repo.Migrations.UpgradeEhosContractToV8 do
  use Ecto.Migration

  def up, do: EhosContract.Migrations.up(version: 8)

  def down, do: EhosContract.Migrations.down(version: 8)
end
