defmodule KestrowFieldService.Kitting.KitLine do
  @moduledoc """
  What `Kitting`'s `kit_line` decides. It sees every line of its order's kit and the latest count
  of its own SKU, so each line's event carries the kit's status and the day it will be ready, and
  the mark that makes every line ready completes the kit.

  A SKU counts as in stock when its latest count covers the line's quantity, whatever other kits
  count on: a count is not reserved.
  """

  use KestrowFieldService.Contracts.Kitting, dcb: :kit_line

  alias KestrowFieldService.Domain.Values.KitLineView
  alias KestrowFieldService.Kitting.Kit

  @impl true
  def open_kit_line(%OpenKitLine{} = command, state) do
    if own(state, command.sku) do
      reject(:line_opened_once)
    else
      today = today(command)
      from_stock = is_integer(state.on_hand) and state.on_hand >= command.quantity
      ready_by = if from_stock, do: today, else: Date.add(today, command.lead_days)

      line = %KitLineView{
        sku: command.sku,
        status: :open,
        from_stock: from_stock,
        ready_by: ready_by
      }

      lines = state.lines ++ [line]

      emit(%LineOpened{
        order_id: command.order_id,
        order_reference: state.order_reference,
        sku: command.sku,
        label: command.label,
        quantity: command.quantity,
        lead_days: command.lead_days,
        from_stock: from_stock,
        ready_by: ready_by,
        kit_status: Kit.status(lines),
        kit_ready_by: Kit.ready_by(lines)
      })
    end
  end

  @impl true
  def mark_in_stock(%MarkInStock{} = command, state) do
    with {:ok, lines} <- mark(state, command.sku, :in_stock, today(command)),
         do: confirm_in_stock(command, lines, Kit.status(lines))
  end

  @impl true
  def mark_ordered(%MarkOrdered{} = command, state) do
    with {:ok, lines} <- mark(state, command.sku, :ordered, command.expected_on) do
      emit(%LineOrdered{
        order_id: command.order_id,
        sku: command.sku,
        expected_on: command.expected_on,
        kit_status: Kit.status(lines),
        kit_ready_by: Kit.ready_by(lines)
      })
    end
  end

  @impl true
  def mark_received(%MarkReceived{} = command, state) do
    with {:ok, lines} <- mark(state, command.sku, :received, today(command)),
         do: receive_line(command, lines, Kit.status(lines))
  end

  @impl true
  def evolve(state, %LineOpened{} = event) do
    line = %KitLineView{
      sku: event.sku,
      status: :open,
      from_stock: event.from_stock,
      ready_by: event.ready_by
    }

    %{state | lines: Enum.reject(state.lines, &(&1.sku == event.sku)) ++ [line]}
  end

  def evolve(state, %LineConfirmedInStock{sku: sku} = event),
    do: put_line(state, sku, :in_stock, day_of(event))

  def evolve(state, %LineOrdered{sku: sku, expected_on: expected_on}),
    do: put_line(state, sku, :ordered, expected_on)

  def evolve(state, %LineReceived{sku: sku} = event),
    do: put_line(state, sku, :received, day_of(event))

  def evolve(state, %StockCounted{on_hand: on_hand}), do: %{state | on_hand: on_hand}

  def evolve(state, %OrderNumbered{order_reference: reference}),
    do: %{state | order_reference: reference}

  def evolve(state, _), do: state

  defp confirm_in_stock(command, lines, :ready) do
    emit([
      %LineConfirmedInStock{
        order_id: command.order_id,
        sku: command.sku,
        kit_status: :ready,
        kit_ready_by: Kit.ready_by(lines)
      },
      %KittingCompleted{order_id: command.order_id, sku: command.sku}
    ])
  end

  defp confirm_in_stock(command, lines, status) do
    emit(%LineConfirmedInStock{
      order_id: command.order_id,
      sku: command.sku,
      kit_status: status,
      kit_ready_by: Kit.ready_by(lines)
    })
  end

  defp receive_line(command, lines, :ready) do
    emit([
      %LineReceived{
        order_id: command.order_id,
        sku: command.sku,
        kit_status: :ready,
        kit_ready_by: Kit.ready_by(lines)
      },
      %KittingCompleted{order_id: command.order_id, sku: command.sku}
    ])
  end

  defp receive_line(command, lines, status) do
    emit(%LineReceived{
      order_id: command.order_id,
      sku: command.sku,
      kit_status: status,
      kit_ready_by: Kit.ready_by(lines)
    })
  end

  # The kit's lines with this one marked, or the rule the mark breaks.
  defp mark(state, sku, status, ready_by), do: mark(state, own(state, sku), sku, status, ready_by)

  defp mark(_state, nil, _sku, _status, _ready_by), do: reject(:only_an_open_line_is_marked)

  defp mark(state, line, sku, status, ready_by) do
    if Kit.ready?(line),
      do: reject(:a_ready_line_stays_ready),
      else: {:ok, lines(state, sku, status, ready_by)}
  end

  defp put_line(state, sku, status, ready_by),
    do: %{state | lines: lines(state, sku, status, ready_by)}

  defp lines(state, sku, status, ready_by) do
    Enum.map(state.lines, fn
      %KitLineView{sku: ^sku} = line -> %{line | status: status, ready_by: ready_by}
      line -> line
    end)
  end

  defp own(state, sku), do: Enum.find(state.lines, &(&1.sku == sku))

  # The business's day the command was sent on, in London.
  defp today(command), do: KestrowFieldService.Clock.date_of(command.__meta__.occurred_at)
  defp day_of(event), do: KestrowFieldService.Clock.date_of(event.__meta__.occurred_at)
end
