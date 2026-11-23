defmodule KestrowFieldService.Fulfilment.Crew do
  @moduledoc """
  How an installer fits an order's crew for a window, from what they hold, when they cannot work
  and where they are booked. The crew's boundary decides with it, and the suggestions and the
  estimate read with it, so the three agree.

  An installer here is a map: `qualifications`, a code to the last day it is valid;
  `unavailable`, a list of `{from, to}`; and `bookings`, an order to its `{from, to}`.
  """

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

  @doc "Whether `installer` can work every day of `from`..`to`: unavailable on none, booked on none."
  @spec free?(installer(), Date.t(), Date.t()) :: boolean()
  def free?(installer, from, to),
    do: not unavailable?(installer, from, to) and not booked?(installer, from, to, nil)

  @doc "Whether `installer` can work each of `days`: unavailable on none, booked on none."
  @spec free_on?(installer(), [Date.t()]) :: boolean()
  def free_on?(installer, days) do
    taken = installer.unavailable ++ Map.values(installer.bookings)
    not Enum.any?(days, fn day -> Enum.any?(taken, &overlap?(&1, {day, day})) end)
  end

  @doc "The earliest day one of `required` that `installer` holds stops being valid, or nil."
  @spec first_expiry(installer(), [atom()]) :: Date.t() | nil
  def first_expiry(installer, required) do
    installer.qualifications
    |> Map.take(required)
    |> Map.values()
    |> Enum.min(Date, fn -> nil end)
  end

  @doc "Whether two ranges of days share a day."
  @spec overlap?(range(), range()) :: boolean()
  def overlap?({a_from, a_to}, {b_from, b_to}),
    do: Date.compare(a_from, b_to) != :gt and Date.compare(b_from, a_to) != :gt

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
