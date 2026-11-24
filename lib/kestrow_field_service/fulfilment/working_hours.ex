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
