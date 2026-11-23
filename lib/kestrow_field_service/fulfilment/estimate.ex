defmodule KestrowFieldService.Fulfilment.Estimate do
  @moduledoc """
  The earliest window a qualified crew could start, as `estimate_installation_window` states it:
  the first working day, on or after both today plus the parts' lead days and the requested
  date, on which two installers of the postcode's region, each holding every required
  qualification valid through the job, are free for the job's working days. The job's last day
  is its end. It is an estimate, never a commitment: nothing is booked.

  It looks a year ahead; past that, it has no start to give.
  """

  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar
  alias KestrowFieldService.Fulfilment.{Crew, Regions}

  @crew_size 2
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

  @type answer :: %{
          earliest_start: Date.t() | nil,
          estimated_end: Date.t() | nil,
          limited_by: :parts | :crew,
          qualified_installers: non_neg_integer()
        }

  @doc """
  The estimate for `request` on `today`, from `installers`. A qualification code nobody knows
  (`:unknown`) is one nobody holds, so no crew qualifies.
  """
  @spec estimate([installer()], request(), Date.t()) :: answer()
  def estimate(installers, request, today) do
    pool = in_region(installers, Regions.of_postcode(request.postcode))
    days = InstallationCalendar.crew_days(request.install_hours)
    bound = later(Date.add(today, request.parts_lead_days), request.requested_from)
    first = next_working_day(bound)
    required = request.required_qualifications

    case find_start(pool, required, first, days) do
      {:ok, start, finish} ->
        %{
          earliest_start: start,
          estimated_end: finish,
          limited_by: if(start == first, do: :parts, else: :crew),
          qualified_installers: count_qualified(pool, required, finish)
        }

      :none ->
        %{
          earliest_start: nil,
          estimated_end: nil,
          limited_by: :crew,
          qualified_installers: count_qualified(pool, required, last_day(first, days))
        }
    end
  end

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

  defp find_start(pool, required, first, days) do
    first
    |> Stream.iterate(&next_working_day(Date.add(&1, 1)))
    |> Stream.take_while(&(Date.diff(&1, first) <= @horizon_days))
    |> Enum.find_value(:none, fn start ->
      finish = last_day(start, days)
      if crew_free?(pool, required, start, finish), do: {:ok, start, finish}
    end)
  end

  defp crew_free?(pool, required, start, finish) do
    pool
    |> Enum.filter(
      &(Crew.qualified_through?(&1, required, finish) and Crew.free?(&1, start, finish))
    )
    |> length() >= @crew_size
  end

  defp count_qualified(pool, required, day),
    do: Enum.count(pool, &Crew.qualified_through?(&1, required, day))

  # The job's last day: the last of `days` working days from `start`, a working day itself.
  defp last_day(start, 1), do: start
  defp last_day(start, days), do: last_day(next_working_day(Date.add(start, 1)), days - 1)

  defp next_working_day(day) do
    if InstallationCalendar.working_day(day),
      do: day,
      else: next_working_day(Date.add(day, 1))
  end

  defp later(a, b), do: if(Date.compare(a, b) == :lt, do: b, else: a)
end
