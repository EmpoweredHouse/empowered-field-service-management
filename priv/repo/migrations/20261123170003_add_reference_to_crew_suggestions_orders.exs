defmodule KestrowFieldService.Repo.Migrations.AddReferenceToCrewSuggestionsOrders do
  @moduledoc """
  The reference of each order the crew suggestions know (`CrewCalendar`), so a suggestion names
  the order that keeps an installer off a crew by its KO number. New and empty until numbered.
  """

  use Ecto.Migration

  def change do
    alter table(:crew_suggestions_orders) do
      add :order_reference, :text
    end
  end
end
