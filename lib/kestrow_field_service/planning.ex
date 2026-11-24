defmodule KestrowFieldService.Planning do
  @moduledoc """
  The pages' door onto the planner's views of crews and promises. Each function asks the
  contracts' queries as the person signed in, through `EhOsContract.call/3`, so the engine asks
  whether they may first: the crew views read `installers` and `schedule_board`, which only a
  planner may ask both of, and the promise views `order_status` or `schedule_board`. A person
  without them gets `{:error, :missing_capability}`, as from the query.

  `KestrowFieldService.Fulfilment.Plan` computes the crew views from those rows, by the rules
  docs/planning.md states. The promise views are the engine's own verdicts for each run
  (`EhOsContract.Trace.evaluate/3`), the ones its conformance report counts, but for the answer's:
  it is due four working hours after the handover (`WorkingHours.answer_due/1`), which the
  engine's fixed window does not count, so it is judged here by that hour.

  None of these is a query of the contract: each is computed from queries that are, for a page.
  """

  alias EhOsContract.{Actor, Trace}
  alias KestrowFieldService.Clock
  alias KestrowFieldService.Fulfilment.{Plan, WorkingHours}
  alias KestrowFieldService.Processes.OrderToInstallation

  @promises [:window_answered_within_four_hours, :installed_within_the_window]
  @process "kestrow-field-service.order_to_installation"

  @doc """
  The names of the people `subjects` are, as EHOS's people give them, each `nil` when EHOS gives
  none: the signed-in person's own (`actor.subject`), or those a history names. A page shows the
  role where the name is `nil`.
  """
  @spec names([String.t() | nil]) :: %{String.t() => String.t() | nil}
  defdelegate names(subjects), to: KestrowFieldService.People

  @doc """
  For each working day of `from`..`to`: the qualified installers free for a job needing
  `required` (qualification codes), in pairs, in the region of `postcode` and overall, and why
  each of the others is not.
  """
  @spec crew_availability(Actor.t(), [atom()], Date.t(), Date.t(), String.t() | nil) ::
          {:ok, [map()]} | {:error, term()}
  def crew_availability(%Actor{} = actor, required, from, to, postcode) do
    with {:ok, installers, board} <- crews(actor, from) do
      {:ok, Plan.crew_availability(installers, board, required, from, to, postcode)}
    end
  end

  @doc "Each installer's weekdays of `from`..`to`: state, hours booked and order."
  @spec installer_load(Actor.t(), Date.t(), Date.t()) :: {:ok, [map()]} | {:error, term()}
  def installer_load(%Actor{} = actor, from, to) do
    with {:ok, installers, board} <- crews(actor, from) do
      {:ok, Plan.installer_load(installers, references(board), from, to)}
    end
  end

  @doc "Capacity in crew-days for `weeks` weeks from the week of `from`, by qualification set."
  @spec crew_capacity(Actor.t(), Date.t(), pos_integer()) :: {:ok, [map()]} | {:error, term()}
  def crew_capacity(%Actor{} = actor, from, weeks) when weeks > 0 do
    with {:ok, installers, board} <- crews(actor, from) do
      {:ok, Plan.crew_capacity(installers, board, from, weeks)}
    end
  end

  @doc "Booked, soft and roster hours for each week `from`..`to` touches."
  @spec utilisation_by_week(Actor.t(), Date.t(), Date.t()) :: {:ok, [map()]} | {:error, term()}
  def utilisation_by_week(%Actor{} = actor, from, to) do
    with {:ok, installers, board} <- crews(actor, from) do
      {:ok, Plan.utilisation_by_week(installers, board, from, to)}
    end
  end

  @doc """
  The verdict of each promise for one order, as the conformance report judges it now: `pending`,
  `satisfied` (`via` `eventually` or `or_else`), `violated` or `suspended`. A promise whose
  `from` has not occurred for the order has no verdict and is left out.
  """
  @spec promise_status(Actor.t(), String.t()) :: {:ok, [map()]} | {:error, term()}
  def promise_status(%Actor{} = actor, order_id) do
    with {:ok, _row} <- ask(actor, "order_status", %{"order_id" => order_id}) do
      run = run_key(order_id)

      {:ok,
       for(
         promise <- @promises,
         verdict <- evaluate(promise, %{run => order_id}, instance: run),
         do: verdict
       )}
    end
  end

  @doc """
  For each promise, the runs whose `from` occurred in `from`..`to` (days, UTC), judged on the
  events of the period, with their order's reference, and the count of each verdict.
  """
  @spec promise_outcomes(Actor.t(), Date.t(), Date.t()) :: {:ok, [map()]} | {:error, term()}
  def promise_outcomes(%Actor{} = actor, from, to) do
    with {:ok, board} <- ask(actor, "schedule_board", %{"from" => Date.to_iso8601(from)}) do
      references = references(board)
      orders = Map.new(board, &{run_key(&1.order_id), &1.order_id})
      since = Clock.midnight(from)
      until = Clock.midnight(Date.add(to, 1))

      {:ok,
       for promise <- @promises do
         runs =
           for verdict <- evaluate(promise, orders, since: since, until: until) do
             Map.put(verdict, :order_reference, references[verdict.order_id])
           end

         %{promise: promise, runs: runs, counts: counts(runs)}
       end}
    end
  end

  # The board from the view's first day: an order installed before it books no day the view shows.
  defp crews(actor, from) do
    with {:ok, roster} <- KestrowFieldService.Ask.roster(actor),
         {:ok, board} <- ask(actor, "schedule_board", %{"from" => Date.to_iso8601(from)}) do
      {:ok, Plan.installers(roster, board), board}
    end
  end

  defp ask(actor, query, params),
    do: EhOsContract.call({:query, "kestrow-field-service." <> query}, params, actor: actor)

  defp references(board),
    do:
      for(
        order <- board,
        order.order_reference,
        into: %{},
        do: {order.order_id, order.order_reference}
      )

  # The key the engine files an order's run under, which `Trace.evaluate/3` names a run by. No
  # public function of the engine gives it (docs/platform-issues.md).
  defp run_key(order_id), do: EhOsContract.Key.join([@process, order_id])

  # The verdicts of `promise`, each with the order its run is of, from `orders`, run key to id.
  defp evaluate(promise, orders, opts) do
    now = Clock.current().now()

    for verdict <- Trace.evaluate(OrderToInstallation, promise, [now: now] ++ opts) do
      judged(
        %{
          promise: promise,
          order_id: Map.get(orders, verdict.instance_id),
          verdict: verdict.verdict,
          via: verdict.via,
          from_at: verdict.from_at,
          deadline_at: verdict.deadline_at,
          resolved_at: verdict.resolved_at
        },
        now
      )
    end
  end

  # The answer is kept by one given by its due time, four working hours on; the engine's window,
  # the longest those take, keeps an answer that came later, which is broken here. With none,
  # it is pending until that time, as the engine judges a window.
  defp judged(%{promise: :window_answered_within_four_hours, from_at: from_at} = run, now) do
    due = WorkingHours.answer_due(from_at)

    cond do
      run.resolved_at && DateTime.compare(run.resolved_at, due) != :gt ->
        %{run | deadline_at: due}

      DateTime.compare(now, due) == :lt ->
        %{run | verdict: :pending, via: nil, resolved_at: nil, deadline_at: due}

      true ->
        %{run | verdict: :violated, via: nil, resolved_at: nil, deadline_at: due}
    end
  end

  defp judged(run, _now), do: run

  defp counts(runs) do
    Map.merge(
      %{satisfied: 0, violated: 0, pending: 0, suspended: 0, via_or_else: 0},
      Enum.frequencies_by(runs, & &1.verdict)
    )
    |> Map.put(:via_or_else, Enum.count(runs, &(&1.via == :or_else)))
  end
end
