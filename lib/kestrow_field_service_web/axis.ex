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

  @doc """
  A bar from `from` to `to` cut at the axis's edges: `{left, width}` as `span/4` gives, or nil
  when no day of it is on the axis.
  """
  @spec clip([Date.t()], Date.t(), Date.t(), number()) :: {number(), number()} | nil
  def clip([first | _] = days, %Date{} = from, %Date{} = to, width) do
    last = List.last(days)

    if Date.compare(to, first) == :lt or Date.compare(from, last) == :gt or
         Date.compare(from, to) == :gt,
       do: nil,
       else: span(days, Enum.max([from, first], Date), Enum.min([to, last], Date), width)
  end

  def clip([], _from, _to, _width), do: nil

  @doc """
  The Monday of the week a chart's `?from=` names, the first of its axis once moved off today,
  or nil when it names no date of the years the charts draw, 2000 to 2100: a year outside them
  has no bank holidays to hatch, and reads the whole board.
  """
  @spec monday(String.t() | nil) :: Date.t() | nil
  def monday(param) when is_binary(param) do
    case Date.from_iso8601(param) do
      {:ok, %Date{year: year} = date} when year in 2000..2100 ->
        Date.add(date, 1 - Date.day_of_week(date))

      _other ->
        nil
    end
  end

  def monday(_param), do: nil

  @doc "Whether `date` falls on the axis."
  @spec on?([Date.t()], Date.t()) :: boolean()
  def on?([first | _] = days, date),
    do: Date.compare(date, first) != :lt and Date.compare(date, List.last(days)) != :gt

  def on?([], _date), do: false
end
