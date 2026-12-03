defmodule KestrowFieldService.Fulfilment.OrderHistory do
  @moduledoc """
  `Orders`' `order_history`: a row for each fact of each order, at its place in the log, with
  the role that acted and what the fact changed. Written in the transaction of each event.

  **Who acted** comes from the actor the log keeps with the event: a person's credential, which
  names an opaque subject and no name (the query names them from EHOS's people when it is read,
  so no name is kept here); the seed's `:sample_data`; or one of this application's reactions,
  `field_service`. A person's role is the one human actor the command's `by:` names,
  so it follows from the fact (`role/2`). `accept_order` names two, and the log keeps no role: an
  order with no quote is a planner's direct order, and one with a quote is Sales', which always
  sends one. An order Sales hands over as its event is accepted by `accept_handed_over_orders`,
  and is Sales' too.

  **A report from site** is told from the crew member's `site_reported`, as them, as the fact it
  records on the order; that fact, which `relay_site_reports` records, is not told twice.

  **What a fact replaced** is read from the rows before it: a rescheduled window names the
  window confirmed or rescheduled last, and a release the installer's name from their booking.
  """

  use KestrowFieldService.Contracts.Orders, read_model: :order_history

  import Ecto.Query

  @impl true
  def order_accepted(%OrderAccepted{} = event), do: put(event, :received, [])

  @impl true
  def order_numbered(%OrderNumbered{} = event),
    do: put(event, :numbered, order_reference: event.order_reference)

  @impl true
  def window_proposed(%WindowProposed{} = event),
    do: put(event, :window_proposed, window_from: event.window_from, window_to: event.window_to)

  @impl true
  def window_confirmed(%WindowConfirmed{} = event),
    do: put(event, :window_confirmed, window_from: event.window_from, window_to: event.window_to)

  @impl true
  def window_rescheduled(%WindowRescheduled{} = event) do
    replaced = last_window(event.order_id)

    put(event, :window_rescheduled,
      window_from: event.window_from,
      window_to: event.window_to,
      replaced_from: replaced && replaced.window_from,
      replaced_to: replaced && replaced.window_to,
      reschedule_reason: event.reason
    )
  end

  @impl true
  def window_opened(%WindowOpened{} = event), do: put(event, :window_opened, [])

  # A crew member's report is told as the fact it records on the order, as the person who sent it;
  # the fact `relay_site_reports` then records is not told again. One recorded before 24 November
  # 2026, when a report went to the order straight, is told as it was.
  @impl true
  def site_reported(%SiteReported{report: :on_site} = event), do: put(event, :crew_on_site, [])

  def site_reported(%SiteReported{report: :not_ready} = event),
    do: put(event, :site_not_ready, site_problem: event.problem || :other)

  def site_reported(%SiteReported{report: :installed} = event), do: put(event, :installed, [])

  @impl true
  def crew_arrived_on_site(%CrewArrivedOnSite{} = event),
    do: unless_relayed(event, :crew_on_site, [])

  @impl true
  def site_found_not_ready(%SiteFoundNotReady{} = event),
    do: unless_relayed(event, :site_not_ready, site_problem: event.problem)

  @impl true
  def order_installed(%OrderInstalled{} = event), do: unless_relayed(event, :installed, [])

  @impl true
  def answer_overdue(%AnswerOverdue{} = event), do: put(event, :answer_overdue, [])

  @impl true
  def installer_assigned(%InstallerAssigned{} = event) do
    put(event, :installer_assigned,
      installer_id: event.installer_id,
      installer_name: event.installer_name,
      window_from: event.window_from,
      window_to: event.window_to
    )
  end

  @impl true
  def installer_released(%InstallerReleased{} = event) do
    put(event, :installer_released,
      installer_id: event.installer_id,
      installer_name: booked_name(event.order_id, event.installer_id),
      release_reason: event.reason
    )
  end

  @impl true
  def line_opened(%LineOpened{} = event),
    do: put(event, :kit_line_opened, sku: event.sku, kit_status: event.kit_status)

  @impl true
  def line_confirmed_in_stock(%LineConfirmedInStock{} = event),
    do: put(event, :kit_line_in_stock, sku: event.sku, kit_status: event.kit_status)

  @impl true
  def line_ordered(%LineOrdered{} = event) do
    put(event, :kit_line_ordered,
      sku: event.sku,
      expected_on: event.expected_on,
      kit_status: event.kit_status
    )
  end

  @impl true
  def line_received(%LineReceived{} = event),
    do: put(event, :kit_line_received, sku: event.sku, kit_status: event.kit_status)

  @impl true
  def kitting_completed(%KittingCompleted{} = event),
    do: put(event, :kit_complete, kit_status: :ready)

  @impl true
  def reset do
    repo().delete_all(Row)
    :ok
  end

  @doc """
  The role behind an actor the log keeps, `"actor:<subject>"`, `"system:<name>"`,
  `"policy:<name>"` or `"pm:<name>"` (a process manager), for `fact`: `{role, subject}`. A
  person's role is the one human actor that the command recording `fact` names in `by:`;
  `:direct_order` stands for `:received` with no quote, which a planner takes in.
  """
  @spec role(String.t() | nil, atom()) :: {atom() | nil, String.t() | nil}
  def role("actor:" <> subject, fact), do: {human_role(fact), subject}
  def role("system:sample_data", _fact), do: {:sample_data, nil}
  def role("policy:accept_handed_over_orders", _fact), do: {:sales_coordinator, nil}
  def role("policy:" <> _name, _fact), do: {:field_service, nil}
  def role("pm:" <> _name, _fact), do: {:field_service, nil}
  def role(_unknown, _fact), do: {nil, nil}

  defp human_role(:received), do: :sales_coordinator
  defp human_role(:direct_order), do: :planner

  defp human_role(fact)
       when fact in [:crew_on_site, :site_not_ready, :installed],
       do: :installer

  defp human_role(fact)
       when fact in [:kit_line_in_stock, :kit_line_ordered, :kit_line_received, :kit_complete],
       do: :warehouse

  defp human_role(_planner_fact), do: :planner

  defp unless_relayed(event, fact, details) do
    if actor(event.__meta__.actor) == "policy:relay_site_reports",
      do: :ok,
      else: put(event, fact, details)
  end

  # A second delivery or a rebuild writes the same row again, and changes nothing.
  defp put(event, fact, details) do
    {role, subject} = role(actor(event.__meta__.actor), taken_in(event, fact))

    row =
      Map.merge(
        %{
          order_id: event.order_id,
          position: event.__meta__.position,
          occurred_at: event.__meta__.occurred_at,
          fact: fact,
          actor_role: role,
          actor_subject: subject
        },
        Map.new(details)
      )

    repo().insert_all(Row, [row], on_conflict: :nothing, conflict_target: [:order_id, :position])
    :ok
  end

  defp taken_in(%OrderAccepted{quote_reference: nil}, :received), do: :direct_order
  defp taken_in(_event, fact), do: fact

  defp actor(%EhosContract.Actor{} = actor), do: EhosContract.Actor.label(actor)
  defp actor(label), do: label

  defp last_window(order_id) do
    from(r in Row,
      where:
        r.order_id == ^order_id and r.fact in ^[:window_confirmed, :window_rescheduled] and
          not is_nil(r.window_from),
      order_by: [desc: r.position],
      limit: 1,
      select: %{window_from: r.window_from, window_to: r.window_to}
    )
    |> repo().one()
  end

  defp booked_name(order_id, installer_id) do
    from(r in Row,
      where:
        r.order_id == ^order_id and r.fact == ^:installer_assigned and
          r.installer_id == ^installer_id,
      order_by: [desc: r.position],
      limit: 1,
      select: r.installer_name
    )
    |> repo().one()
  end

  defp repo, do: EhosContract.Config.fetch!(:repo)
end
