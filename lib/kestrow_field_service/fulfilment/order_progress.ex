defmodule KestrowFieldService.Fulfilment.OrderProgress do
  @moduledoc """
  `Orders`' `order_progress`: a row for each order, where it stands, written in the transaction
  of each event, so Sales and the planner read a command's result as soon as it returns. The kit
  comes from `Kitting`'s events, each of which carries the kit's status; the crew from the
  bookings.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :order_progress

  import Ecto.Query

  alias KestrowFieldService.Domain.Values.CrewMember
  alias KestrowFieldService.Fulfilment.Progress

  @impl true
  def order_accepted(%OrderAccepted{} = event) do
    row = %{
      order_id: event.order_id,
      quote_reference: event.quote_reference,
      customer_name: event.customer_name,
      site_address: event.site_address,
      postcode: event.postcode,
      requested_from: event.requested_from,
      requested_to: event.requested_to,
      required_qualifications:
        event.lines |> Enum.flat_map(& &1.required_qualifications) |> Enum.uniq(),
      install_minutes:
        Enum.sum(for line <- event.lines, do: line.quantity * line.install_minutes_per_unit),
      status: :received,
      stage: :received,
      crew: [],
      crew_assigned: false,
      received_at: at(event)
    }

    repo().insert_all(Row, [row], on_conflict: :nothing, conflict_target: [:order_id])
    :ok
  end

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
        window_confirmed_at: row.window_confirmed_at || at(event)
      ]
    end)
  end

  @impl true
  def window_rescheduled(%WindowRescheduled{} = event) do
    # A rescheduled window releases every booking of the old one (`installation_window`), so the
    # row shows no crew from now, not from when the releases arrive.
    change(event, fn _row ->
      [
        status: :window_confirmed,
        confirmed_from: event.window_from,
        confirmed_to: event.window_to,
        crew: [],
        crew_assigned: false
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
    member = %CrewMember{installer_id: event.installer_id, name: event.installer_name}

    change(event, fn row ->
      crew = Enum.reject(row.crew, &(&1.installer_id == event.installer_id)) ++ [member]
      [crew: crew, crew_assigned: true, scheduled_at: row.scheduled_at || at(event)]
    end)
  end

  @impl true
  def installer_released(%InstallerReleased{} = event) do
    change(event, fn row ->
      crew = Enum.reject(row.crew, &(&1.installer_id == event.installer_id))
      [crew: crew, crew_assigned: crew != []]
    end)
  end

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

  defp at(event), do: event.__meta__.occurred_at
  defp repo, do: EhOsContract.Config.fetch!(:repo)
end
