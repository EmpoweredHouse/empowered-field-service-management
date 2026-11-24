defmodule KestrowFieldService.Inbox do
  @moduledoc """
  The planner's inbox: the orders waiting for an answer within four working hours of being handed
  over (`WorkingDays.answer_due/1`), those waiting for the customer to agree to another window,
  and those answered today; for the order chosen, what fits in the window the customer asked for
  (the estimate and the free qualified pairs of each working day of it); and the record of the
  four-hour answer over the last twelve weeks. Every read is a query of the contracts asked as the person signed in, so a
  person who is not a planner is refused (`{:error, :missing_capability}`).

  The planner answers with `confirm/5` or `propose/5`, which issue `confirm_window` and
  `propose_window` as the person.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock, Planning, Record, WorkingDays}
  @record_weeks 12

  @doc """
  The inbox now, with the order `reference` (or id) chosen, else the first waiting. Answers the
  time, the three lists, the overdue count, the twelve weeks' record and the chosen order with
  what fits it, or why it cannot be read.
  """
  @spec view(Actor.t(), String.t() | nil) :: {:ok, map()} | {:error, term()}
  def view(%Actor{} = actor, reference \\ nil) do
    now = Clock.current().now()
    today = Clock.date_of(now)

    with {:ok, board} <- Ask.board(actor),
         {:ok, record} <- Record.weeks(actor, board, today, @record_weeks),
         {:ok, lists} <- lists(actor, board, today),
         {:ok, chosen} <- chosen(actor, board, lists, reference, today) do
      {:ok,
       Map.merge(lists, %{
         now: now,
         overdue: Enum.count(lists.waiting, &(DateTime.compare(&1.deadline_at, now) == :lt)),
         record: summary(record),
         chosen: chosen
       })}
    end
  end

  @doc """
  Subscribes the calling page to the orders Sales hands over: it gets `{:order_accepted, order_id}`
  as the order is accepted, a moment before it can be read (`KestrowFieldService.Arrivals`).
  """
  @spec subscribe() :: :ok | {:error, term()}
  defdelegate subscribe, to: KestrowFieldService.Arrivals

  @doc "How many orders wait for an answer: the sidebar's count."
  @spec waiting_count(Actor.t()) :: non_neg_integer()
  def waiting_count(%Actor{} = actor) do
    case Ask.board(actor) do
      {:ok, board} -> Enum.count(board, &(&1.status == :received))
      {:error, _reason} -> 0
    end
  end

  @doc "Confirms the window `from`..`to` for `order_id` (`confirm_window`), under `key`."
  @spec confirm(Actor.t(), String.t(), Date.t(), Date.t(), String.t()) ::
          {:ok, EhOsContract.Receipt.t()} | {:error, term()}
  def confirm(%Actor{} = actor, order_id, %Date{} = from, %Date{} = to, key) do
    params = %{"window_from" => Date.to_iso8601(from), "window_to" => Date.to_iso8601(to)}
    Ask.command(actor, "confirm_window", params, %{order_id: order_id}, key)
  end

  @doc """
  Proposes the customer the window the form's `params` name (`window_from`, `window_to`) for
  `order_id` (`propose_window`), under `key`, then confirms it as the customer agreed to it
  (`confirm_window`, the same dates, under `key` with `:agreed` after it), as the same planner.
  For now the customer agrees to a proposal from the inbox at once, so Sales sees the window
  confirmed (docs/pages.md, "Decisions"); a proposal sent another way waits for the customer, and
  `confirm/5` with its dates confirms it. Answers the confirmation's receipt, or the refusal of
  whichever command refused.
  """
  @spec propose(Actor.t(), String.t(), map(), String.t()) ::
          {:ok, EhOsContract.Receipt.t()} | {:error, term()}
  def propose(%Actor{} = actor, order_id, params, key) when is_map(params) do
    data = %{order_id: order_id}
    window = Map.take(params, ["window_from", "window_to"])

    with {:ok, _proposed} <- Ask.command(actor, "propose_window", params, data, key) do
      Ask.command(actor, "confirm_window", window, data, key <> ":agreed")
    end
  end

  defp lists(actor, board, today) do
    waiting =
      board |> Enum.filter(&(&1.status == :received)) |> Enum.sort_by(& &1.received_at, DateTime)

    proposed = Enum.filter(board, &(&1.status == :window_proposed))

    confirmed_today =
      Enum.filter(
        board,
        &(&1.window_confirmed_at && Clock.date_of(&1.window_confirmed_at) == today)
      )

    with {:ok, waiting} <- summarise(actor, waiting, %{}),
         {:ok, histories} <- proposals(actor, proposed),
         {:ok, proposed} <- summarise(actor, proposed, histories),
         {:ok, confirmed_today} <- summarise(actor, confirmed_today, %{}) do
      {:ok,
       %{
         waiting: waiting,
         proposed: Enum.sort_by(proposed, & &1.answered_at, {:desc, DateTime}),
         answered_today: Enum.sort_by(confirmed_today, & &1.answered_at, {:desc, DateTime})
       }}
    end
  end

  # When each order waiting for the customer was proposed its window: the latest proposal.
  defp proposals(actor, orders) do
    Enum.reduce_while(orders, {:ok, %{}}, fn order, {:ok, acc} ->
      case Ask.query(actor, "order_history", %{"order_id" => order.order_id}) do
        {:ok, history} -> {:cont, {:ok, Map.put(acc, order.order_id, proposed_at(history))}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp proposed_at(history) do
    history
    |> Enum.filter(&(&1.fact == :window_proposed))
    |> Enum.map(& &1.occurred_at)
    |> Enum.max(DateTime, fn -> nil end)
  end

  defp summarise(actor, orders, proposed_at) do
    Enum.reduce_while(orders, {:ok, []}, fn order, {:ok, acc} ->
      case Ask.query(actor, "order_lines", %{"order_id" => order.order_id}) do
        {:ok, lines} -> {:cont, {:ok, [summary(order, lines, proposed_at) | acc]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> then(fn
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end)
  end

  defp summary(order, lines, proposed_at) do
    answered_at = order.window_confirmed_at || Map.get(proposed_at, order.order_id)

    Map.merge(order, %{
      lines: lines,
      deadline_at: WorkingDays.answer_due(order.received_at),
      answered_at: answered_at
    })
  end

  defp chosen(actor, board, lists, reference, today) do
    listed = lists.waiting ++ lists.proposed ++ lists.answered_today

    case Ask.find(listed, reference) || chosen_answered(board, reference) ||
           List.first(lists.waiting) do
      nil -> {:ok, nil}
      %{status: :received} = order -> fits(actor, order, today)
      order -> {:ok, order}
    end
  end

  # An order the planner answered stays chosen, to show what became of the answer.
  defp chosen_answered(board, reference) do
    case Ask.find(board, reference) do
      nil -> nil
      order -> summary(order, [], %{})
    end
  end

  # What fits the order in the window the customer asked for: the estimate and each working
  # day's free qualified pairs, with the kit's longest line and the roster, whose names the
  # page gives for the pairs.
  defp fits(actor, order, today) do
    required = order.required_qualifications

    with {:ok, lines} <- lines(actor, order),
         {:ok, kit} <- Ask.query(actor, "kit_lines", %{"order_id" => order.order_id}),
         {:ok, roster} <- Ask.query(actor, "installers"),
         {:ok, estimate} <- estimate(actor, order, today),
         {:ok, days} <-
           Planning.crew_availability(
             actor,
             required,
             order.requested_from,
             order.requested_to,
             order.postcode
           ) do
      {:ok,
       Map.merge(order, %{
         lines: lines,
         kit: kit,
         longest_line: Enum.max_by(kit, & &1.lead_days, fn -> nil end),
         estimate: estimate,
         days: days,
         roster: roster
       })}
    end
  end

  defp lines(_actor, %{lines: lines}), do: {:ok, lines}
  defp lines(actor, order), do: Ask.query(actor, "order_lines", %{"order_id" => order.order_id})

  defp estimate(actor, order, today) do
    lead_days = if order.kit_ready_by, do: max(Date.diff(order.kit_ready_by, today), 0), else: 0

    Ask.query(actor, "estimate_installation_window", %{
      "required_qualifications" =>
        Enum.map_join(order.required_qualifications, ",", &Atom.to_string/1),
      "install_hours" => div(order.install_minutes + 59, 60),
      "parts_lead_days" => lead_days,
      "requested_from" => Date.to_iso8601(order.requested_from),
      "postcode" => order.postcode,
      "as_of" => Date.to_iso8601(today)
    })
  end

  defp summary(weeks) do
    answered = Enum.sum_by(weeks, & &1.answered)
    within = Enum.sum_by(weeks, & &1.answered_within)

    %{
      answered: answered,
      within: within,
      share: Record.share(within, answered),
      demo?: Enum.any?(weeks, & &1.demo?)
    }
  end
end
