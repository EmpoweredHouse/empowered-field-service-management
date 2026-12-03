defmodule KestrowFieldService.Fulfilment.OrderTimeline do
  @moduledoc """
  `Orders`' `order_timeline`: for each order, a row per stage, with when it was planned and when
  it was first reached, for the Gantt view. Written in the transaction of each event.

  The plan: received on acceptance; the window answered within four hours (the promise); kitting
  once the window is confirmed; kitted by the day the kit's latest event says; scheduled by the
  working day before the window, since nobody books a crew at the weekend; on site on its first
  day; installed by the end of its last. A plan that changes, a window rescheduled or a kit's day
  moved, keeps the one it replaced in `previous_planned_at`, so the timeline shows the slip. Each
  row carries the order's reference.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :order_timeline

  import Ecto.Query

  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar
  alias KestrowFieldService.Fulfilment.Progress

  @answer_within_seconds 4 * 60 * 60

  @impl true
  def order_accepted(%OrderAccepted{order_id: order_id} = event) do
    received = at(event)

    rows =
      for {stage, position} <- Progress.stages() do
        %{
          order_id: order_id,
          stage: stage,
          position: position,
          planned_at: planned_on_acceptance(stage, received),
          reached_at: if(stage == :received, do: received)
        }
      end

    repo().insert_all(Row, rows, on_conflict: :nothing, conflict_target: [:order_id, :stage])
    :ok
  end

  @impl true
  def order_numbered(%OrderNumbered{order_id: order_id, order_reference: reference}) do
    repo().update_all(from(r in Row, where: r.order_id == ^order_id),
      set: [order_reference: reference]
    )

    :ok
  end

  @impl true
  def window_confirmed(%WindowConfirmed{} = event) do
    reached(event, :window_confirmed)
    plan(event.order_id, :kitting, at(event), only_unplanned: true)
    plan_window(event.order_id, event.window_from, event.window_to)
  end

  @impl true
  def window_rescheduled(%WindowRescheduled{} = event),
    do: plan_window(event.order_id, event.window_from, event.window_to)

  @impl true
  def line_opened(%LineOpened{} = event), do: plan_kitted(event)

  @impl true
  def line_confirmed_in_stock(%LineConfirmedInStock{} = event), do: kit_worked_on(event)

  @impl true
  def line_ordered(%LineOrdered{} = event), do: kit_worked_on(event)

  @impl true
  def line_received(%LineReceived{} = event), do: kit_worked_on(event)

  @impl true
  def kitting_completed(%KittingCompleted{} = event), do: reached(event, :kitted)

  @impl true
  def installer_assigned(%InstallerAssigned{} = event), do: reached(event, :scheduled)

  @impl true
  def crew_arrived_on_site(%CrewArrivedOnSite{} = event), do: reached(event, :on_site)

  @impl true
  def order_installed(%OrderInstalled{} = event), do: reached(event, :installed)

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  defp planned_on_acceptance(:received, received), do: received

  defp planned_on_acceptance(:window_confirmed, received),
    do: DateTime.add(received, @answer_within_seconds, :second)

  defp planned_on_acceptance(_stage, _received), do: nil

  defp kit_worked_on(event) do
    reached(event, :kitting)
    plan_kitted(event)
  end

  defp working_day_before(day) do
    day
    |> Date.add(-1)
    |> Stream.iterate(&Date.add(&1, -1))
    |> Enum.find(&InstallationCalendar.working_day/1)
  end

  defp plan_kitted(event),
    do: plan(event.order_id, :kitted, Progress.start_of(event.kit_ready_by))

  defp plan_window(order_id, from, to) do
    plan(order_id, :scheduled, Progress.start_of(working_day_before(from)))
    plan(order_id, :on_site, Progress.start_of(from))
    plan(order_id, :installed, Progress.start_of(Date.add(to, 1)))
  end

  # A stage not planned yet takes the plan; one planned already keeps what it replaces in
  # `previous_planned_at`, so the timeline shows a slip. `only_unplanned:` leaves a plan alone.
  defp plan(order_id, stage, planned_at, opts \\ [])

  defp plan(_order_id, _stage, nil, _opts), do: :ok

  defp plan(order_id, stage, planned_at, opts) do
    stage_row = from(r in Row, where: r.order_id == ^order_id and r.stage == ^stage)

    repo().update_all(where(stage_row, [r], is_nil(r.planned_at)), set: [planned_at: planned_at])

    unless opts[:only_unplanned] do
      stage_row
      |> where([r], not is_nil(r.planned_at) and r.planned_at != ^planned_at)
      |> update([r], set: [previous_planned_at: r.planned_at, planned_at: ^planned_at])
      |> repo().update_all([])
    end

    :ok
  end

  defp reached(event, stage) do
    repo().update_all(
      from(r in Row,
        where: r.order_id == ^event.order_id and r.stage == ^stage and is_nil(r.reached_at)
      ),
      set: [reached_at: at(event)]
    )

    :ok
  end

  defp at(event), do: event.__meta__.occurred_at
  defp repo, do: EhosContract.Config.fetch!(:repo)
end
