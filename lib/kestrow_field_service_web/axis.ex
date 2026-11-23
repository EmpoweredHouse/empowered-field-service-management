defmodule KestrowFieldServiceWeb.Axis do
  @moduledoc """
  The time axis the design's charts draw on: one column per weekday (a bank holiday keeps its
  column, hatched), a fixed width a day, weekends left out. A date falls in the column of the
  first weekday on or after it.
  """

  @doc "The weekdays of `weeks` weeks from the Monday of `monday`'s week."
  @spec weekdays(Date.t(), pos_integer()) :: [Date.t()]
  def weekdays(%Date{} = day, weeks) do
    monday = Date.add(day, 1 - Date.day_of_week(day))

    for week <- 0..(weeks - 1), offset <- 0..4, do: Date.add(monday, week * 7 + offset)
  end

  @doc "The weekdays of `from`..`to`."
  @spec weekdays_between(Date.t(), Date.t()) :: [Date.t()]
  def weekdays_between(from, to),
    do: from |> Date.range(to) |> Enum.filter(&(Date.day_of_week(&1) <= 5))

  @doc "The column of `date`: the first weekday on or after it, or one past the last."
  @spec index([Date.t()], Date.t()) :: non_neg_integer()
  def index(days, %Date{} = date) do
    Enum.find_index(days, &(Date.compare(&1, date) != :lt)) || length(days)
  end

  @doc "The left edge of `date`'s column, at `width` a day."
  @spec x([Date.t()], Date.t(), number()) :: number()
  def x(days, date, width), do: index(days, date) * width

  @doc "A bar from `from` to `to`, both included, at `width` a day: `{left, width}`, 2 px short."
  @spec span([Date.t()], Date.t(), Date.t(), number()) :: {number(), number()}
  def span(days, from, to, width) do
    left = index(days, from)
    {left * width, (index(days, to) + 1 - left) * width - 2}
  end

  @doc "Whether `date` falls on the axis."
  @spec on?([Date.t()], Date.t()) :: boolean()
  def on?([first | _] = days, date),
    do: Date.compare(date, first) != :lt and Date.compare(date, List.last(days)) != :gt

  def on?([], _date), do: false
end
