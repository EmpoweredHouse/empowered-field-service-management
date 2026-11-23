defmodule KestrowFieldServiceWeb.Format do
  @moduledoc """
  How the pages write dates, times, windows and durations, as the design writes them: "Wed 25 Nov",
  "Mon 18 – Mon 25 Jan", "18–25 Jan", "10:14", "1 h 27 m". A time is shown in the UK's own time,
  Greenwich Mean Time or British Summer Time, from the UTC the log keeps.
  """

  @days ~w(Mon Tue Wed Thu Fri Sat Sun)
  @months ~w(Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec)
  @letters ~w(M T W T F S S)

  @doc "The UK's local time of a UTC time: an hour ahead from March's last Sunday to October's."
  @spec local(DateTime.t()) :: NaiveDateTime.t()
  def local(%DateTime{} = at) do
    naive = DateTime.to_naive(DateTime.shift_zone!(at, "Etc/UTC"))
    if summer?(naive), do: NaiveDateTime.add(naive, 3600), else: naive
  end

  @doc "The UK's local day of a UTC time."
  @spec local_day(DateTime.t()) :: Date.t()
  def local_day(at), do: NaiveDateTime.to_date(local(at))

  @doc "Wed 25 Nov"
  @spec day(Date.t() | nil) :: String.t()
  def day(nil), do: ""
  def day(%Date{} = date), do: "#{weekday(date)} #{date.day} #{month(date)}"

  @doc "Wed 25 Nov 2026"
  @spec day_year(Date.t()) :: String.t()
  def day_year(%Date{} = date), do: "#{day(date)} #{date.year}"

  @doc "25 Nov"
  @spec day_month(Date.t()) :: String.t()
  def day_month(%Date{} = date), do: "#{date.day} #{month(date)}"

  @doc "Wed"
  @spec weekday(Date.t()) :: String.t()
  def weekday(%Date{} = date), do: Enum.at(@days, Date.day_of_week(date) - 1)

  @doc "W, the weekday's letter"
  @spec weekday_letter(Date.t()) :: String.t()
  def weekday_letter(%Date{} = date), do: Enum.at(@letters, Date.day_of_week(date) - 1)

  @doc "Nov"
  @spec month(Date.t()) :: String.t()
  def month(%Date{} = date), do: Enum.at(@months, date.month - 1)

  @doc "Mon 18 – Mon 25 Jan; Mon 30 Nov – Fri 4 Dec; with the year after the last day when asked."
  @spec range(Date.t(), Date.t(), keyword()) :: String.t()
  def range(from, to, opts \\ [])

  def range(%Date{} = from, %Date{} = to, opts) do
    year = if opts[:year], do: " #{to.year}", else: ""

    cond do
      from == to ->
        day(from) <> year

      from.month == to.month and from.year == to.year ->
        "#{weekday(from)} #{from.day} – #{day(to)}#{year}"

      true ->
        "#{day(from)} – #{day(to)}#{year}"
    end
  end

  @doc "18–25 Jan; 30 Nov–4 Dec; 7 Dec when one day"
  @spec short_range(Date.t(), Date.t()) :: String.t()
  def short_range(%Date{} = from, %Date{} = to) do
    cond do
      from == to -> day_month(from)
      from.month == to.month and from.year == to.year -> "#{from.day}–#{to.day} #{month(to)}"
      true -> "#{day_month(from)}–#{day_month(to)}"
    end
  end

  @doc "10:14, in the UK's time"
  @spec clock(DateTime.t() | nil) :: String.t()
  def clock(nil), do: ""

  def clock(%DateTime{} = at) do
    local = local(at)
    "#{pad(local.hour)}:#{pad(local.minute)}"
  end

  @doc "Wed 25 Nov 2026 · 10:14"
  @spec now(DateTime.t()) :: String.t()
  def now(%DateTime{} = at), do: "#{day_year(local_day(at))} · #{clock(at)}"

  @doc "Mon 2 Nov, 11:05 (or with another separator)"
  @spec stamp(DateTime.t() | nil, String.t()) :: String.t()
  def stamp(at, separator \\ ", ")
  def stamp(nil, _separator), do: ""
  def stamp(%DateTime{} = at, separator), do: day(local_day(at)) <> separator <> clock(at)

  @doc "2 h 15 m; 2 min under an hour; 0 min"
  @spec duration(integer()) :: String.t()
  def duration(seconds) when seconds < 3600, do: "#{max(div(seconds, 60), 0)} min"

  def duration(seconds) do
    minutes = div(seconds, 60)
    "#{div(minutes, 60)} h #{pad(rem(minutes, 60))} m"
  end

  @doc "1 h 27 m between two times; minutes alone under an hour"
  @spec between(DateTime.t(), DateTime.t()) :: String.t()
  def between(%DateTime{} = from, %DateTime{} = to), do: duration(DateTime.diff(to, from))

  @doc "3:59:59, hours not padded, for a countdown"
  @spec countdown(integer()) :: String.t()
  def countdown(seconds) do
    left = max(seconds, 0)
    "#{div(left, 3600)}:#{pad(div(rem(left, 3600), 60))}:#{pad(rem(left, 60))}"
  end

  @doc "A number of hours without a needless decimal: 8, 8.6, 5.5"
  @spec hours(number()) :: String.t()
  def hours(value) when is_integer(value), do: Integer.to_string(value)

  def hours(value) when is_float(value) do
    rounded = Float.round(value, 1)

    if rounded == trunc(rounded),
      do: Integer.to_string(trunc(rounded)),
      else: Float.to_string(rounded)
  end

  def hours(%Decimal{} = value), do: hours(Decimal.to_float(value))

  @doc "A share as a whole percentage"
  @spec percent(number() | nil) :: String.t()
  def percent(nil), do: "–"
  def percent(share), do: "#{round(share)}%"

  @doc "1 day, 2 days"
  @spec plural(integer(), String.t(), String.t()) :: String.t()
  def plural(1, one, _many), do: "1 #{one}"
  def plural(n, _one, many), do: "#{n} #{many}"

  @doc "Dan, Joe and Tom; Dan and Joe"
  @spec and_list([String.t()]) :: String.t()
  def and_list([]), do: ""
  def and_list([one]), do: one
  def and_list(items), do: Enum.join(Enum.drop(items, -1), ", ") <> " and " <> List.last(items)

  @doc "A company's name as a sentence says it: Calder Vale Construction, without Ltd"
  @spec company(String.t()) :: String.t()
  def company(name), do: String.replace(name, ~r/\s+(Ltd|Limited|plc|LLP)\.?$/i, "")

  @doc "A person's first name"
  @spec first_name(String.t()) :: String.t()
  def first_name(name), do: name |> String.split(" ", parts: 2) |> hd()

  defp pad(n), do: n |> Integer.to_string() |> String.pad_leading(2, "0")

  # British Summer Time runs from 01:00 UTC on March's last Sunday to 01:00 UTC on October's.
  defp summer?(%NaiveDateTime{year: year} = at) do
    starts = NaiveDateTime.new!(last_sunday(year, 3), ~T[01:00:00])
    ends = NaiveDateTime.new!(last_sunday(year, 10), ~T[01:00:00])
    NaiveDateTime.compare(at, starts) != :lt and NaiveDateTime.compare(at, ends) == :lt
  end

  defp last_sunday(year, month) do
    last = Date.end_of_month(Date.new!(year, month, 1))
    Date.add(last, -rem(Date.day_of_week(last), 7))
  end
end
