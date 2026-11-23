defmodule KestrowFieldService.Repo.Migrations.AddOban do
  use Ecto.Migration

  def up, do: Oban.Migration.up(prefix: oban_prefix(), create_schema: false)

  def down, do: Oban.Migration.down(prefix: oban_prefix(), version: 1)

  # Where Oban's configuration looks for its tables: the schema EHOS gives the
  # application, which exists already and which its owner may not create.
  defp oban_prefix, do: Application.fetch_env!(:kestrow_field_service, Oban)[:prefix] || "public"
end
