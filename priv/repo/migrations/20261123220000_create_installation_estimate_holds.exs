defmodule KestrowFieldService.Repo.Migrations.CreateInstallationEstimateHolds do
  @moduledoc """
  The orders `installation_estimate` keeps for the days they hold (`CrewCalendar`): each accepted
  order's region and requirements, its confirmed window, and the crew booked for it. A confirmed
  window with fewer than two booked holds the rest of a crew from the estimate. New and empty:
  the read model is rebuilt from the log.
  """

  use Ecto.Migration

  def change do
    create table(:installation_estimate_holds, primary_key: false) do
      add :order_id, :text, primary_key: true
      add :region, :text
      add :required_qualifications, {:array, :text}, null: false
      add :window_from, :date
      add :window_to, :date
      add :crew, {:array, :text}, null: false, default: []
    end
  end
end
