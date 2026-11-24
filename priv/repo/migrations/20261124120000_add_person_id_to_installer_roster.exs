defmodule KestrowFieldService.Repo.Migrations.AddPersonIdToInstallerRoster do
  @moduledoc """
  The person who signs in to EHOS as each installer (`person_linked`), so a page can tell which
  installer a signed-in person is. Empty until linked.
  """

  use Ecto.Migration

  def change do
    alter table(:installer_roster) do
      add :person_id, :text
    end
  end
end
