defmodule KestrowFieldService.Fulfilment.CrewBooking do
  @moduledoc """
  What `Orders`' `crew_booking` decides: whether an installer joins an order's crew. It sees the
  order (what it requires, its confirmed window) and the installer (who they are, what they
  hold, their unavailable days, every booking of theirs), so two planners booking one installer
  onto two orders at once cannot both succeed: the second decision conflicts and decides again.

  A booking keeps the window it was made for. A rescheduled window keeps each crew member who
  still fits it on every day, booked for the new days, and releases the others
  (`installation_window`, `rebook_installer`), so a booking never holds days its order no longer
  has. An installed order ends its crew's bookings on that day (`end_booking`).
  """

  use KestrowFieldService.Contracts.Orders, dcb: :crew_booking

  alias KestrowFieldService.Domain.Values.{Booking, HeldQualification, UnavailableDays}
  alias KestrowFieldService.Fulfilment.{Crew, Requirements}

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

  def assign_installer(_command, %State{installed_on: %Date{}}),
    do: reject(:no_crew_once_installed)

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

  # A rescheduled window keeps the member who fits it on every day, booked for it, and releases the
  # one who does not. One already booked for the new window, by a planner, stays as they are.
  @impl true
  def rebook_installer(%RebookInstaller{} = command, state) do
    case Enum.find(state.bookings, &(&1.order_id == command.order_id)) do
      nil -> reject(:only_a_crew_member_is_released)
      booking -> keep_or_release(command, booking, state)
    end
  end

  # The person is the installer (`actor_is`, before this runs); they are booked on the order,
  # today, in London, is a day of their booking, and the report is one the order's lifecycle takes
  # next, so `relay_site_reports` is never refused.
  @impl true
  def report_from_site(%ReportFromSite{} = command, state) do
    booking = Enum.find(state.bookings, &(&1.order_id == command.order_id))
    today = KestrowFieldService.Clock.date_of(command.__meta__.occurred_at)

    cond do
      booking == nil ->
        reject(:reported_by_the_crew)

      not within?(today, booking) ->
        reject(:reported_on_a_day_of_the_booking)

      not follows?(command.report, state) ->
        reject(:reported_as_the_site_stands)

      true ->
        site_reported(command)
    end
  end

  # The booking holds its days up to the day the order was installed, and no later.
  @impl true
  def end_booking(%EndBooking{} = command, state) do
    booking = Enum.find(state.bookings, &(&1.order_id == command.order_id))
    end_on_installation(command, booking, state)
  end

  @impl true
  def evolve(state, %OrderAccepted{lines: lines}) do
    required = Requirements.of(lines)
    %{state | required_qualifications: required}
  end

  def evolve(state, %WindowConfirmed{window_from: from, window_to: to}),
    do: %{state | window_from: from, window_to: to, site_report: nil}

  def evolve(state, %WindowRescheduled{window_from: from, window_to: to}),
    do: %{state | window_from: from, window_to: to, site_report: nil}

  def evolve(state, %InstallerRegistered{name: name}), do: %{state | installer_name: name}
  def evolve(state, %PersonLinked{person_id: person_id}), do: %{state | person_id: person_id}
  def evolve(state, %CrewArrivedOnSite{}), do: %{state | site_report: :on_site}
  def evolve(state, %SiteFoundNotReady{}), do: %{state | site_report: :not_ready}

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

  def evolve(state, %OrderInstalled{} = event),
    do: %{state | installed_on: KestrowFieldService.Clock.date_of(event.__meta__.occurred_at)}

  def evolve(state, %BookingEnded{order_id: order_id, last_day: last_day}) do
    bookings =
      for booking <- state.bookings do
        if booking.order_id == order_id, do: %{booking | window_to: last_day}, else: booking
      end

    %{state | bookings: bookings}
  end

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
      window_to: state.window_to,
      required_qualifications: state.required_qualifications
    })
  end

  defp keep_or_release(_command, %Booking{window_from: from, window_to: to}, %State{
         window_from: from,
         window_to: to
       }),
       do: emit([])

  defp keep_or_release(command, _booking, state) do
    fit =
      Crew.fit(
        installer(state),
        state.required_qualifications,
        state.window_from,
        state.window_to,
        command.order_id
      )

    if fit in [:on_the_crew, :suitable] do
      assigned(command, state)
    else
      emit(%InstallerReleased{
        order_id: command.order_id,
        installer_id: command.installer_id,
        reason: :window_rescheduled
      })
    end
  end

  defp site_reported(command) do
    emit(%SiteReported{
      order_id: command.order_id,
      installer_id: command.installer_id,
      report: command.report,
      problem: command.problem
    })
  end

  # As the order's lifecycle moves: on site or not ready while its window stands, installed once on
  # site; a site found not ready takes nothing more until the window moves, an installed order
  # nothing at all.
  defp follows?(_report, %State{installed_on: %Date{}}), do: false
  defp follows?(:installed, %State{site_report: last}), do: last == :on_site
  defp follows?(_report, %State{site_report: last}), do: last in [nil, :on_site]

  defp within?(day, booking),
    do:
      Date.compare(day, booking.window_from) != :lt and
        Date.compare(day, booking.window_to) != :gt

  defp end_on_installation(_command, nil, _state), do: reject(:only_a_crew_member_is_released)

  defp end_on_installation(_command, _booking, %State{installed_on: nil}),
    do: reject(:bookings_end_on_installation)

  defp end_on_installation(command, booking, state) do
    emit(%BookingEnded{
      order_id: command.order_id,
      installer_id: command.installer_id,
      last_day: Enum.min([state.installed_on, booking.window_to], Date)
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
