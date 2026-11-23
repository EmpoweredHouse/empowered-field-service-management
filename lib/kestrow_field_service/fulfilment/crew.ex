defmodule KestrowFieldService.Fulfilment.Crew do
  @moduledoc """
  How an installer fits an order's crew for a window, from what they hold, when they cannot work
  and where they are booked. The crew's boundary decides with it, and the suggestions and the
  estimate read with it, so the three agree.

  An installer here is a map: `qualifications`, a code to the last day it is valid;
  `unavailable`, a list of `{from, to}`; and `bookings`, an order to its `{from, to}`. Days off
  and bookings count only on working days: leave over a weekend inside a window keeps nobody off
  its crew.
  """

  alias KestrowFieldService.Contracts.Orders.DomainServices.InstallationCalendar

  @type range :: {Date.t(), Date.t()}
  @type installer :: %{
          qualifications: %{atom() => Date.t()},
          unavailable: [range()],
          bookings: %{String.t() => range()}
        }
  @type fit ::
          :suitable
          | :on_the_crew
          | :missing_qualification
          | :qualification_expires
          | :unavailable
          | :booked

  @doc """
  How `installer` fits the crew of `order_id` for the window `from`..`to`, needing `required`:
  the first of these that holds, in this order. A conflict comes before `:on_the_crew`, so a
  crew member whose leave or certificate changed after the booking shows it.
  """
  @spec fit(installer(), [atom()], Date.t(), Date.t(), String.t()) :: fit()
  def fit(installer, required, from, to, order_id) do
    cond do
      missing(installer, required) != [] -> :missing_qualification
      not qualified_through?(installer, required, to) -> :qualification_expires
      unavailable?(installer, from, to) -> :unavailable
      booked?(installer, from, to, order_id) -> :booked
      Map.has_key?(installer.bookings, order_id) -> :on_the_crew
      true -> :suitable
    end
  end

  @doc "Whether `installer` holds every one of `required`, whatever its date."
  @spec holds?(installer(), [atom()]) :: boolean()
  def holds?(installer, required), do: missing(installer, required) == []

  @doc "Whether `installer` has no unavailable day on a working day of `from`..`to`."
  @spec available?(installer(), Date.t(), Date.t()) :: boolean()
  def available?(installer, from, to), do: not unavailable?(installer, from, to)

  @doc """
  The booking of another order than `order_id` that takes a working day of `from`..`to`, the
  earliest: `{order_id, {from, to}}`, or nil.
  """
  @spec conflict(installer(), Date.t(), Date.t(), String.t()) :: {String.t(), range()} | nil
  def conflict(installer, from, to, order_id) do
    installer.bookings
    |> Enum.filter(fn {booked_order, range} ->
      booked_order != order_id and overlap?(range, {from, to})
    end)
    |> Enum.min_by(
      fn {booked_order, {first, _last}} -> {Date.to_gregorian_days(first), booked_order} end,
      fn -> nil end
    )
  end

  @doc "Whether `installer` holds every one of `required`, each valid on `day` and before."
  @spec qualified_through?(installer(), [atom()], Date.t()) :: boolean()
  def qualified_through?(installer, required, day) do
    Enum.all?(required, fn code ->
      case Map.fetch(installer.qualifications, code) do
        {:ok, valid_until} -> Date.compare(valid_until, day) != :lt
        :error -> false
      end
    end)
  end

  @doc "Whether `installer` can work every working day of `from`..`to`: unavailable on none, booked on none."
  @spec free?(installer(), Date.t(), Date.t()) :: boolean()
  def free?(installer, from, to),
    do: not unavailable?(installer, from, to) and not booked?(installer, from, to, nil)

  @doc "The earliest day one of `required` that `installer` holds stops being valid, or nil."
  @spec first_expiry(installer(), [atom()]) :: Date.t() | nil
  def first_expiry(installer, required) do
    installer.qualifications
    |> Map.take(required)
    |> Map.values()
    |> Enum.min(Date, fn -> nil end)
  end

  @doc "Whether two ranges of days share a working day."
  @spec overlap?(range(), range()) :: boolean()
  def overlap?({a_from, a_to}, {b_from, b_to}) do
    first = latest(a_from, b_from)
    last = earliest(a_to, b_to)
    Date.compare(first, last) != :gt and working_day_by?(first, last)
  end

  # Whether a working day falls in `day`..`last`: at most a long weekend is stepped over.
  defp working_day_by?(day, last) do
    cond do
      Date.compare(day, last) == :gt -> false
      InstallationCalendar.working_day(day) -> true
      true -> working_day_by?(Date.add(day, 1), last)
    end
  end

  defp latest(a, b), do: if(Date.compare(a, b) == :lt, do: b, else: a)
  defp earliest(a, b), do: if(Date.compare(a, b) == :gt, do: b, else: a)

  defp missing(installer, required),
    do: Enum.reject(required, &Map.has_key?(installer.qualifications, &1))

  defp unavailable?(installer, from, to),
    do: Enum.any?(installer.unavailable, &overlap?(&1, {from, to}))

  defp booked?(installer, from, to, order_id) do
    Enum.any?(installer.bookings, fn {booked_order, range} ->
      booked_order != order_id and overlap?(range, {from, to})
    end)
  end
end
