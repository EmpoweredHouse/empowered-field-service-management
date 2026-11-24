defmodule KestrowFieldService.Load do
  @moduledoc """
  The crews' load for the planner and the operations manager, in three views:

  - **by installer**: eight weeks of each installer's weekdays from next Monday, or from the
    Monday the planner moved to, with the hours booked and each day's state
    (`KestrowFieldService.Planning.installer_load/3`), the days of their firm two weeks, the fire door
    pairs nobody has booked each day (`crew_availability/5`), and the work nobody is on yet: the
    confirmed orders with no crew, and those accepted and not yet dated, at their proposed or
    estimated window;
  - **capacity**: eight weeks of crew-days by qualification set (`crew_capacity/3`), who holds
    what, and the certificates that end in the next 120 days (`expiring_qualifications`);
  - **region and risk**: where the next ten working days' work is, who drives there, and what
    could go wrong.

  Every read is a query of the contracts, or a view of `Planning` computed from them, asked as
  the person signed in: only a planner may ask them all.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock, Planning, Schedule}

  @weeks 8

  @doc "The first Monday of the views: today when it is a Monday, else the next one."
  @spec first_monday(Date.t()) :: Date.t()
  def first_monday(today) do
    case Date.day_of_week(today) do
      1 -> today
      n -> Date.add(today, 8 - n)
    end
  end

  @doc """
  Eight weeks of each installer's load from the first Monday, or from the Monday `from` when the
  planner moved the weeks, their firm two weeks' days, and the work nobody is on yet.
  """
  @spec by_installer(Actor.t(), Date.t() | nil) :: {:ok, map()} | {:error, term()}
  def by_installer(%Actor{} = actor, from \\ nil) do
    now = Clock.current().now()
    today = Clock.date_of(now)
    firm_from = first_monday(today)
    from = from || firm_from
    to = Date.add(from, @weeks * 7 - 3)

    with {:ok, board} <- Ask.board(actor),
         {:ok, roster} <- Ask.roster(actor),
         {:ok, load} <- Planning.installer_load(actor, from, to),
         {:ok, firm} <- firm(actor, load, from, to, firm_from),
         {:ok, named} <- named(actor, board, from, today),
         {:ok, pairs} <- Planning.crew_availability(actor, [:fire_door_installer], from, to, nil),
         {:ok, undated} <- undated(actor, board, today) do
      roster = Map.new(roster, &{&1.installer_id, &1})

      {:ok,
       %{
         now: now,
         today: today,
         from: from,
         to: to,
         firm_from: firm_from,
         firm: Map.new(firm, &{&1.installer_id, firm_days(&1.days, firm_from)}),
         rows: rows(load, roster, board),
         pairs: Map.new(pairs, &{&1.day, &1.pairs_overall}),
         no_crew: Enum.filter(board, &(&1.status == :window_confirmed and not &1.crew_assigned)),
         undated: undated,
         board: Map.new(named, &{&1.order_id, &1})
       }}
    end
  end

  @doc """
  Eight weeks of capacity from the first Monday for the job's `set` (`:fd`, fire door; `:security`,
  security door with electrician), with who holds what and the renewals of the next 120 days.
  """
  @spec capacity(Actor.t(), :fd | :security) :: {:ok, map()} | {:error, term()}
  def capacity(%Actor{} = actor, set) do
    now = Clock.current().now()
    today = Clock.date_of(now)
    from = first_monday(today)
    codes = codes(set)

    with {:ok, board} <- Ask.board(actor),
         {:ok, roster} <- Ask.roster(actor),
         {:ok, weeks} <- Planning.crew_capacity(actor, from, @weeks),
         {:ok, expiring} <-
           Ask.query(actor, "expiring_qualifications", %{
             "as_of" => Date.to_iso8601(today),
             "within_days" => 120
           }) do
      {:ok,
       %{
         now: now,
         today: today,
         from: from,
         set: set,
         codes: codes,
         weeks: for(week <- weeks, Enum.sort(week.qualifications) == Enum.sort(codes), do: week),
         all_weeks: weeks,
         roster: Enum.sort_by(roster, & &1.name),
         expiring: expiring,
         board: board
       }}
    end
  end

  @doc "The qualifications a kind of job needs: fire door, or security door with electrician."
  @spec codes(:fd | :security) :: [atom()]
  def codes(:fd), do: [:fire_door_installer]
  def codes(:security), do: [:security_door_installer, :electrician]

  @doc """
  The next ten working days' work by region: each confirmed order in them with its crew, the
  work and the installers of the next eight weeks by region, and the work at risk in the next four
  weeks: a kit late or tight, a certificate that ends with the window, a window too tight, a
  confirmed window with no crew.
  """
  @spec region(Actor.t()) :: {:ok, map()} | {:error, term()}
  def region(%Actor{} = actor) do
    now = Clock.current().now()
    today = Clock.date_of(now)

    with {:ok, board} <- Ask.board(actor),
         {:ok, roster} <- Ask.roster(actor),
         {:ok, kit} <- Ask.query(actor, "kit_lines"),
         {:ok, suggested} <- suggested(actor, board) do
      {:ok,
       %{
         now: now,
         today: today,
         board: board,
         roster: Map.new(roster, &{&1.installer_id, &1}),
         installers: roster,
         kit: Enum.group_by(kit, & &1.order_id),
         suggested: suggested
       }}
    end
  end

  # For each confirmed order with no crew yet, the two installers suggested first.
  defp suggested(actor, board) do
    board
    |> Enum.filter(&(&1.status == :window_confirmed and not &1.crew_assigned))
    |> Enum.reduce_while({:ok, %{}}, fn order, {:ok, acc} ->
      case Ask.query(actor, "suggest_crew", %{"order_id" => order.order_id}) do
        {:ok, rows} ->
          best = rows |> Enum.filter(&(&1.fit == :suitable)) |> Enum.take(2)
          {:cont, {:ok, Map.put(acc, order.order_id, best)}}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  # The firm two weeks' load: the load read, while the weeks shown hold them all, else read again.
  defp firm(actor, load, from, to, firm_from) do
    firm_to = Date.add(firm_from, 11)

    if Date.compare(from, firm_from) != :gt and Date.compare(to, firm_to) != :lt,
      do: {:ok, load},
      else: Planning.installer_load(actor, firm_from, firm_to)
  end

  defp firm_days(days, firm_from), do: Enum.filter(days, &(Date.diff(&1.day, firm_from) in 0..11))

  # The orders a day shown may name: the board, which keeps the last four weeks' installations,
  # and the ones installed since the first day shown when the weeks start before that.
  defp named(actor, board, from, today) do
    if Date.compare(from, Date.add(today, -28)) == :lt,
      do: Ask.board(actor, from),
      else: {:ok, board}
  end

  # The orders accepted and not yet dated, each at the window it would take: the one proposed,
  # else the estimate's.
  defp undated(actor, board, today) do
    board
    |> Enum.filter(&(&1.status in [:received, :window_proposed]))
    |> Enum.reduce_while({:ok, []}, fn order, {:ok, acc} ->
      case window(actor, order, today) do
        {:ok, window} -> {:cont, {:ok, [Map.put(order, :window, window) | acc]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> then(fn
      {:ok, acc} -> {:ok, Enum.reverse(acc)}
      error -> error
    end)
  end

  defp window(_actor, %{proposed_from: %Date{} = from, proposed_to: to}, _today),
    do: {:ok, {from, to, :proposed}}

  defp window(actor, order, today) do
    case Schedule.estimate(actor, order, today) do
      {:ok, %{earliest_start: %Date{} = from, estimated_end: to}} -> {:ok, {from, to, :estimate}}
      {:ok, _none} -> {:ok, {order.requested_from, order.requested_to, :requested}}
      {:error, reason} -> {:error, reason}
    end
  end

  # The installers in the order a planner reads them: fire door first, the North first, the
  # one who holds more first, each followed by the partner they share most bookings with.
  defp rows(load, roster, board) do
    partners = partners(board)

    sorted =
      Enum.sort_by(load, fn row ->
        held =
          roster |> Map.get(row.installer_id, %{qualifications: []}) |> Map.get(:qualifications)

        fire = Enum.any?(held, &(&1.code == :fire_door_installer))
        {not fire, row.region != :north, -length(held), row.name}
      end)

    sorted
    |> Enum.reduce({[], MapSet.new()}, fn row, {acc, placed} ->
      if MapSet.member?(placed, row.installer_id) do
        {acc, placed}
      else
        partner =
          Enum.find(
            sorted,
            &(&1.installer_id == partners[row.installer_id] and
                not MapSet.member?(placed, &1.installer_id))
          )

        rows = Enum.reject([row, partner], &is_nil/1)
        {Enum.reverse(rows) ++ acc, Enum.reduce(rows, placed, &MapSet.put(&2, &1.installer_id))}
      end
    end)
    |> elem(0)
    |> Enum.reverse()
    |> Enum.map(
      &Map.put(
        &1,
        :qualifications,
        Map.get(roster, &1.installer_id, %{qualifications: []}).qualifications
      )
    )
    |> Enum.map(&Map.put(&1, :partner, partners[&1.installer_id]))
  end

  # Each installer's partner: whom they share the most bookings with.
  defp partners(board) do
    pairs =
      for order <- board,
          a <- order.crew,
          b <- order.crew,
          a.installer_id != b.installer_id,
          do: {a.installer_id, b.installer_id}

    pairs
    |> Enum.frequencies()
    |> Enum.group_by(fn {{a, _b}, _n} -> a end)
    |> Map.new(fn {a, counts} ->
      {a, counts |> Enum.max_by(fn {_pair, n} -> n end) |> elem(0) |> elem(1)}
    end)
  end
end
