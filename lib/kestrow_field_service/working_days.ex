defmodule KestrowFieldService.WorkingDays do
  @moduledoc """
  The working days the pages count with, as `installation_calendar` counts them: Monday to
  Friday, except England's bank holidays; the crew-days a job takes, at 16 crew hours a
  working day for a crew of two; and when the answer to an order is due, four working hours after
  its handover.
  """

  alias KestrowFieldService.Fulfilment.{InstallationCalendar, Plan, WorkingHours}

  @doc "Whether `day` is a working day."
  @spec working_day?(Date.t()) :: boolean()
  def working_day?(%Date{} = day), do: InstallationCalendar.working_day(day)

  @doc "The working days of `from`..`to`, both included."
  @spec between(Date.t(), Date.t()) :: [Date.t()]
  def between(%Date{} = from, %Date{} = to) do
    if Date.compare(from, to) == :gt, do: [], else: Plan.working_days(from, to)
  end

  @doc "`day` if it is a working day, else the next one."
  @spec next(Date.t()) :: Date.t()
  def next(%Date{} = day), do: if(working_day?(day), do: day, else: next(Date.add(day, 1)))

  @doc "The last working day before `day`."
  @spec previous(Date.t()) :: Date.t()
  def previous(%Date{} = day) do
    before = Date.add(day, -1)
    if working_day?(before), do: before, else: previous(before)
  end

  @doc "The working day `n` working days after `day`, a working day."
  @spec add(Date.t(), non_neg_integer()) :: Date.t()
  def add(%Date{} = day, 0), do: day
  def add(%Date{} = day, n) when n > 0, do: add(next(Date.add(day, 1)), n - 1)

  @doc "The working days a job of `minutes` crew minutes takes a crew of two."
  @spec crew_days(non_neg_integer()) :: pos_integer()
  def crew_days(minutes), do: InstallationCalendar.crew_days(div(minutes + 59, 60))

  @doc """
  When the answer to an order handed over at `received_at` is due: four working hours on, 09:00 to
  17:00 in London on working days, from the next opening if it came outside them.
  """
  @spec answer_due(DateTime.t()) :: DateTime.t()
  defdelegate answer_due(received_at), to: WorkingHours

  @doc "The working hours within `from`..`to`, each `{start, stop}` in UTC, in order."
  @spec working_periods(DateTime.t(), DateTime.t()) :: [{DateTime.t(), DateTime.t()}]
  defdelegate working_periods(from, to), to: WorkingHours, as: :periods

  @doc "The seconds of working time within `from`..`to`, none when `to` is not after `from`."
  @spec working_seconds(DateTime.t(), DateTime.t()) :: non_neg_integer()
  defdelegate working_seconds(from, to), to: WorkingHours, as: :seconds

  @doc "Whether `day` is a weekday that is no working day: a bank holiday."
  @spec bank_holiday?(Date.t()) :: boolean()
  def bank_holiday?(%Date{} = day), do: Date.day_of_week(day) <= 5 and not working_day?(day)
end
