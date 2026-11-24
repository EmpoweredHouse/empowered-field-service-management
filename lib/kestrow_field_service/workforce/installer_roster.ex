defmodule KestrowFieldService.Workforce.InstallerRoster do
  @moduledoc """
  `Workforce`'s `installer_roster`: a row for each installer, with the qualifications they hold
  (a renewal replaces the record it renews) and their unavailable days. Written in the
  transaction of the event.
  """

  use KestrowFieldService.Contracts.Workforce, read_model: :installer_roster

  import Ecto.Query

  alias KestrowFieldService.Domain.Values.{HeldQualification, UnavailableDays}

  @impl true
  def registered(%Registered{} = event) do
    row = %{
      installer_id: event.installer_id,
      name: event.name,
      region: event.region,
      qualifications: [],
      unavailable: []
    }

    repo().insert_all(Row, [row], on_conflict: :nothing, conflict_target: [:installer_id])
    :ok
  end

  @impl true
  def qualification_recorded(%QualificationRecorded{} = event) do
    held = %HeldQualification{code: event.code, valid_until: event.valid_until}

    change_row(event.installer_id, fn row ->
      [qualifications: Enum.reject(row.qualifications, &(&1.code == event.code)) ++ [held]]
    end)
  end

  @impl true
  def person_linked(%PersonLinked{} = event),
    do: change_row(event.installer_id, fn _row -> [person_id: event.person_id] end)

  @impl true
  def unavailability_recorded(%UnavailabilityRecorded{} = event) do
    days = %UnavailableDays{from: event.unavailable_from, to: event.unavailable_to}

    change_row(event.installer_id, fn row ->
      [unavailable: Enum.uniq(row.unavailable ++ [days])]
    end)
  end

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp change_row(installer_id, changes) do
    case repo().get(Row, installer_id) do
      nil ->
        :ok

      row ->
        repo().update_all(from(r in Row, where: r.installer_id == ^installer_id),
          set: changes.(row)
        )

        :ok
    end
  end

  defp repo, do: EhOsContract.Config.fetch!(:repo)
end
