defmodule KestrowFieldService.Crews do
  @moduledoc """
  Booking a crew for an order: every installer ranked for its window (`suggest_crew`), with each
  check they pass and what keeps the others off; the roster, for when someone comes back from
  leave and what else they hold; and the pairs the planner may book, both qualified, those of
  the order's region first. Read as the person signed in: only a planner may ask.

  The crew booked is the board's, written with the booking; the ranking is `crew_suggestions`,
  which follows a moment after a booking or a renewal.

  The orders waiting for a crew are those with a confirmed window and no crew yet (`waiting/1`),
  the earliest window first: the planner books them in that order.

  The planner books a pair with `assign/4`, one `assign_installer` for each, releases one with
  `release/4`, and records a renewal with `renew/4`.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock, WorkingDays}

  @doc """
  The crew page for `reference` (or id): the order, its window, the ranked installers, the pairs,
  and the orders waiting for a crew. `{:error, :not_found}` for a reference the board does not
  know.
  """
  @spec view(Actor.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def view(%Actor{} = actor, reference) do
    now = Clock.current().now()

    with {:ok, board} <- Ask.board(actor),
         {:ok, order} <- order(board, reference),
         {:ok, view} <- crew(actor, order, now) do
      {:ok, Map.put(view, :waiting, waiting_orders(board))}
    end
  end

  @doc "The orders with a confirmed window and no crew yet, the earliest window first."
  @spec waiting(Actor.t()) :: {:ok, map()} | {:error, term()}
  def waiting(%Actor{} = actor) do
    now = Clock.current().now()

    with {:ok, board} <- Ask.board(actor) do
      {:ok, %{now: now, today: Clock.date_of(now), orders: waiting_orders(board)}}
    end
  end

  @doc "Whether a board's `order` waits for a crew: its window confirmed, no crew booked yet."
  @spec waiting?(map()) :: boolean()
  def waiting?(order), do: order.status == :window_confirmed and not order.crew_assigned

  @doc """
  Books each installer of `installer_ids` on `order_id`'s crew in turn (`assign_installer`),
  under keys made from `key`. Stops at the first refusal: the ones booked before it stay.
  """
  @spec assign(Actor.t(), String.t(), [String.t()], String.t()) ::
          :ok | {:error, String.t(), term(), [String.t()]}
  def assign(%Actor{} = actor, order_id, installer_ids, key) do
    Enum.reduce_while(installer_ids, {:ok, []}, fn installer_id, {:ok, booked} ->
      case Ask.command(
             actor,
             "assign_installer",
             %{},
             %{order_id: order_id, installer_id: installer_id},
             "#{key}:#{installer_id}"
           ) do
        {:ok, _receipt} -> {:cont, {:ok, [installer_id | booked]}}
        {:error, reason} -> {:halt, {:error, installer_id, reason, Enum.reverse(booked)}}
      end
    end)
    |> case do
      {:ok, _booked} -> :ok
      error -> error
    end
  end

  @doc "Releases `installer_id` from `order_id`'s crew, as the planner's decision (`release_installer`)."
  @spec release(Actor.t(), String.t(), String.t(), String.t()) :: {:ok, term()} | {:error, term()}
  def release(%Actor{} = actor, order_id, installer_id, key) do
    Ask.command(
      actor,
      "release_installer",
      %{"reason" => "planner_decision"},
      %{order_id: order_id, installer_id: installer_id},
      key
    )
  end

  @doc """
  Records a renewal of `installer_id`'s qualification: the form's `params` name its `code` and
  `valid_until` (`record_qualification`).
  """
  @spec renew(Actor.t(), String.t(), map(), String.t()) :: {:ok, term()} | {:error, term()}
  def renew(%Actor{} = actor, installer_id, params, key) when is_map(params),
    do: Ask.command(actor, "record_qualification", params, %{installer_id: installer_id}, key)

  defp waiting_orders(board) do
    board
    |> Enum.filter(&waiting?/1)
    |> Enum.sort_by(& &1.order_reference)
    |> Enum.sort_by(& &1.confirmed_from, Date)
  end

  defp order(board, reference) do
    case Ask.find(board, reference) do
      nil -> {:error, :not_found}
      order -> {:ok, order}
    end
  end

  defp crew(actor, order, now) do
    with {:ok, suggestions} <- Ask.query(actor, "suggest_crew", %{"order_id" => order.order_id}),
         {:ok, roster} <- Ask.roster(actor) do
      {from, to} = window(order)
      roster = Map.new(roster, &{&1.installer_id, &1})
      days = WorkingDays.between(from, to)
      installers = Enum.map(suggestions, &installer(&1, roster, from))

      {:ok,
       %{
         now: now,
         order: order,
         confirmed?: order.confirmed_from != nil,
         window_from: from,
         window_to: to,
         working_days: days,
         installers: installers,
         pairs: pairs(Enum.filter(installers, &(&1.fit == :suitable))),
         crew: Enum.map(order.crew, &%{installer_id: &1.installer_id, installer_name: &1.name})
       }}
    end
  end

  defp window(%{confirmed_from: %Date{} = from, confirmed_to: to}), do: {from, to}
  defp window(%{proposed_from: %Date{} = from, proposed_to: to}), do: {from, to}
  defp window(order), do: {order.requested_from, order.requested_to}

  defp installer(suggestion, roster, from) do
    held = Map.get(roster, suggestion.installer_id, %{qualifications: [], unavailable: []})

    suggestion
    |> Map.put(:qualifications, held.qualifications)
    |> Map.put(:back_from_leave, back_from_leave(held.unavailable, from))
  end

  # The first day of the window, when a stretch of days off ends in the week before it.
  defp back_from_leave(unavailable, from) do
    if Enum.any?(unavailable, &(Date.diff(from, &1.to) in 1..7)), do: from
  end

  # The two best pairs within the order's region, then the best pair from elsewhere; each pair's
  # installers in their rank.
  defp pairs(suitable) do
    candidates =
      for {a, i} <- Enum.with_index(suitable),
          {b, j} <- Enum.with_index(suitable),
          i < j,
          do: %{
            installers: [a, b],
            in_region: Enum.count([a, b], & &1.in_region),
            back: Enum.count([a, b], & &1.back_from_leave),
            rank: i + j
          }

    ranked = Enum.sort_by(candidates, &{-&1.in_region, &1.back, &1.rank})
    local = ranked |> Enum.filter(&(&1.in_region == 2)) |> Enum.take(2)
    away = ranked |> Enum.filter(&(&1.in_region == 0)) |> Enum.take(1)

    case local ++ away do
      [] -> Enum.take(ranked, 3)
      pairs -> pairs
    end
  end
end
