defmodule KestrowFieldService.Repo.Migrations.AddEhosContract do
  use Ecto.Migration

  def up, do: EhosContract.Migrations.up(version: 6)

  def down, do: EhosContract.Migrations.down()
end
