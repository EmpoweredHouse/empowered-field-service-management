defmodule KestrowFieldService.Fulfilment.CrewCalendar do
  @moduledoc """
  The calendars `installation_estimate` and `crew_suggestions` compute their answers from, in
  tables of their own: a row per installer, with their region, what they hold, their unavailable
  days and their bookings, and, for the suggestions, a row per order with what it requires and
  its window. Each read model keeps its own calendar (`:estimate` or `:suggestions`), so
  rebuilding one never touches the other's.

  Only the two read models write here, and only their queries read.
  """

  import Ecto.Query

  @calendars %{
    estimate: "installation_estimate_calendar",
    suggestions: "crew_suggestions_calendar"
  }
  @orders "crew_suggestions_orders"

  @type calendar :: :estimate | :suggestions
  @type installer :: %{
          installer_id: String.t(),
          name: String.t(),
          region: atom(),
          qualifications: %{atom() => Date.t()},
          unavailable: [{Date.t(), Date.t()}],
          bookings: %{String.t() => {Date.t(), Date.t()}}
        }

  @doc "Adds an installer, with nothing held, to `calendar`, once."
  @spec register(calendar(), String.t(), String.t(), atom()) :: :ok
  def register(calendar, installer_id, name, region) do
    row = %{
      installer_id: installer_id,
      name: name,
      region: Atom.to_string(region),
      calendar: %{"qualifications" => %{}, "unavailable" => [], "bookings" => %{}}
    }

    repo().insert_all(@calendars[calendar], [row],
      on_conflict: :nothing,
      conflict_target: [:installer_id]
    )

    :ok
  end

  @doc "Records that the installer holds `code` until `valid_until`, replacing an earlier record."
  @spec qualify(calendar(), String.t(), atom(), Date.t()) :: :ok
  def qualify(calendar, installer_id, code, valid_until) do
    change(calendar, installer_id, fn days ->
      put_in(days, ["qualifications", Atom.to_string(code)], Date.to_iso8601(valid_until))
    end)
  end

  @doc "Records days the installer cannot work."
  @spec unavailable(calendar(), String.t(), Date.t(), Date.t()) :: :ok
  def unavailable(calendar, installer_id, from, to) do
    change(calendar, installer_id, fn days ->
      Map.update!(
        days,
        "unavailable",
        &Enum.uniq(&1 ++ [[Date.to_iso8601(from), Date.to_iso8601(to)]])
      )
    end)
  end

  @doc "Books the installer on `order_id` for `from`..`to`."
  @spec book(calendar(), String.t(), String.t(), Date.t(), Date.t()) :: :ok
  def book(calendar, installer_id, order_id, from, to) do
    change(calendar, installer_id, fn days ->
      put_in(days, ["bookings", order_id], [Date.to_iso8601(from), Date.to_iso8601(to)])
    end)
  end

  @doc "Releases the installer from `order_id`."
  @spec release(calendar(), String.t(), String.t()) :: :ok
  def release(calendar, installer_id, order_id),
    do:
      change(
        calendar,
        installer_id,
        &Map.update!(&1, "bookings", fn b -> Map.delete(b, order_id) end)
      )

  @doc "Every installer of `calendar`, by name."
  @spec installers(calendar()) :: [installer()]
  def installers(calendar) do
    from(c in @calendars[calendar],
      order_by: [c.name, c.installer_id],
      select: %{
        installer_id: c.installer_id,
        name: c.name,
        region: c.region,
        calendar: c.calendar
      }
    )
    |> repo().all()
    |> Enum.map(&installer/1)
  end

  @doc "Empties `calendar`, and with the suggestions' the orders too."
  @spec reset(calendar()) :: :ok
  def reset(:estimate) do
    repo().delete_all(@calendars.estimate)
    :ok
  end

  def reset(:suggestions) do
    repo().delete_all(@calendars.suggestions)
    repo().delete_all(@orders)
    :ok
  end

  @doc "Records an accepted order's requirements, postcode and requested window, once."
  @spec put_order(String.t(), [atom()], String.t(), Date.t(), Date.t()) :: :ok
  def put_order(order_id, required, postcode, from, to) do
    row = %{
      order_id: order_id,
      required_qualifications: Enum.map(required, &Atom.to_string/1),
      postcode: postcode,
      window_from: from,
      window_to: to
    }

    repo().insert_all(@orders, [row], on_conflict: :nothing, conflict_target: [:order_id])
    :ok
  end

  @doc "Records the reference field service gave an order."
  @spec set_reference(String.t(), String.t()) :: :ok
  def set_reference(order_id, reference) do
    repo().update_all(from(o in @orders, where: o.order_id == ^order_id),
      set: [order_reference: reference]
    )

    :ok
  end

  @doc "The references of `order_ids` that have one, by order."
  @spec references([String.t()]) :: %{String.t() => String.t()}
  def references(order_ids) do
    from(o in @orders,
      where: o.order_id in ^order_ids and not is_nil(o.order_reference),
      select: {o.order_id, o.order_reference}
    )
    |> repo().all()
    |> Map.new()
  end

  @doc "Moves an order's window to the one confirmed or rescheduled."
  @spec set_window(String.t(), Date.t(), Date.t()) :: :ok
  def set_window(order_id, from, to) do
    repo().update_all(from(o in @orders, where: o.order_id == ^order_id),
      set: [window_from: from, window_to: to]
    )

    :ok
  end

  @doc "An order's requirements, postcode and window, or nil."
  @spec order(String.t()) ::
          %{required: [atom()], postcode: String.t(), from: Date.t(), to: Date.t()} | nil
  def order(order_id) do
    from(o in @orders,
      where: o.order_id == ^order_id,
      select: %{
        required: o.required_qualifications,
        postcode: o.postcode,
        from: o.window_from,
        to: o.window_to
      }
    )
    |> repo().one()
    |> case do
      nil -> nil
      order -> %{order | required: Enum.map(order.required, &String.to_existing_atom/1)}
    end
  end

  # An installer the calendar does not have yet (one registered before it) changes nothing.
  defp change(calendar, installer_id, fun) do
    query = from(c in @calendars[calendar], where: c.installer_id == ^installer_id)

    with days when is_map(days) <- repo().one(select(query, [c], c.calendar)) do
      repo().update_all(query, set: [calendar: fun.(days)])
    end

    :ok
  end

  defp installer(row) do
    days = row.calendar

    %{
      installer_id: row.installer_id,
      name: row.name,
      region: String.to_existing_atom(row.region),
      qualifications:
        Map.new(days["qualifications"], fn {code, until} ->
          {String.to_existing_atom(code), Date.from_iso8601!(until)}
        end),
      unavailable: Enum.map(days["unavailable"], fn [from, to] -> {date(from), date(to)} end),
      bookings:
        Map.new(days["bookings"], fn {order_id, [from, to]} ->
          {order_id, {date(from), date(to)}}
        end)
    }
  end

  defp date(text), do: Date.from_iso8601!(text)
  defp repo, do: EhOsContract.Config.fetch!(:repo)
end
