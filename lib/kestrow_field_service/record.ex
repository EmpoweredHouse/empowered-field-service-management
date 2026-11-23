defmodule KestrowFieldService.Record do
  @moduledoc """
  How the promises and the work have gone, week by week, for the pages' figures: the engine's
  verdicts for each week the log holds (`KestrowFieldService.Planning.promise_outcomes/3`), and
  `KestrowFieldService.DemoHistory` for a week before the log began, which the page labels as
  demo data. The log begins on the Monday of the first order the board knows.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{DemoHistory, Planning}

  @typedoc "A week's record of the four-hour answer and of the windows that ended."
  @type week :: %{
          week_of: Date.t(),
          demo?: boolean(),
          answered: non_neg_integer(),
          answered_within: non_neg_integer(),
          windows: non_neg_integer(),
          installed_within: non_neg_integer(),
          starts: non_neg_integer(),
          kit_ready: non_neg_integer(),
          site_not_ready: non_neg_integer(),
          crew_days_lost: non_neg_integer(),
          booked_share: number() | nil
        }

  @doc "The Monday of the week `day` falls in."
  @spec monday(Date.t()) :: Date.t()
  def monday(%Date{} = day), do: Date.add(day, 1 - Date.day_of_week(day))

  @doc "The Monday of the week the log began, from the board's first order; `today`'s with none."
  @spec log_began([map()], Date.t()) :: Date.t()
  def log_began(board, today) do
    board
    |> Enum.map(&DateTime.to_date(&1.received_at))
    |> Enum.min(Date, fn -> today end)
    |> monday()
  end

  @doc """
  The `count` whole weeks before the week of `today`, oldest first: the fixture's for a week
  before the log began, the engine's verdicts otherwise. Kit ready by the start and a site not
  ready come from the board's timestamps for a week of the log.
  """
  @spec weeks(Actor.t(), [map()], Date.t(), pos_integer()) :: {:ok, [week()]} | {:error, term()}
  def weeks(%Actor{} = actor, board, today, count) do
    this_week = monday(today)
    began = log_began(board, today)
    mondays = for n <- count..1//-1, do: Date.add(this_week, -7 * n)
    logged = Enum.filter(mondays, &(Date.compare(&1, began) != :lt))

    with {:ok, outcomes} <- outcomes(actor, logged) do
      {:ok, Enum.map(mondays, &week(&1, began, outcomes, board))}
    end
  end

  @doc "The share of `part` in `whole`, as a percentage, or nil when `whole` is nothing."
  @spec share(non_neg_integer(), non_neg_integer()) :: float() | nil
  def share(_part, 0), do: nil
  def share(part, whole), do: part * 100 / whole

  defp outcomes(_actor, []), do: {:ok, []}

  defp outcomes(actor, mondays) do
    Planning.promise_outcomes(actor, List.first(mondays), Date.add(List.last(mondays), 6))
  end

  defp week(monday, began, outcomes, board) do
    if Date.compare(monday, began) == :lt do
      from_fixture(monday)
    else
      from_log(monday, outcomes, board)
    end
  end

  defp from_fixture(monday) do
    case DemoHistory.week(monday) do
      nil -> empty(monday, true)
      week -> Map.put(week, :demo?, true)
    end
  end

  defp from_log(monday, outcomes, board) do
    answered = runs(outcomes, :window_answered_within_four_hours, monday)
    windows = runs(outcomes, :installed_within_the_window, monday)
    starts = Enum.filter(board, &in_week?(&1.on_site_at, monday))

    %{
      empty(monday, false)
      | answered: Enum.count(answered, &(&1.verdict in [:satisfied, :violated])),
        answered_within: Enum.count(answered, &(&1.verdict == :satisfied)),
        windows: Enum.count(windows, &(&1.verdict in [:satisfied, :violated])),
        installed_within:
          Enum.count(windows, &(&1.verdict == :satisfied and &1.via == :eventually)),
        starts: length(starts),
        kit_ready: Enum.count(starts, &kit_before_start?/1)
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
    day = DateTime.to_date(at)
    Date.compare(day, monday) != :lt and Date.diff(day, monday) < 7
  end

  defp empty(monday, demo?) do
    %{
      week_of: monday,
      demo?: demo?,
      answered: 0,
      answered_within: 0,
      windows: 0,
      installed_within: 0,
      starts: 0,
      kit_ready: 0,
      site_not_ready: 0,
      crew_days_lost: 0,
      booked_share: nil
    }
  end
end
