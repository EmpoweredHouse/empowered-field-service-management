defmodule KestrowFieldService.Repo.Migrations.CreateCrewCalendars do
  @moduledoc """
  The calendars `installation_estimate` and `crew_suggestions` keep for their queries
  (`KestrowFieldService.Fulfilment.CrewCalendar`): neither read model declares a table, since
  each answers rows it computes.
  """

  use Ecto.Migration

  def change do
    for table <- [:installation_estimate_calendar, :crew_suggestions_calendar] do
      create table(table, primary_key: false) do
        add :installer_id, :text, primary_key: true
        add :name, :text, null: false
        add :region, :text, null: false
        # Qualifications held (code to the last valid day), unavailable days, bookings by order.
        add :calendar, :map, null: false
      end
    end

    create table(:crew_suggestions_orders, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :required_qualifications, {:array, :text}, null: false
      add :postcode, :text, null: false
      add :window_from, :date, null: false
      add :window_to, :date, null: false
    end
  end
end
