defmodule KestrowFieldService.Fulfilment.CrewSuggestions do
  @moduledoc """
  `Orders`' `crew_suggestions`: keeps the installers' calendar and the orders' requirements its
  query suggests from (`KestrowFieldService.Fulfilment.CrewCalendar`, `:suggestions`). Delivered
  after the commit, since it takes workforce's events.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :crew_suggestions

  alias KestrowFieldService.Fulfilment.{CrewCalendar, Requirements}

  @impl true
  def order_accepted(%OrderAccepted{} = e) do
    required = Requirements.of(e.lines)
    CrewCalendar.put_order(e.order_id, required, e.postcode, e.requested_from, e.requested_to)
  end

  @impl true
  def order_numbered(%OrderNumbered{} = e),
    do: CrewCalendar.set_reference(e.order_id, e.order_reference)

  @impl true
  def window_confirmed(%WindowConfirmed{} = e),
    do: CrewCalendar.set_window(e.order_id, e.window_from, e.window_to)

  @impl true
  def window_rescheduled(%WindowRescheduled{} = e),
    do: CrewCalendar.set_window(e.order_id, e.window_from, e.window_to)

  @impl true
  def installer_registered(%InstallerRegistered{} = e),
    do: CrewCalendar.register(:suggestions, e.installer_id, e.name, e.region)

  @impl true
  def qualification_recorded(%QualificationRecorded{} = e),
    do: CrewCalendar.qualify(:suggestions, e.installer_id, e.code, e.valid_until)

  @impl true
  def unavailability_recorded(%UnavailabilityRecorded{} = e),
    do:
      CrewCalendar.unavailable(:suggestions, e.installer_id, e.unavailable_from, e.unavailable_to)

  @impl true
  def installer_assigned(%InstallerAssigned{} = e),
    do: CrewCalendar.book(:suggestions, e.installer_id, e.order_id, e.window_from, e.window_to)

  @impl true
  def installer_released(%InstallerReleased{} = e),
    do: CrewCalendar.release(:suggestions, e.installer_id, e.order_id)

  @impl true
  def booking_ended(%BookingEnded{} = e),
    do: CrewCalendar.end_booking(:suggestions, e.installer_id, e.order_id, e.last_day)

  @impl true
  def reset, do: CrewCalendar.reset(:suggestions)
end
