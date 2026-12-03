defmodule KestrowFieldService.Fulfilment.CrewCalendar do
  @moduledoc """
  The calendars `installation_estimate` and `crew_suggestions` compute their answers from, in
  tables of their own: a row per installer, with their region, what they hold, their unavailable
  days and their bookings; for the suggestions, a row per order with what it requires and its
  window; and for the estimate, a row per order with its region, what it requires, its confirmed
  window and the crew booked for it, for the days a window with no crew yet holds. Each read model keeps its own calendar (`:estimate` or `:suggestions`), so
  rebuilding one never touches the other's.

  Only the two read models write here, and only their queries read.
  """

  import Ecto.Query

  @calendars %{
    estimate: "installation_estimate_calendar",
    suggestions: "crew_suggestions_calendar"
  }
  @orders "crew_suggestions_orders"
  @holds "installation_estimate_holds"
  @crew_size 2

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

  @doc "Ends the installer's booking on `order_id` on `last_day`: its later days are free."
  @spec end_booking(calendar(), String.t(), String.t(), Date.t()) :: :ok
  def end_booking(calendar, installer_id, order_id, last_day) do
    change(calendar, installer_id, fn days ->
      case get_in(days, ["bookings", order_id]) do
        [from, _to] -> put_in(days, ["bookings", order_id], [from, Date.to_iso8601(last_day)])
        nil -> days
      end
    end)
  end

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

  @doc "Empties `calendar`, and the orders it keeps beside it."
  @spec reset(calendar()) :: :ok
  def reset(:estimate) do
    repo().delete_all(@calendars.estimate)
    repo().delete_all(@holds)
    :ok
  end

  def reset(:suggestions) do
    repo().delete_all(@calendars.suggestions)
    repo().delete_all(@orders)
    :ok
  end

  @doc """
  Records an accepted order the estimate may hold days for: its region (nil outside both) and
  what it requires, once.
  """
  @spec put_hold(String.t(), atom() | nil, [atom()]) :: :ok
  def put_hold(order_id, region, required) do
    row = %{
      order_id: order_id,
      region: region && Atom.to_string(region),
      required_qualifications: Enum.map(required, &Atom.to_string/1),
      crew: []
    }

    repo().insert_all(@holds, [row], on_conflict: :nothing, conflict_target: [:order_id])
    :ok
  end

  @doc "Moves the days an order holds to its window confirmed or rescheduled."
  @spec hold_window(String.t(), Date.t(), Date.t()) :: :ok
  def hold_window(order_id, from, to) do
    repo().update_all(from(h in @holds, where: h.order_id == ^order_id),
      set: [window_from: from, window_to: to]
    )

    :ok
  end

  @doc "Adds an installer to the crew booked on an order the estimate holds days for, once."
  @spec hold_crew_add(String.t(), String.t()) :: :ok
  def hold_crew_add(order_id, installer_id) do
    repo().update_all(
      from(h in @holds,
        where: h.order_id == ^order_id and ^installer_id not in h.crew,
        update: [push: [crew: ^installer_id]]
      ),
      []
    )

    :ok
  end

  @doc "Takes an installer off the crew booked on an order the estimate holds days for."
  @spec hold_crew_remove(String.t(), String.t()) :: :ok
  def hold_crew_remove(order_id, installer_id) do
    repo().update_all(
      from(h in @holds, where: h.order_id == ^order_id, update: [pull: [crew: ^installer_id]]),
      []
    )

    :ok
  end

  @doc "Stops an installed order holding days."
  @spec drop_hold(String.t()) :: :ok
  def drop_hold(order_id) do
    repo().delete_all(from(h in @holds, where: h.order_id == ^order_id))
    :ok
  end

  @doc """
  The days confirmed windows hold for crews not booked yet: each window with fewer than two
  booked, its region, what it requires, and how many installers it still needs.
  """
  @spec holds() :: [
          %{region: atom() | nil, required: [atom()], from: Date.t(), to: Date.t(), missing: 1..2}
        ]
  def holds do
    from(h in @holds,
      where: not is_nil(h.window_from) and fragment("cardinality(?)", h.crew) < @crew_size,
      select: %{
        region: h.region,
        required: h.required_qualifications,
        from: h.window_from,
        to: h.window_to,
        booked: fragment("cardinality(?)", h.crew)
      }
    )
    |> repo().all()
    |> Enum.map(fn hold ->
      %{
        region: hold.region && String.to_existing_atom(hold.region),
        required: Enum.map(hold.required, &String.to_existing_atom/1),
        from: hold.from,
        to: hold.to,
        missing: @crew_size - hold.booked
      }
    end)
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
  defp repo, do: EhosContract.Config.fetch!(:repo)
end
