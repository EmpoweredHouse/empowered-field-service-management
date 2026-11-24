defmodule KestrowFieldService.Repo.Migrations.AddActorNameToOrderHistory do
  @moduledoc """
  The person's name on each fact of an order's history. Never written: `order_history`'s query
  fills it from EHOS's people when it is read, so no name stays in the database.
  """

  use Ecto.Migration

  def change do
    alter table(:order_history) do
      add :actor_name, :text
    end
  end
end
