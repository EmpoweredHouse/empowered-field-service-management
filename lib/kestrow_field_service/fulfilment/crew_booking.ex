defmodule KestrowFieldService.Fulfilment.CrewBooking do
  @moduledoc """
  What `Orders`' `crew_booking` decides: whether an installer joins an order's crew. It sees the
  order (what it requires, its confirmed window) and the installer (who they are, what they
  hold, their unavailable days, every booking of theirs), so two planners booking one installer
  onto two orders at once cannot both succeed: the second decision conflicts and decides again.

  A booking keeps the window it was made for. A rescheduled window releases its crew
  (`installation_window`), so a booking of another order's never holds days that order no longer
  has.
  """

  use KestrowFieldService.Contracts.Orders, dcb: :crew_booking

  alias KestrowFieldService.Domain.Values.{Booking, HeldQualification, UnavailableDays}
  alias KestrowFieldService.Fulfilment.Crew

  @refusals %{
    on_the_crew: :on_the_crew_once,
    missing_qualification: :holds_every_qualification,
    qualification_expires: :holds_every_qualification,
    unavailable: :available_in_the_window,
    booked: :free_in_the_window
  }

  @impl true
  def assign_installer(_command, %State{window_from: nil}),
    do: reject(:crew_for_a_confirmed_window)

  def assign_installer(_command, %State{installer_name: nil}),
    do: reject(:installer_on_the_roster)

  def assign_installer(%AssignInstaller{} = command, state) do
    installer = installer(state)

    fit =
      Crew.fit(
        installer,
        state.required_qualifications,
        state.window_from,
        state.window_to,
        command.order_id
      )

    case Map.fetch(@refusals, fit) do
      {:ok, :on_the_crew_once} -> reject(:on_the_crew_once)
      {:ok, :holds_every_qualification} -> reject(:holds_every_qualification)
      {:ok, :available_in_the_window} -> reject(:available_in_the_window)
      {:ok, :free_in_the_window} -> reject(:free_in_the_window)
      :error -> assigned(command, state)
    end
  end

  @impl true
  def release_installer(%ReleaseInstaller{} = command, state) do
    booking = Enum.find(state.bookings, &(&1.order_id == command.order_id))
    release(command, booking, state)
  end

  @impl true
  def evolve(state, %OrderAccepted{lines: lines}) do
    required = lines |> Enum.flat_map(& &1.required_qualifications) |> Enum.uniq()
    %{state | required_qualifications: required}
  end

  def evolve(state, %WindowConfirmed{window_from: from, window_to: to}),
    do: %{state | window_from: from, window_to: to}

  def evolve(state, %WindowRescheduled{window_from: from, window_to: to}),
    do: %{state | window_from: from, window_to: to}

  def evolve(state, %InstallerRegistered{name: name}), do: %{state | installer_name: name}

  def evolve(state, %QualificationRecorded{code: code, valid_until: valid_until}) do
    held = %HeldQualification{code: code, valid_until: valid_until}
    %{state | qualifications: Enum.reject(state.qualifications, &(&1.code == code)) ++ [held]}
  end

  def evolve(state, %UnavailabilityRecorded{} = event) do
    days = %UnavailableDays{from: event.unavailable_from, to: event.unavailable_to}
    %{state | unavailable: state.unavailable ++ [days]}
  end

  def evolve(state, %InstallerAssigned{} = event) do
    booking = %Booking{
      order_id: event.order_id,
      window_from: event.window_from,
      window_to: event.window_to
    }

    %{
      state
      | bookings: Enum.reject(state.bookings, &(&1.order_id == event.order_id)) ++ [booking]
    }
  end

  def evolve(state, %InstallerReleased{order_id: order_id}),
    do: %{state | bookings: Enum.reject(state.bookings, &(&1.order_id == order_id))}

  def evolve(state, _), do: state

  defp release(_command, nil, _state), do: reject(:only_a_crew_member_is_released)

  # `installation_window` releases the crew it knew when the window was rescheduled; a planner
  # may have booked one of them again, for the new window, before it did.
  defp release(%ReleaseInstaller{reason: :window_rescheduled}, booking, state)
       when booking.window_from == state.window_from and booking.window_to == state.window_to,
       do: reject(:rescheduling_keeps_the_new_bookings)

  defp release(command, _booking, _state) do
    emit(%InstallerReleased{
      order_id: command.order_id,
      installer_id: command.installer_id,
      reason: command.reason
    })
  end

  defp assigned(command, state) do
    emit(%InstallerAssigned{
      order_id: command.order_id,
      installer_id: command.installer_id,
      installer_name: state.installer_name,
      window_from: state.window_from,
      window_to: state.window_to
    })
  end

  defp installer(state) do
    %{
      qualifications: Map.new(state.qualifications, &{&1.code, &1.valid_until}),
      unavailable: Enum.map(state.unavailable, &{&1.from, &1.to}),
      bookings: Map.new(state.bookings, &{&1.order_id, {&1.window_from, &1.window_to}})
    }
  end
end
