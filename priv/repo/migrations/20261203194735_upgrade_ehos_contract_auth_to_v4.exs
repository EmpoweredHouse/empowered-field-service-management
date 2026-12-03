defmodule KestrowFieldService.Repo.Migrations.UpgradeEhosContractAuthToV4 do
  use Ecto.Migration

  def up, do: EhosContract.Auth.Migrations.up(version: 4)

  def down, do: EhosContract.Auth.Migrations.down(version: 4)
end
