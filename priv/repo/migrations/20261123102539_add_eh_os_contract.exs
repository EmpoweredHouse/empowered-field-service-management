defmodule KestrowFieldService.Repo.Migrations.AddEhOsContract do
  use Ecto.Migration

  def up, do: EhOsContract.Migrations.up(version: 6)

  def down, do: EhOsContract.Migrations.down()
end
