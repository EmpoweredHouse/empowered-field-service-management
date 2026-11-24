defmodule KestrowFieldService.Fulfilment.InstallerBookings do
  @moduledoc """
  What `Orders`' `installer_bookings` decides: which of an installer's bookings a change to them
  broke after the booking was made. A day off that falls on a working day of a booking, or a
  qualification the order needs that now ends before the booking does, flags it
  (`booking_flagged`), once for each reason. The change itself is never refused: workforce
  records it, and the planner sees the flag on the board.

  A booking made before its event carried the order's requirements is checked for days off only.
  """

  use KestrowFieldService.Contracts.Orders, dcb: :installer_bookings

  alias KestrowFieldService.Domain.Values.{CheckedBooking, HeldQualification, UnavailableDays}
  alias KestrowFieldService.Fulfilment.Crew

  @impl true
  def check_bookings(%CheckBookings{installer_id: installer_id}, state) do
    installer = installer(state)

    broken =
      for booking <- state.bookings,
          reason <- broken(installer, booking),
          reason not in booking.flagged,
          do: {booking.order_id, reason}

    flag(installer_id, broken)
  end

  defp flag(_installer_id, []), do: reject(:breaks_a_booking)

  defp flag(installer_id, broken) do
    emit(
      for {order_id, reason} <- broken,
          do: %BookingFlagged{installer_id: installer_id, order_id: order_id, reason: reason}
    )
  end

  @impl true
  def evolve(state, %InstallerAssigned{} = event) do
    booking = %CheckedBooking{
      order_id: event.order_id,
      window_from: event.window_from,
      window_to: event.window_to,
      required_qualifications: event.required_qualifications || [],
      flagged: []
    }

    %{state | bookings: other_bookings(state, event.order_id) ++ [booking]}
  end

  def evolve(state, %InstallerReleased{order_id: order_id}),
    do: %{state | bookings: other_bookings(state, order_id)}

  def evolve(state, %BookingEnded{order_id: order_id, last_day: last_day}),
    do: update(state, order_id, &%{&1 | window_to: last_day})

  def evolve(state, %BookingFlagged{order_id: order_id, reason: reason}),
    do: update(state, order_id, &%{&1 | flagged: Enum.uniq(&1.flagged ++ [reason])})

  def evolve(state, %QualificationRecorded{code: code, valid_until: valid_until}) do
    held = %HeldQualification{code: code, valid_until: valid_until}
    %{state | qualifications: Enum.reject(state.qualifications, &(&1.code == code)) ++ [held]}
  end

  def evolve(state, %UnavailabilityRecorded{} = event) do
    days = %UnavailableDays{from: event.unavailable_from, to: event.unavailable_to}
    %{state | unavailable: state.unavailable ++ [days]}
  end

  def evolve(state, _), do: state

  # What breaks the booking now: a day off on one of its working days, a qualification it needs
  # that ends before it does.
  defp broken(installer, booking) do
    unavailable =
      if Crew.available?(installer, booking.window_from, booking.window_to),
        do: [],
        else: [:unavailable]

    expires =
      if Crew.qualified_through?(installer, booking.required_qualifications, booking.window_to),
        do: [],
        else: [:qualification_expires]

    unavailable ++ expires
  end

  defp other_bookings(state, order_id),
    do: Enum.reject(state.bookings, &(&1.order_id == order_id))

  defp update(state, order_id, fun) do
    bookings =
      Enum.map(state.bookings, fn booking ->
        if booking.order_id == order_id, do: fun.(booking), else: booking
      end)

    %{state | bookings: bookings}
  end

  defp installer(state) do
    %{
      qualifications: Map.new(state.qualifications, &{&1.code, &1.valid_until}),
      unavailable: Enum.map(state.unavailable, &{&1.from, &1.to}),
      bookings: %{}
    }
  end
end
