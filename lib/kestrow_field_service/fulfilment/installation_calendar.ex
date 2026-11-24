defmodule KestrowFieldService.Fulfilment.InstallationCalendar do
  @moduledoc """
  The working days of an installation, as `Orders`' domain service `installation_calendar`
  declares them. Its callers go through
  `KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar`, which holds the
  arguments and results to their types.

  The bank holidays are England and Wales's, by the rules that set them: New Year's Day, Good
  Friday and Easter Monday from Easter's date, the first and last Mondays of May and the last of
  August, Christmas and Boxing Day, each moved to the next weekday when it falls on a weekend. So
  every year has its own, with no list to extend. One-off days a proclamation adds, such as a
  coronation, are not among them.
  """

  use KestrowFieldService.Contracts.Orders, domain_service: :installation_calendar

  # Two installers, eight hours each.
  @crew_hours_a_day 16

  @impl true
  def crew_days(install_hours) when install_hours <= 0, do: 1
  def crew_days(install_hours), do: div(install_hours + @crew_hours_a_day - 1, @crew_hours_a_day)

  @impl true
  def working_day(day), do: Date.day_of_week(day) <= 5 and day not in bank_holidays(day.year)

  @doc "England and Wales's bank holidays in `year`, as their rules set them."
  @spec bank_holidays(integer()) :: [Date.t()]
  def bank_holidays(year) do
    easter = easter(year)

    [
      next_weekday(Date.new!(year, 1, 1)),
      Date.add(easter, -2),
      Date.add(easter, 1),
      first_monday(year, 5),
      last_monday(year, 5),
      last_monday(year, 8)
    ] ++ christmas(year)
  end

  # Christmas and Boxing Day, each on the next weekday the other has not taken.
  defp christmas(year) do
    case Date.day_of_week(Date.new!(year, 12, 25)) do
      5 -> [Date.new!(year, 12, 25), Date.new!(year, 12, 28)]
      6 -> [Date.new!(year, 12, 27), Date.new!(year, 12, 28)]
      7 -> [Date.new!(year, 12, 26), Date.new!(year, 12, 27)]
      _weekday -> [Date.new!(year, 12, 25), Date.new!(year, 12, 26)]
    end
  end

  defp next_weekday(day) do
    case Date.day_of_week(day) do
      6 -> Date.add(day, 2)
      7 -> Date.add(day, 1)
      _weekday -> day
    end
  end

  defp first_monday(year, month) do
    first = Date.new!(year, month, 1)
    Date.add(first, rem(8 - Date.day_of_week(first), 7))
  end

  defp last_monday(year, month) do
    last = Date.end_of_month(Date.new!(year, month, 1))
    Date.add(last, -rem(Date.day_of_week(last) - 1, 7))
  end

  # Easter Sunday in the Gregorian calendar (the anonymous algorithm, Meeus/Jones/Butcher).
  defp easter(year) do
    a = rem(year, 19)
    b = div(year, 100)
    c = rem(year, 100)
    d = div(b, 4)
    e = rem(b, 4)
    f = div(b + 8, 25)
    g = div(b - f + 1, 3)
    h = rem(19 * a + b - d - g + 15, 30)
    i = div(c, 4)
    k = rem(c, 4)
    l = rem(32 + 2 * e + 2 * i - h - k, 7)
    m = div(a + 11 * h + 22 * l, 451)
    month = div(h + l - 7 * m + 114, 31)
    day = rem(h + l - 7 * m + 114, 31) + 1
    Date.new!(year, month, day)
  end
end
