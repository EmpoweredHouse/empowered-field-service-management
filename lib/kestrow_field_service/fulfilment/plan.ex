defmodule KestrowFieldService.Fulfilment.Plan do
  @moduledoc """
  The planner's views of the crews' time, computed from the roster (`installers`) and the board
  (`schedule_board`): who is free on each working day, each installer's booked hours, the
  capacity of each qualification set by week, and utilisation by week. Pure: it reads neither the
  log nor the clock; `KestrowFieldService.Planning` asks the two queries and hands their rows in.

  The rules, which docs/planning.md states for the process owner:

  - **Working days** are `installation_calendar`'s: Monday to Friday, except England's bank
    holidays. A weekday bank holiday shows as `:bank_holiday`; weekends are left out.
  - **An installer's hours on a booking**: the order's crew minutes shared equally by the crew
    booked for that window, worked 8 hours a working day from the window's first, the last day
    taking what is left, and the window's later days held at 0. A share longer than 8 hours on
    every working day of the window is spread evenly over them instead.
  - **Soft work**, an order with no crew booked for its window yet, is placed as a crew of two
    would work it, 16 crew hours a working day, from the confirmed window's first day, the
    proposed window's, or else the requested window's.
  - **Capacity** of a qualification set is crew-days: on each working day, the installers who
    hold every qualification of the set valid that day and are not unavailable, in pairs.
    Bookings do not reduce it; `held` and `soft` say what is spoken for. "If renewed" counts every
    qualification an installer holds as valid.
  - **Utilisation** is booked hours over the roster's hours: 8 a working day for each installer
    not unavailable that day, whether or not they hold a valid qualification.
  """

  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar
  alias KestrowFieldService.Fulfilment.{Crew, Regions}

  @day_minutes 8 * 60
  @crew_size 2
  @confirmed [:window_confirmed, :on_site, :site_not_ready, :installed]

  @typedoc "An installer of the roster, as `Crew` reads one, with their bookings from the board."
  @type installer :: %{
          installer_id: String.t(),
          name: String.t(),
          region: atom(),
          qualifications: %{atom() => Date.t()},
          unavailable: [Crew.range()],
          bookings: %{String.t() => Crew.range()},
          minutes: %{Date.t() => {String.t(), non_neg_integer()}}
        }

  @doc """
  The installers of `roster` (rows of `installers`) with their bookings on `board` (rows of
  `schedule_board`): each booking's window, and the minutes it takes on each working day.
  """
  @spec installers([map()], [map()]) :: [installer()]
  def installers(roster, board) do
    shares = shares(board)

    for row <- Enum.sort_by(roster, &{&1.name, &1.installer_id}) do
      mine = Map.get(shares, row.installer_id, [])

      %{
        installer_id: row.installer_id,
        name: row.name,
        region: row.region,
        qualifications: Map.new(row.qualifications, &{&1.code, &1.valid_until}),
        unavailable: Enum.map(row.unavailable, &{&1.from, &1.to}),
        bookings: Map.new(mine, &{&1.order_id, {&1.from, &1.to}}),
        minutes:
          Map.new(
            for share <- mine, {day, minutes} <- share.days, do: {day, {share.order_id, minutes}}
          )
      }
    end
  end

  @doc """
  Each weekday of `from`..`to` for each installer: its state, the hours booked and the order.
  States: `:bank_holiday`, `:unavailable`, `:booked`, `:held` (a window's day with no hours
  left), `:unbookable` (no qualification valid that day), `:free`. A day off inside a booking
  shows as `:unavailable` with the order, so the conflict shows.
  """
  @spec installer_load([installer()], %{String.t() => String.t()}, Date.t(), Date.t()) :: [map()]
  def installer_load(installers, references, from, to) do
    for installer <- installers do
      %{
        installer_id: installer.installer_id,
        name: installer.name,
        region: installer.region,
        days: for(day <- weekdays(from, to), do: load_day(installer, references, day))
      }
    end
  end

  @doc """
  For each working day of `from`..`to`: the installers free for a job needing `required`, in
  the region of `postcode` (every installer when it has none) and overall, in pairs, and why each
  of the rest is not: `:missing_qualification`, `:qualification_expired`, `:unavailable` or
  `:booked`, with the order. A confirmed window on `board` with no crew of two yet, needing the
  same qualifications, holds the installers it still needs that day (`held`), as the estimate
  holds them, so they are not counted free.
  """
  @spec crew_availability(
          [installer()],
          [map()],
          [atom()],
          Date.t(),
          Date.t(),
          String.t() | nil
        ) ::
          [map()]
  def crew_availability(installers, board, required, from, to, postcode) do
    region = Regions.of_postcode(postcode)
    references = references(board)
    holds = promised(board, required)

    for day <- working_days(from, to) do
      checks = Enum.map(installers, &{&1, availability(&1, required, day)})
      free = for {installer, :free} <- checks, do: installer
      in_region = Enum.filter(free, &(region == nil or &1.region == region))
      held = Enum.filter(holds, &within?(day, &1.window))
      held_in_region = held |> Enum.filter(&(region == nil or &1.region == region)) |> needed()
      free_in_region = max(length(in_region) - held_in_region, 0)
      free_overall = max(length(free) - needed(held), 0)

      %{
        day: day,
        region: region,
        free_in_region: free_in_region,
        pairs_in_region: div(free_in_region, @crew_size),
        free_overall: free_overall,
        pairs_overall: div(free_overall, @crew_size),
        held: Enum.map(held, &Map.delete(&1, :window)),
        blocked:
          for {installer, reason} <- checks, reason != :free do
            blocked(installer, reason, references, day)
          end
      }
    end
  end

  # The confirmed windows needing exactly `required` that a crew of two has not been booked for
  # yet, and how many installers each still needs.
  defp promised(board, required) do
    wanted = Enum.sort(required)

    for order <- board,
        order.status in [:window_confirmed, :on_site, :site_not_ready],
        Enum.sort(order.required_qualifications) == wanted,
        length(order.crew) < @crew_size do
      %{
        order_id: order.order_id,
        order_reference: order.order_reference,
        region: order.region,
        installers: @crew_size - length(order.crew),
        window: {order.confirmed_from, order.confirmed_to}
      }
    end
  end

  defp needed(holds), do: holds |> Enum.map(& &1.installers) |> Enum.sum()

  defp references(board),
    do:
      for(
        order <- board,
        order.order_reference,
        into: %{},
        do: {order.order_id, order.order_reference}
      )

  @doc """
  For each of `weeks` weeks from the week of `from`, and each qualification set the board's
  orders need (and each single qualification of them): capacity, what confirmed windows hold,
  what orders not yet confirmed would take, capacity by region, and capacity if every
  qualification held were renewed. All in crew-days.
  """
  @spec crew_capacity([installer()], [map()], Date.t(), pos_integer()) :: [map()]
  def crew_capacity(installers, board, from, weeks) do
    sets = qualification_sets(board)

    for week <- week_starts(from, weeks), set <- sets do
      days = working_days(week, Date.add(week, 6))

      %{
        week_of: week,
        qualifications: set,
        working_days: length(days),
        capacity:
          crew_days(
            installers,
            days,
            &(Crew.qualified_through?(&1, set, &2) and available_on?(&1, &2))
          ),
        capacity_if_renewed:
          crew_days(installers, days, &(Crew.holds?(&1, set) and available_on?(&1, &2))),
        capacity_by_region: by_region(installers, set, days),
        held: held(board, set, days),
        soft: soft_days(board, set, days)
      }
    end
  end

  @doc """
  For each week that `from`..`to` touches: the hours booked, the soft hours (orders with no crew
  for their window yet), the roster's hours, and the two shares of them.
  """
  @spec utilisation_by_week([installer()], [map()], Date.t(), Date.t()) :: [map()]
  def utilisation_by_week(installers, board, from, to) do
    soft = soft_minutes(board)

    for week <- week_starts(from, div(Date.diff(monday(to), monday(from)), 7) + 1) do
      days = working_days(week, Date.add(week, 6))
      roster = minutes_of(installers, days, &if(available_on?(&1, &2), do: @day_minutes, else: 0))
      booked = minutes_of(installers, days, &booked_minutes/2)
      soft_minutes = Enum.sum(for day <- days, do: Map.get(soft, day, 0))

      %{
        week_of: week,
        working_days: length(days),
        roster_hours: hours(roster),
        booked_hours: hours(booked),
        soft_hours: hours(soft_minutes),
        booked_share: share(booked, roster),
        soft_share: share(soft_minutes, roster)
      }
    end
  end

  @doc "The working days of `from`..`to`, as `installation_calendar` counts them."
  @spec working_days(Date.t(), Date.t()) :: [Date.t()]
  def working_days(from, to),
    do: from |> Date.range(to) |> Enum.filter(&InstallationCalendar.working_day/1)

  @doc """
  The minutes of `share` on each of `days`: 8 hours a day from the first, the last day taking
  what is left and the rest 0; spread evenly when 8 hours a day are too few.
  """
  @spec day_minutes(non_neg_integer(), [Date.t()]) :: [{Date.t(), non_neg_integer()}]
  def day_minutes(_share, []), do: []

  def day_minutes(share, days) when share > @day_minutes * length(days) do
    count = length(days)
    base = div(share, count)
    extra = rem(share, count)

    days
    |> Enum.with_index()
    |> Enum.map(fn {day, index} -> {day, base + if(index < extra, do: 1, else: 0)} end)
  end

  def day_minutes(share, days) do
    {minutes, _left} =
      Enum.map_reduce(days, share, fn day, left ->
        worked = min(left, @day_minutes)
        {{day, worked}, left - worked}
      end)

    minutes
  end

  # Each crew member's share of each booked order: the order's minutes over the members booked
  # for the same window.
  defp shares(board) do
    for order <- board,
        {window, members} <- Enum.group_by(order.crew, &{&1.window_from, &1.window_to}),
        member <- members do
      {from, to} = window
      share = div(order.install_minutes, length(members))

      {member.installer_id,
       %{
         order_id: order.order_id,
         from: from,
         to: to,
         days: day_minutes(share, working_days(from, to))
       }}
    end
    |> Enum.group_by(fn {installer_id, _share} -> installer_id end, fn {_id, share} -> share end)
  end

  defp load_day(installer, references, day) do
    {order_id, minutes} = Map.get(installer.minutes, day, booking_on(installer, day))

    %{
      day: day,
      state: load_state(installer, day, order_id, minutes),
      hours: hours(minutes),
      order_id: order_id,
      order_reference: references[order_id]
    }
  end

  defp load_state(installer, day, order_id, minutes) do
    cond do
      not InstallationCalendar.working_day(day) ->
        :bank_holiday

      not available_on?(installer, day) ->
        :unavailable

      order_id != nil and minutes > 0 ->
        :booked

      order_id != nil ->
        :held

      not Enum.any?(installer.qualifications, fn {_code, until} ->
        Date.compare(until, day) != :lt
      end) ->
        :unbookable

      true ->
        :free
    end
  end

  # A booked window's day that holds no minutes, a weekend or a bank holiday.
  defp booking_on(installer, day) do
    case Enum.find(installer.bookings, fn {_order, range} -> within?(day, range) end) do
      {order_id, _range} -> {order_id, 0}
      nil -> {nil, 0}
    end
  end

  defp availability(installer, required, day) do
    cond do
      not Crew.holds?(installer, required) -> :missing_qualification
      not Crew.qualified_through?(installer, required, day) -> :qualification_expired
      not available_on?(installer, day) -> :unavailable
      elem(booking_on(installer, day), 0) != nil -> :booked
      true -> :free
    end
  end

  defp blocked(installer, reason, references, day) do
    {order_id, _minutes} = booking_on(installer, day)

    %{
      installer_id: installer.installer_id,
      name: installer.name,
      region: installer.region,
      reason: reason,
      order_id: if(reason == :booked, do: order_id),
      order_reference: if(reason == :booked, do: references[order_id])
    }
  end

  defp crew_days(installers, days, able?) do
    Enum.sum(for day <- days, do: div(Enum.count(installers, &able?.(&1, day)), @crew_size))
  end

  defp by_region(installers, set, days) do
    installers
    |> Enum.group_by(& &1.region)
    |> Map.new(fn {region, members} ->
      {region,
       crew_days(members, days, &(Crew.qualified_through?(&1, set, &2) and available_on?(&1, &2)))}
    end)
  end

  defp held(board, set, days) do
    for order <- board,
        Enum.sort(order.required_qualifications) == set,
        order.status in @confirmed do
      Enum.count(days, &within?(&1, {order.confirmed_from, order.confirmed_to}))
    end
    |> Enum.sum()
  end

  defp soft_days(board, set, days) do
    for order <- board,
        Enum.sort(order.required_qualifications) == set,
        order.status in [:received, :window_proposed] do
      order |> soft_placement() |> Enum.count(fn {day, _minutes} -> day in days end)
    end
    |> Enum.sum()
  end

  # The minutes of every order with no crew for its window yet, by day.
  defp soft_minutes(board) do
    for order <- board,
        order.status != :installed,
        not order.crew_assigned,
        {day, minutes} <- soft_placement(order),
        reduce: %{} do
      acc -> Map.update(acc, day, minutes, &(&1 + minutes))
    end
  end

  # As a crew of two would work it, 16 crew hours a working day, from where it would start.
  defp soft_placement(order) do
    start = order.confirmed_from || order.proposed_from || order.requested_from
    day_minutes = @day_minutes * @crew_size
    count = max(div(order.install_minutes + day_minutes - 1, day_minutes), 1)

    days =
      start
      |> Stream.iterate(&Date.add(&1, 1))
      |> Stream.filter(&InstallationCalendar.working_day/1)
      |> Enum.take(count)

    {placed, _left} =
      Enum.map_reduce(days, order.install_minutes, fn day, left ->
        {{day, min(left, day_minutes)}, left - min(left, day_minutes)}
      end)

    placed
  end

  defp qualification_sets(board) do
    sets = board |> Enum.map(&Enum.sort(&1.required_qualifications)) |> Enum.reject(&(&1 == []))
    singles = for set <- sets, code <- set, do: [code]
    (sets ++ singles) |> Enum.uniq() |> Enum.sort_by(&{length(&1), &1})
  end

  defp minutes_of(installers, days, minutes) do
    Enum.sum(for installer <- installers, day <- days, do: minutes.(installer, day))
  end

  defp booked_minutes(installer, day) do
    if available_on?(installer, day),
      do: installer.minutes |> Map.get(day, {nil, 0}) |> elem(1),
      else: 0
  end

  defp available_on?(installer, day), do: not Enum.any?(installer.unavailable, &within?(day, &1))

  defp within?(day, {from, to}),
    do: Date.compare(day, from) != :lt and Date.compare(day, to) != :gt

  defp weekdays(from, to), do: from |> Date.range(to) |> Enum.filter(&(Date.day_of_week(&1) <= 5))

  defp week_starts(from, weeks),
    do: for(week <- 0..(weeks - 1)//1, do: Date.add(monday(from), 7 * week))

  defp monday(day), do: Date.add(day, 1 - Date.day_of_week(day))

  defp hours(minutes), do: Float.round(minutes / 60, 1)
  defp share(_part, 0), do: nil
  # Four places, so a page that shows a whole percentage rounds once: 0.7147 is 71 %, not 72.
  defp share(part, whole), do: Float.round(part / whole, 4)
end
