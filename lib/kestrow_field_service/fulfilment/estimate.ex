defmodule KestrowFieldService.Fulfilment.Estimate do
  @moduledoc """
  The earliest window a qualified crew could start, as `estimate_installation_window` states it:
  the first working day, on or after both today plus the parts' lead days and the requested
  date, on which a crew of the postcode's region, each holding every required
  qualification valid through the job, are free for the job's working days. The job's last day
  is its end. It is an estimate, never a commitment: nothing is booked.

  A confirmed window with no crew of two yet holds the installers it still needs, of its region
  and needing the same qualifications, on its working days: on each day of the job, the free
  qualified installers must leave that many over the two. The planner has promised those days, so
  the estimate never offers them; the capacity view counts such a window as held for the same
  reason.

  A job two installers would take longer than a window allows (14 days, ten working days in
  them) is planned for the smallest crew of three or four, 8 hours a day each, whose working days
  fit one (`crew_size`). When none does, or the region has too few qualified installers for the
  smallest that does, there is no start, and the size limits it (`limited_by: :size`).

  It looks 366 days ahead of the first possible start; past that it has no start to give. Parts
  already in, a negative lead time, count from today. A day off or a booking keeps an installer from the job only on one of its working days,
  as it keeps them off a crew (`KestrowFieldService.Fulfilment.Crew`).
  """

  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar
  alias KestrowFieldService.Fulfilment.{Crew, Regions}

  @crew_size 2
  # A crew grows to four when two would take longer than a window allows: 14 days, and at most
  # ten working days in them.
  @crew_sizes 2..4
  @longest_window 14
  @most_days 10
  @horizon_days 366

  @type installer :: %{
          required(:region) => atom(),
          required(:qualifications) => %{atom() => Date.t()},
          required(:unavailable) => [Crew.range()],
          required(:bookings) => %{String.t() => Crew.range()},
          optional(atom()) => term()
        }

  @type request :: %{
          required_qualifications: [atom() | :unknown],
          install_hours: integer(),
          parts_lead_days: integer(),
          requested_from: Date.t(),
          postcode: String.t()
        }

  @type hold :: %{
          region: atom() | nil,
          required: [atom()],
          from: Date.t(),
          to: Date.t(),
          missing: pos_integer()
        }

  @type answer :: %{
          earliest_start: Date.t() | nil,
          estimated_end: Date.t() | nil,
          limited_by: :parts | :crew | :size,
          qualified_installers: non_neg_integer(),
          crew_size: 2..4 | nil
        }

  @doc """
  The estimate for `request` on `today`, from `installers` and the days confirmed windows with no
  crew yet `holds`. A qualification code nobody knows (`:unknown`) is one nobody holds, so no crew
  qualifies.
  """
  @spec estimate([installer()], request(), Date.t(), [hold()]) :: answer()
  def estimate(installers, request, today, holds \\ []) do
    region = Regions.of_postcode(request.postcode)
    pool = in_region(installers, region)
    held = held_days(holds, region, request.required_qualifications)
    bound = later(Date.add(today, max(request.parts_lead_days, 0)), request.requested_from)
    first = next_working_day(bound)
    required = request.required_qualifications

    sizes =
      for size <- @crew_sizes, job_length(request.install_hours, size) <= @most_days, do: size

    case first_crew(pool, required, held, first, request.install_hours, sizes) do
      {:ok, size, job} ->
        start = List.first(job)
        finish = List.last(job)

        %{
          earliest_start: start,
          estimated_end: finish,
          limited_by: if(start == first, do: :parts, else: :crew),
          qualified_installers: count_qualified(pool, required, finish),
          crew_size: size
        }

      :none ->
        days = job_length(request.install_hours, List.first(sizes, @crew_size))
        qualified = count_qualified(pool, required, last_considered(first, days))

        %{
          earliest_start: nil,
          estimated_end: nil,
          limited_by: limit(sizes, qualified),
          qualified_installers: qualified,
          crew_size: nil
        }
    end
  end

  # No start: the size limits it when no crew fits a window, or the region has too few qualified
  # installers for the larger crew the job needs; otherwise the crew does.
  defp limit([], _qualified), do: :size
  defp limit([size | _], qualified) when size > @crew_size and qualified < size, do: :size
  defp limit(_sizes, _qualified), do: :crew

  # The smallest crew, of the sizes whose job fits a window, that a start is found for.
  defp first_crew(pool, required, held, first, hours, sizes) do
    Enum.find_value(sizes, :none, fn size ->
      case find_start(pool, required, held, first, job_length(hours, size), size) do
        {:ok, job} -> {:ok, size, job}
        :none -> nil
      end
    end)
  end

  # Working days a crew of `size` takes, each working 8 hours a day: at least one. For two, this
  # is `installation_calendar`'s `crew_days`.
  defp job_length(hours, @crew_size), do: InstallationCalendar.crew_days(hours)
  defp job_length(hours, _size) when hours <= 0, do: 1
  defp job_length(hours, size), do: div(hours + 8 * size - 1, 8 * size)

  @doc """
  Each code of a comma-separated list, as a qualification, or `:unknown` for a code that is not
  one.
  """
  @spec qualification_codes(String.t(), [atom()]) :: [atom() | :unknown]
  def qualification_codes(text, known) do
    text
    |> String.split(",", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(fn code -> Enum.find(known, :unknown, &(Atom.to_string(&1) == code)) end)
    |> Enum.uniq()
  end

  defp in_region(installers, nil), do: installers
  defp in_region(installers, region), do: Enum.filter(installers, &(&1.region == region))

  # A start whose job spans a window of at most 14 days, with a crew of `size` free for it.
  defp find_start(pool, required, held, first, days, size) do
    first
    |> Stream.iterate(&next_working_day(Date.add(&1, 1)))
    |> Stream.take_while(&(Date.diff(&1, first) <= @horizon_days))
    |> Enum.find_value(:none, fn start ->
      job = job_days(start, days)
      if fits_a_window?(job) and crew_free?(pool, required, held, job, size), do: {:ok, job}
    end)
  end

  defp fits_a_window?(job), do: Date.diff(List.last(job), List.first(job)) + 1 <= @longest_window

  # `size` qualified installers free on every day of the job, and on each day enough others free
  # for the installers the promised windows still need.
  defp crew_free?(pool, required, held, job, size) do
    start = List.first(job)
    finish = List.last(job)
    qualified = Enum.filter(pool, &Crew.qualified_through?(&1, required, finish))

    Enum.count(qualified, &Crew.free?(&1, start, finish)) >= size and
      Enum.all?(job, fn day ->
        Enum.count(qualified, &Crew.free?(&1, day, day)) >= size + Map.get(held, day, 0)
      end)
  end

  # The installers promised windows still need, by working day: those of the job's region (every
  # region's when the postcode is in none) that need exactly the job's qualifications, as the
  # capacity view counts what a window holds.
  defp held_days(holds, region, required) do
    wanted = MapSet.new(required)

    for hold <- holds,
        region == nil or hold.region == region,
        MapSet.new(hold.required) == wanted,
        day <- Date.range(hold.from, hold.to),
        InstallationCalendar.working_day(day),
        reduce: %{} do
      held -> Map.update(held, day, hold.missing, &(&1 + hold.missing))
    end
  end

  defp count_qualified(pool, required, day),
    do: Enum.count(pool, &Crew.qualified_through?(&1, required, day))

  # The job's working days, `days` of them from `start`, itself a working day.
  defp job_days(start, 1), do: [start]

  defp job_days(start, days),
    do: [start | job_days(next_working_day(Date.add(start, 1)), days - 1)]

  # The day qualifications are counted through when no start was found: the last day of a job
  # from the first possible start, at most the horizon's end, so a longer job never counts more.
  defp last_considered(first, days) when days > @horizon_days, do: Date.add(first, @horizon_days)

  defp last_considered(first, days),
    do: earlier(List.last(job_days(first, days)), Date.add(first, @horizon_days))

  defp next_working_day(day) do
    if InstallationCalendar.working_day(day),
      do: day,
      else: next_working_day(Date.add(day, 1))
  end

  defp later(a, b), do: if(Date.compare(a, b) == :lt, do: b, else: a)
  defp earlier(a, b), do: if(Date.compare(a, b) == :gt, do: b, else: a)
end
