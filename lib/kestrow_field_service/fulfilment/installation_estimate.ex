defmodule KestrowFieldService.Fulfilment.InstallationEstimate do
  @moduledoc """
  `Orders`' `installation_estimate`: keeps the installers' calendar its query estimates from
  (`KestrowFieldService.Fulfilment.CrewCalendar`, `:estimate`). Delivered after the commit, since
  it takes workforce's events; an estimate asked a moment after a booking may not count it yet.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :installation_estimate

  alias KestrowFieldService.Fulfilment.CrewCalendar

  @impl true
  def installer_registered(%InstallerRegistered{} = e),
    do: CrewCalendar.register(:estimate, e.installer_id, e.name, e.region)

  @impl true
  def qualification_recorded(%QualificationRecorded{} = e),
    do: CrewCalendar.qualify(:estimate, e.installer_id, e.code, e.valid_until)

  @impl true
  def unavailability_recorded(%UnavailabilityRecorded{} = e),
    do: CrewCalendar.unavailable(:estimate, e.installer_id, e.unavailable_from, e.unavailable_to)

  @impl true
  def installer_assigned(%InstallerAssigned{} = e),
    do: CrewCalendar.book(:estimate, e.installer_id, e.order_id, e.window_from, e.window_to)

  @impl true
  def installer_released(%InstallerReleased{} = e),
    do: CrewCalendar.release(:estimate, e.installer_id, e.order_id)

  @impl true
  def reset, do: CrewCalendar.reset(:estimate)
end
