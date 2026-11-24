defmodule KestrowFieldService.Fulfilment.FlagBrokenBookings do
  @moduledoc """
  `Orders`' `flag_broken_bookings`: a day off or a certificate recorded for an installer asks
  `installer_bookings` to check their bookings, which flags any the change broke.
  """

  use KestrowFieldService.Contracts.Orders, policy: :flag_broken_bookings

  @impl true
  def unavailability_recorded(%UnavailabilityRecorded{installer_id: installer_id}),
    do: issue(%CheckBookings{installer_id: installer_id})

  @impl true
  def qualification_recorded(%QualificationRecorded{installer_id: installer_id}),
    do: issue(%CheckBookings{installer_id: installer_id})
end
