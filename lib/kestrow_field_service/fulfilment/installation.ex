defmodule KestrowFieldService.Fulfilment.Installation do
  @moduledoc """
  What `Orders`' `installation` decides, from acceptance to installed. Its lifecycle refuses a
  command in a status it does not admit before a callback runs; the callbacks hold the windows to
  their rules.

  Accepting an order again is idempotent: the same order, field for field, changes nothing and
  is accepted with no event, and another one under the same `order_id` is refused.
  """

  use KestrowFieldService.Contracts.Orders, aggregate: :installation

  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar

  @longest_window_days 14
  @most_units 1_000
  @longest_lead_days 365
  @most_minutes_per_unit 2_400
  @most_lines 100
  @most_components 50

  @impl true
  def accept_order(%AcceptOrder{lines: []}, _state), do: reject(:order_has_lines)

  def accept_order(%AcceptOrder{} = command, state) do
    with :ok <- order_rules(command), do: accept(command, state)
  end

  @impl true
  def propose_window(%ProposeWindow{} = command, _state) do
    with :ok <- window_rules(command) do
      emit(%WindowProposed{
        order_id: command.order_id,
        window_from: command.window_from,
        window_to: command.window_to
      })
    end
  end

  @impl true
  def confirm_window(%ConfirmWindow{} = command, state) do
    with :ok <- window_rules(command),
         :ok <- agreed(command.window_from, command.window_to, state) do
      emit(%WindowConfirmed{
        order_id: command.order_id,
        window_from: command.window_from,
        window_to: command.window_to
      })
    end
  end

  @impl true
  def reschedule_window(%RescheduleWindow{} = command, _state) do
    with :ok <- window_rules(command) do
      emit(%WindowRescheduled{
        order_id: command.order_id,
        window_from: command.window_from,
        window_to: command.window_to,
        reason: command.reason
      })
    end
  end

  # `installation_window` issues it on the window's first day; by then the window may have been
  # reported from, but never left unconfirmed.
  @impl true
  def open_window(%OpenWindow{order_id: order_id}, %State{status: status})
      when status in [:window_confirmed, :on_site, :site_not_ready],
      do: emit(%WindowOpened{order_id: order_id})

  def open_window(_command, _state), do: reject(:only_a_confirmed_window_changes)

  @impl true
  def report_on_site(%ReportOnSite{order_id: order_id}, _state),
    do: emit(%CrewArrivedOnSite{order_id: order_id})

  @impl true
  def report_site_not_ready(%ReportSiteNotReady{order_id: order_id, problem: problem}, _state),
    do: emit(%SiteFoundNotReady{order_id: order_id, problem: problem})

  @impl true
  def report_installed(%ReportInstalled{order_id: order_id}, _state),
    do: emit(%OrderInstalled{order_id: order_id})

  @impl true
  def record_answer_overdue(%RecordAnswerOverdue{order_id: order_id, due_at: due_at}, _state),
    do: emit(%AnswerOverdue{order_id: order_id, due_at: due_at})

  @impl true
  def evolve(state, %OrderAccepted{} = event) do
    %{
      state
      | accepted: digest(event),
        requested_from: event.requested_from,
        requested_to: event.requested_to
    }
  end

  def evolve(state, %WindowProposed{window_from: from, window_to: to}),
    do: %{state | proposed_from: from, proposed_to: to}

  def evolve(state, _), do: state

  defp accepted(command) do
    emit(%OrderAccepted{
      order_id: command.order_id,
      quote_reference: command.quote_reference,
      customer_name: command.customer_name,
      site_address: command.site_address,
      postcode: command.postcode,
      requested_from: command.requested_from,
      requested_to: command.requested_to,
      lines: command.lines
    })
  end

  # What makes an order the same order when it is accepted again, as one number in the state.
  defp digest(order) do
    :erlang.phash2(
      {order.quote_reference, order.customer_name, order.site_address, order.postcode,
       order.requested_from, order.requested_to, Enum.map(order.lines, &Map.from_struct/1)}
    )
  end

  defp quantities_at_least_one?(lines) do
    Enum.all?(lines, fn line ->
      line.quantity >= 1 and Enum.all?(line.components, &(&1.quantity >= 1))
    end)
  end

  # Generous for any doorset Kestrow sells; what it keeps out is a figure that would push a kit's
  # date past the calendar, or a crew's minutes past what a row can hold.
  defp figures_within_reason?(lines) do
    Enum.all?(lines, fn line ->
      line.quantity <= @most_units and line.install_minutes_per_unit in 0..@most_minutes_per_unit and
        Enum.all?(line.components, fn component ->
          component.quantity <= @most_units and component.lead_days in 0..@longest_lead_days
        end)
    end)
  end

  # The rules the order itself keeps, whatever was accepted before.
  defp order_rules(command) do
    cond do
      not quantities_at_least_one?(command.lines) -> reject(:quantities_at_least_one)
      not figures_within_reason?(command.lines) -> reject(:figures_within_reason)
      not within_size?(command.lines) -> reject(:order_within_size)
      Enum.any?(command.lines, &(&1.components == [])) -> reject(:lines_name_their_components)
      before?(command.requested_to, command.requested_from) -> reject(:window_in_order)
      before?(command.requested_to, today(command)) -> reject(:requested_window_not_over)
      true -> :ok
    end
  end

  # The same order again, field for field, is accepted with no event; another is refused.
  defp accept(command, state) do
    cond do
      state.accepted == nil -> accepted(command)
      state.accepted == digest(command) -> emit([])
      true -> reject(:accepted_order_unchanged)
    end
  end

  defp window_rules(%{window_from: from, window_to: to} = command) do
    cond do
      before?(to, from) ->
        reject(:window_in_order)

      Date.diff(to, from) + 1 > @longest_window_days ->
        reject(:window_at_most_two_weeks)

      before?(from, today(command)) ->
        reject(:window_not_in_the_past)

      not (InstallationCalendar.working_day(from) and InstallationCalendar.working_day(to)) ->
        reject(:window_on_working_days)

      true ->
        :ok
    end
  end

  # The business's day the command was sent on: London's. The seed sends its steps at the story's
  # times (`EhosContract.Clock.at/2`), so its today is the story's.
  defp today(command), do: KestrowFieldService.Clock.date_of(command.__meta__.occurred_at)

  defp agreed(from, to, state) do
    inside_requested =
      not before?(from, state.requested_from) and not before?(state.requested_to, to)

    as_proposed = from == state.proposed_from and to == state.proposed_to

    if inside_requested or as_proposed, do: :ok, else: reject(:window_agreed_with_customer)
  end

  defp before?(a, b), do: Date.compare(a, b) == :lt

  defp within_size?(lines),
    do:
      length(lines) <= @most_lines and
        Enum.all?(lines, &(length(&1.components) <= @most_components))
end
