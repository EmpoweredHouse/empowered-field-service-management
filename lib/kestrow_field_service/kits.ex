defmodule KestrowFieldService.Kits do
  @moduledoc """
  The warehouse's kits: every kit whose crew has not started, each with the day it is ready by
  against the crew's first day, and the lines of the one chosen with the stock counted of each
  SKU. Read as the person signed in, from `kit_lines`, `stock_levels` and `schedule_board`, which
  the planner and the warehouse may both ask.

  A kit is **late** when it is ready after the crew's first day, and **tight** when one working
  day or none is left between the two; the others count their spare working days. A kit whose
  order has no confirmed window has no first day yet. The warehouse marks a line with
  `mark_in_stock/4`, `mark_ordered/5` and `mark_received/4`.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock}
  alias KestrowFieldService.Fulfilment.InstallationCalendar

  @started [:on_site, :installed]

  @doc """
  The kits now, with `reference`'s chosen (else the first that needs attention, else the first),
  grouped as the page shows them: needing attention, by the crew's first day, and with no window
  yet.
  """
  @spec view(Actor.t(), String.t() | nil) :: {:ok, map()} | {:error, term()}
  def view(%Actor{} = actor, reference \\ nil) do
    now = Clock.current().now()
    today = DateTime.to_date(now)

    with {:ok, kits} <- kits(actor, today),
         {:ok, stock} <- Ask.query(actor, "stock_levels") do
      chosen =
        Enum.find(kits, &(&1.order_reference == reference)) ||
          Enum.find(kits, &(&1.flag in [:late, :tight])) || List.first(kits)

      {:ok,
       %{
         now: now,
         today: today,
         kits: kits,
         attention: Enum.filter(kits, &(&1.flag in [:late, :tight])),
         by_start: Enum.filter(kits, &(&1.flag not in [:late, :tight] and &1.starts_on != nil)),
         no_window: Enum.filter(kits, &(&1.starts_on == nil)),
         chosen: chosen,
         on_hand: Map.new(stock, &{&1.sku, &1.on_hand})
       }}
    end
  end

  @doc "How many kits are late or tight: the warehouse's sidebar count."
  @spec attention_count(Actor.t()) :: non_neg_integer()
  def attention_count(%Actor{} = actor) do
    case kits(actor, Clock.current().today()) do
      {:ok, kits} -> Enum.count(kits, &(&1.flag in [:late, :tight]))
      {:error, _reason} -> 0
    end
  end

  @doc "Marks `sku` of `order_id`'s kit in stock (`mark_in_stock`), under `key`."
  @spec mark_in_stock(Actor.t(), String.t(), String.t(), String.t()) ::
          {:ok, term()} | {:error, term()}
  def mark_in_stock(%Actor{} = actor, order_id, sku, key),
    do: Ask.command(actor, "mark_in_stock", %{}, %{order_id: order_id, sku: sku}, key)

  @doc """
  Marks `sku` of `order_id`'s kit ordered from the supplier, expected on the day the form's
  `params` name (`expected_on`) (`mark_ordered`), under `key`.
  """
  @spec mark_ordered(Actor.t(), String.t(), String.t(), map(), String.t()) ::
          {:ok, term()} | {:error, term()}
  def mark_ordered(%Actor{} = actor, order_id, sku, params, key) when is_map(params),
    do: Ask.command(actor, "mark_ordered", params, %{order_id: order_id, sku: sku}, key)

  @doc "Marks `sku` of `order_id`'s kit received from the supplier (`mark_received`), under `key`."
  @spec mark_received(Actor.t(), String.t(), String.t(), String.t()) ::
          {:ok, term()} | {:error, term()}
  def mark_received(%Actor{} = actor, order_id, sku, key),
    do: Ask.command(actor, "mark_received", %{}, %{order_id: order_id, sku: sku}, key)

  @doc "What the warehouse last counted of each SKU, by SKU, with the time it now holds."
  @spec stock(Actor.t()) :: {:ok, map()} | {:error, term()}
  def stock(%Actor{} = actor) do
    with {:ok, levels} <- Ask.query(actor, "stock_levels") do
      {:ok, %{now: Clock.current().now(), levels: Enum.sort_by(levels, & &1.sku)}}
    end
  end

  @doc "Records a count of `sku` from the form's `params` (`on_hand`) (`record_stock`), under `key`."
  @spec record_stock(Actor.t(), String.t(), map(), String.t()) :: {:ok, term()} | {:error, term()}
  def record_stock(%Actor{} = actor, sku, params, key) when is_map(params),
    do: Ask.command(actor, "record_stock", params, %{sku: sku}, key)

  @doc """
  The working days strictly between `from` and `to`: how many spare a kit ready on `from` leaves
  before a crew that starts on `to`; negative, the working days late, when `from` is after `to`.
  """
  @spec spare_days(Date.t(), Date.t()) :: integer()
  def spare_days(%Date{} = from, %Date{} = to) do
    case Date.compare(from, to) do
      :gt -> -working_days(to, Date.add(from, -1))
      _ -> working_days(Date.add(from, 1), Date.add(to, -1))
    end
  end

  @doc "The last working day before `day`."
  @spec working_day_before(Date.t()) :: Date.t()
  def working_day_before(%Date{} = day) do
    previous = Date.add(day, -1)

    if InstallationCalendar.working_day(previous),
      do: previous,
      else: working_day_before(previous)
  end

  defp kits(actor, today) do
    with {:ok, board} <- Ask.board(actor),
         {:ok, lines} <- Ask.query(actor, "kit_lines") do
      by_order = Enum.group_by(lines, & &1.order_id)

      {:ok,
       board
       |> Enum.filter(&(&1.stage not in @started and Map.has_key?(by_order, &1.order_id)))
       |> Enum.map(
         &kit(
           &1,
           Enum.sort_by(Map.fetch!(by_order, &1.order_id), fn l ->
             {l.from_stock, -l.lead_days, l.sku}
           end),
           today
         )
       )
       |> Enum.sort_by(&{order_of(&1), days(&1.starts_on), days(&1.ready_by), &1.order_reference})}
    end
  end

  defp kit(order, lines, today) do
    starts_on = order.confirmed_from
    ready? = order.kit_status == :ready

    %{
      order_id: order.order_id,
      order_reference: order.order_reference,
      customer_name: order.customer_name,
      site_address: order.site_address,
      status: order.status,
      received_at: order.received_at,
      kit_status: order.kit_status,
      ready_by: order.kit_ready_by,
      starts_on: starts_on,
      crew: Enum.map(order.crew, & &1.name),
      lines: lines,
      lines_ready: Enum.count(lines, &(&1.status in [:in_stock, :received])),
      ready_today?: order.kit_ready_by == today,
      flag: flag(ready?, order.kit_ready_by, starts_on),
      spare: spare(ready?, order.kit_ready_by, starts_on)
    }
  end

  defp flag(true, _ready_by, _starts_on), do: :ready
  defp flag(false, _ready_by, nil), do: :no_window
  defp flag(false, nil, _starts_on), do: :open

  defp flag(false, ready_by, starts_on) do
    case spare_days(ready_by, starts_on) do
      days when days < 0 -> :late
      days when days <= 1 -> :tight
      _days -> :spare
    end
  end

  defp spare(false, %Date{} = ready_by, %Date{} = starts_on), do: spare_days(ready_by, starts_on)
  defp spare(_ready?, _ready_by, _starts_on), do: nil

  # A day as a number to sort by (a Date struct compares field by field), none last.
  defp days(nil), do: :infinity
  defp days(%Date{} = day), do: Date.to_gregorian_days(day)

  # Late kits first, then tight ones, then every other in the crews' order.
  defp order_of(%{flag: :late}), do: 0
  defp order_of(%{flag: :tight}), do: 1
  defp order_of(_kit), do: 2

  defp working_days(from, to) do
    if Date.compare(from, to) == :gt,
      do: 0,
      else: Enum.count(Date.range(from, to), &InstallationCalendar.working_day/1)
  end
end
