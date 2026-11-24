defmodule KestrowFieldService.Record do
  @moduledoc """
  How the promises and the work have gone, week by week, for the pages' figures: the engine's
  verdicts for each week (`KestrowFieldService.Planning.promise_outcomes/3`) and the board's
  timestamps, from the log alone. A week the log holds nothing of counts nothing (docs/planning.md,
  "No imported history").
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Clock, Planning}

  @typedoc "A week's record of the four-hour answer and of the windows that ended."
  @type week :: %{
          week_of: Date.t(),
          answered: non_neg_integer(),
          answered_within: non_neg_integer(),
          windows: non_neg_integer(),
          installed_within: non_neg_integer(),
          starts: non_neg_integer(),
          kit_ready: non_neg_integer(),
          site_not_ready: non_neg_integer(),
          crew_days_lost: non_neg_integer()
        }

  @doc "The Monday of the week `day` falls in."
  @spec monday(Date.t()) :: Date.t()
  def monday(%Date{} = day), do: Date.add(day, 1 - Date.day_of_week(day))

  @doc """
  The `count` whole weeks before the week of `today`, oldest first: the engine's verdicts for the
  answers and the windows, and the board's timestamps for kit ready by the start.
  """
  @spec weeks(Actor.t(), [map()], Date.t(), pos_integer()) :: {:ok, [week()]} | {:error, term()}
  def weeks(%Actor{} = actor, board, today, count) do
    this_week = monday(today)
    mondays = for n <- count..1//-1, do: Date.add(this_week, -7 * n)

    # The events up to today: the verdicts are judged at this moment, so an answer given this week
    # to an order of a counted week must be read, or it would count as late.
    with {:ok, outcomes} <- Planning.promise_outcomes(actor, List.first(mondays), today) do
      {:ok, Enum.map(mondays, &from_log(&1, outcomes, board))}
    end
  end

  @doc "The share of `part` in `whole`, as a percentage, or nil when `whole` is nothing."
  @spec share(non_neg_integer(), non_neg_integer()) :: float() | nil
  def share(_part, 0), do: nil
  def share(part, whole), do: part * 100 / whole

  defp from_log(monday, outcomes, board) do
    answered = runs(outcomes, :window_answered_within_four_hours, monday)
    windows = runs(outcomes, :installed_within_the_window, monday)
    starts = Enum.filter(board, &in_week?(&1.on_site_at, monday))

    %{
      week_of: monday,
      answered: Enum.count(answered, &(&1.verdict in [:satisfied, :violated])),
      answered_within: Enum.count(answered, &(&1.verdict == :satisfied)),
      windows: Enum.count(windows, &(&1.verdict in [:satisfied, :violated])),
      installed_within:
        Enum.count(windows, &(&1.verdict == :satisfied and &1.via == :eventually)),
      starts: length(starts),
      kit_ready: Enum.count(starts, &kit_before_start?/1),
      # Not counted yet: the board keeps no time a site was found not ready.
      site_not_ready: 0,
      crew_days_lost: 0
    }
  end

  defp runs(outcomes, promise, monday) do
    for %{promise: ^promise, runs: runs} <- outcomes,
        run <- runs,
        in_week?(run.from_at, monday),
        do: run
  end

  defp kit_before_start?(%{kitted_at: nil}), do: false

  defp kit_before_start?(%{kitted_at: kitted, on_site_at: on_site}),
    do: DateTime.compare(kitted, on_site) != :gt

  defp in_week?(nil, _monday), do: false

  defp in_week?(%DateTime{} = at, monday) do
    day = Clock.date_of(at)
    Date.compare(day, monday) != :lt and Date.diff(day, monday) < 7
  end
end
