defmodule KestrowFieldService.Fulfilment.OrderProgress do
  @moduledoc """
  `Orders`' `order_progress`: a row for each order, where it stands, written in the transaction
  of each event, so Sales and the planner read a command's result as soon as it returns. The kit
  comes from `Kitting`'s events, each of which carries the kit's status; the crew from the
  bookings, each with the window it was made for, and `crew_assigned` says whether one of them
  is for the confirmed window. Who first confirmed the window is the person whose credential
  sent the confirmation, by their EHOS subject; their name is EHOS's, given when a row is read
  (`with_names/1`), so none is kept here. Each order it takes is announced to the pages open now
  (`KestrowFieldService.Arrivals`), so the planner's inbox shows it at once.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :order_progress

  import Ecto.Query

  alias KestrowFieldService.Arrivals
  alias KestrowFieldService.Domain.Values.CrewMember
  alias KestrowFieldService.Fulfilment.{Progress, Regions, Requirements}
  alias KestrowFieldService.Kitting.ReadyBy

  @impl true
  def order_accepted(%OrderAccepted{} = event) do
    row = %{
      order_id: event.order_id,
      quote_reference: event.quote_reference,
      customer_name: event.customer_name,
      site_address: event.site_address,
      postcode: event.postcode,
      region: Regions.of_postcode(event.postcode),
      requested_from: event.requested_from,
      requested_to: event.requested_to,
      required_qualifications: Requirements.of(event.lines),
      install_minutes:
        Enum.sum(for line <- event.lines, do: line.quantity * line.install_minutes_per_unit),
      status: :received,
      stage: :received,
      crew: [],
      crew_assigned: false,
      received_at: at(event)
    }

    repo().insert_all(Row, [row], on_conflict: :nothing, conflict_target: [:order_id])
    Arrivals.announce(event.order_id)
  end

  @impl true
  def order_numbered(%OrderNumbered{} = event),
    do: change(event, fn _row -> [order_reference: event.order_reference] end)

  @impl true
  def window_proposed(%WindowProposed{} = event) do
    change(event, fn _row ->
      [status: :window_proposed, proposed_from: event.window_from, proposed_to: event.window_to]
    end)
  end

  @impl true
  def window_confirmed(%WindowConfirmed{} = event) do
    change(event, fn row ->
      [
        status: :window_confirmed,
        confirmed_from: event.window_from,
        confirmed_to: event.window_to,
        crew_assigned: booked_for?(row.crew, event.window_from, event.window_to),
        window_confirmed_at: row.window_confirmed_at || at(event),
        window_confirmed_by:
          if(row.window_confirmed_at, do: row.window_confirmed_by, else: subject(event))
      ]
    end)
  end

  @impl true
  def window_rescheduled(%WindowRescheduled{} = event) do
    # A booking keeps the window it was made for until `installation_window` releases it, as
    # `crew_booking` holds it: the crew is assigned again only if a booking is for the new one.
    change(event, fn row ->
      [
        status: :window_confirmed,
        confirmed_from: event.window_from,
        confirmed_to: event.window_to,
        crew_assigned: booked_for?(row.crew, event.window_from, event.window_to)
      ]
    end)
  end

  @impl true
  def crew_arrived_on_site(%CrewArrivedOnSite{} = event),
    do: change(event, &[status: :on_site, on_site_at: &1.on_site_at || at(event)])

  @impl true
  def site_found_not_ready(%SiteFoundNotReady{} = event),
    do: change(event, fn _row -> [status: :site_not_ready] end)

  @impl true
  def order_installed(%OrderInstalled{} = event),
    do: change(event, &[status: :installed, installed_at: &1.installed_at || at(event)])

  @impl true
  def installer_assigned(%InstallerAssigned{} = event) do
    member = %CrewMember{
      installer_id: event.installer_id,
      name: event.installer_name,
      window_from: event.window_from,
      window_to: event.window_to
    }

    change(event, fn row ->
      crew = Enum.reject(row.crew, &(&1.installer_id == event.installer_id)) ++ [member]

      [
        crew: crew,
        crew_assigned: booked_for?(crew, row.confirmed_from, row.confirmed_to),
        scheduled_at: row.scheduled_at || at(event)
      ]
    end)
  end

  @impl true
  def installer_released(%InstallerReleased{} = event) do
    change(event, fn row ->
      crew = Enum.reject(row.crew, &(&1.installer_id == event.installer_id))
      [crew: crew, crew_assigned: booked_for?(crew, row.confirmed_from, row.confirmed_to)]
    end)
  end

  # The crew member's booking ends on the day the order was installed.
  @impl true
  def booking_ended(%BookingEnded{} = event),
    do: change(event, fn row -> [crew: Enum.map(row.crew, &ended(&1, event))] end)

  defp ended(%CrewMember{installer_id: id} = member, %BookingEnded{installer_id: id} = event),
    do: %{member | window_to: event.last_day}

  defp ended(member, _event), do: member

  # A later change broke the member's booking: the board shows what, until they are booked again.
  @impl true
  def booking_flagged(%BookingFlagged{} = event),
    do: change(event, fn row -> [crew: Enum.map(row.crew, &flagged(&1, event))] end)

  defp flagged(%CrewMember{installer_id: id} = member, %BookingFlagged{installer_id: id} = event),
    do: %{member | flagged: event.reason}

  defp flagged(member, _event), do: member

  @impl true
  def line_opened(%LineOpened{} = event),
    do:
      change(event, fn _row ->
        [kit_status: event.kit_status, kit_ready_by: event.kit_ready_by]
      end)

  @impl true
  def line_confirmed_in_stock(%LineConfirmedInStock{} = event), do: kit_worked_on(event)

  @impl true
  def line_ordered(%LineOrdered{} = event), do: kit_worked_on(event)

  @impl true
  def line_received(%LineReceived{} = event), do: kit_worked_on(event)

  @impl true
  def kitting_completed(%KittingCompleted{} = event),
    do: change(event, &[kit_status: :ready, kitted_at: &1.kitted_at || at(event)])

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp kit_worked_on(event) do
    change(event, fn row ->
      [
        kit_status: event.kit_status,
        kit_ready_by: event.kit_ready_by,
        kitting_at: row.kitting_at || at(event)
      ]
    end)
  end

  # The row's changes, and the stage they leave it in; an event of an order with no row (one
  # accepted before this read model) changes nothing.
  defp change(event, changes) do
    case repo().get(Row, event.order_id) do
      nil ->
        :ok

      row ->
        set = changes.(row)
        stage = row |> struct(set) |> Progress.stage()

        repo().update_all(from(r in Row, where: r.order_id == ^event.order_id),
          set: [{:stage, stage} | set]
        )

        :ok
    end
  end

  # Whether someone on the crew is booked for the window `from`..`to`.
  defp booked_for?(crew, from, to),
    do: Enum.any?(crew, &(&1.window_from == from and &1.window_to == to))

  defp at(event), do: event.__meta__.occurred_at

  @doc """
  `rows` as a reader sees them now: each with the name of whoever confirmed its window, as EHOS's
  people give it, and its kit ready by a day counted from today while a line is still open
  (`KestrowFieldService.Kitting.ReadyBy`).
  """
  @spec with_names([Row.t()]) :: [Row.t()]
  def with_names(rows) do
    names = KestrowFieldService.People.names(Enum.map(rows, & &1.window_confirmed_by))

    ready =
      ReadyBy.orders(Enum.map(rows, & &1.order_id), KestrowFieldService.Clock.current().today())

    for row <- rows do
      %{
        row
        | window_confirmed_by_name: names[row.window_confirmed_by],
          kit_ready_by: Map.get(ready, row.order_id, row.kit_ready_by)
      }
    end
  end

  # The person a credential names, by their EHOS subject; nobody for the seed or a reaction.
  defp subject(event) do
    case event.__meta__.actor do
      %EhosContract.Actor{kind: :credential, subject: subject} -> subject
      "actor:" <> subject -> subject
      _other -> nil
    end
  end

  defp repo, do: EhosContract.Config.fetch!(:repo)
end
