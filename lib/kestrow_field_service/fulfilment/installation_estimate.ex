defmodule KestrowFieldService.Fulfilment.InstallationEstimate do
  @moduledoc """
  `Orders`' `installation_estimate`: keeps the installers' calendar its query estimates from
  (`KestrowFieldService.Fulfilment.CrewCalendar`, `:estimate`), and each order's confirmed window
  with the crew booked for it, for the days a window with no crew yet holds. Delivered after the
  commit, since it takes workforce's events; an estimate asked a moment after a booking may not
  count it yet.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :installation_estimate

  alias KestrowFieldService.Fulfilment.{CrewCalendar, Regions, Requirements}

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
  def order_accepted(%OrderAccepted{} = e) do
    required = Requirements.of(e.lines)
    CrewCalendar.put_hold(e.order_id, Regions.of_postcode(e.postcode), required)
  end

  @impl true
  def window_confirmed(%WindowConfirmed{} = e),
    do: CrewCalendar.hold_window(e.order_id, e.window_from, e.window_to)

  @impl true
  def window_rescheduled(%WindowRescheduled{} = e),
    do: CrewCalendar.hold_window(e.order_id, e.window_from, e.window_to)

  @impl true
  def installer_assigned(%InstallerAssigned{} = e) do
    CrewCalendar.book(:estimate, e.installer_id, e.order_id, e.window_from, e.window_to)
    CrewCalendar.hold_crew_add(e.order_id, e.installer_id)
  end

  @impl true
  def installer_released(%InstallerReleased{} = e) do
    CrewCalendar.release(:estimate, e.installer_id, e.order_id)
    CrewCalendar.hold_crew_remove(e.order_id, e.installer_id)
  end

  @impl true
  def booking_ended(%BookingEnded{} = e),
    do: CrewCalendar.end_booking(:estimate, e.installer_id, e.order_id, e.last_day)

  @impl true
  def order_installed(%OrderInstalled{} = e), do: CrewCalendar.drop_hold(e.order_id)

  @impl true
  def reset, do: CrewCalendar.reset(:estimate)
end
