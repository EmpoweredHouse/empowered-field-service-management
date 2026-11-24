defmodule KestrowFieldService.Fulfilment.WorkingHours do
  @moduledoc """
  Fulfilment's working hours: 09:00 to 17:00 in London on each working day `installation_calendar`
  counts, Monday to Friday but England's bank holidays. The answer to an order handed over is due
  four of them after it arrives (`answer_due/1`), so one handed over at 15:00 is due at 11:00 the
  next working day, and one handed over outside them counts from the next opening.

  The engine's promise counts a fixed time, so `answer_clock` keeps this one: it records
  `answer_overdue` at the due time, and `KestrowFieldService.Planning` judges the promise by it.
  """

  alias KestrowFieldService.Clock
  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar

  @opens ~T[09:00:00]
  @closes ~T[17:00:00]
  @answer_seconds 4 * 3600

  @doc "When the answer to an order handed over at `received_at` is due: four working hours on."
  @spec answer_due(DateTime.t()) :: DateTime.t()
  def answer_due(%DateTime{} = received_at), do: add(received_at, @answer_seconds)

  @doc """
  The moment `seconds` of working time after `at`, counted from `at` if it falls in working hours
  and from the next opening if not; in UTC, to the second.
  """
  @spec add(DateTime.t(), non_neg_integer()) :: DateTime.t()
  def add(%DateTime{} = at, seconds) when seconds >= 0 do
    at
    |> DateTime.truncate(:second)
    |> DateTime.shift_zone!(Clock.zone())
    |> DateTime.to_naive()
    |> open_from()
    |> spend(seconds)
    |> DateTime.from_naive!(Clock.zone())
    |> DateTime.shift_zone!("Etc/UTC")
  end

  @doc """
  The working hours within `from`..`to`, each `{start, stop}` in UTC, in order: a countdown to a due
  time runs in them, and stops outside them.
  """
  @spec periods(DateTime.t(), DateTime.t()) :: [{DateTime.t(), DateTime.t()}]
  def periods(%DateTime{} = from, %DateTime{} = to) do
    if DateTime.compare(to, from) == :gt do
      for day <- Date.range(Clock.date_of(from), Clock.date_of(to)),
          working?(day),
          start = Enum.max([utc(day, @opens), from], DateTime),
          stop = Enum.min([utc(day, @closes), to], DateTime),
          DateTime.compare(stop, start) == :gt,
          do: {start, stop}
    else
      []
    end
  end

  @doc "The seconds of working time within `from`..`to`: none when `to` is not after `from`."
  @spec seconds(DateTime.t(), DateTime.t()) :: non_neg_integer()
  def seconds(%DateTime{} = from, %DateTime{} = to),
    do:
      from
      |> periods(to)
      |> Enum.map(fn {start, stop} -> DateTime.diff(stop, start) end)
      |> Enum.sum()

  defp utc(day, time),
    do: day |> DateTime.new!(time, Clock.zone()) |> DateTime.shift_zone!("Etc/UTC")

  # `local` if the office is open then, else the next opening.
  defp open_from(local) do
    day = NaiveDateTime.to_date(local)
    time = NaiveDateTime.to_time(local)

    cond do
      not working?(day) -> opening(next_working(day))
      Time.compare(time, @closes) != :lt -> opening(next_working(Date.add(day, 1)))
      Time.compare(time, @opens) == :lt -> opening(day)
      true -> local
    end
  end

  # From `local`, an open moment, the moment `seconds` of working time later: the rest of the day
  # first, then each next working day from its opening.
  defp spend(local, seconds) do
    day = NaiveDateTime.to_date(local)
    left = NaiveDateTime.diff(NaiveDateTime.new!(day, @closes), local)

    if seconds <= left,
      do: NaiveDateTime.add(local, seconds),
      else: spend(opening(next_working(Date.add(day, 1))), seconds - left)
  end

  defp opening(day), do: NaiveDateTime.new!(day, @opens)

  defp next_working(day), do: if(working?(day), do: day, else: next_working(Date.add(day, 1)))

  defp working?(day), do: InstallationCalendar.working_day(day)
end
