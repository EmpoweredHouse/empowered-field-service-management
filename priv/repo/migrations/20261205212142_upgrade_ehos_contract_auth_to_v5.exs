defmodule KestrowFieldService.Repo.Migrations.UpgradeEhosContractAuthToV5 do
  use Ecto.Migration

  def up, do: EhosContract.Auth.Migrations.up(version: 5)

  def down, do: EhosContract.Auth.Migrations.down(version: 5)
end
