defmodule KestrowFieldService.Kitting.Kit do
  @moduledoc """
  A kit's status and the day it will be ready, from its lines, as `Kitting` states them.

  - **Ready** once every line is in stock or received.
  - **To order** while a line that does not count as in stock is still open.
  - **On order** while a line is ordered from the supplier.
  - **To pick** when every line still open counts as in stock.

  The kit is ready by the latest day of its lines: the day a line was marked in stock or
  received, the day an ordered one is expected, or the day an open one counts on (today, from
  stock; today plus its lead days, otherwise).
  """

  @type line :: %{
          required(:status) => :open | :in_stock | :ordered | :received,
          required(:from_stock) => boolean(),
          required(:ready_by) => Date.t(),
          optional(atom()) => term()
        }

  @doc "The status of a kit of `lines`, at least one."
  @spec status([line(), ...]) :: :ready | :to_order | :on_order | :to_pick
  def status(lines) do
    cond do
      Enum.all?(lines, &ready?/1) -> :ready
      Enum.any?(lines, &(&1.status == :open and not &1.from_stock)) -> :to_order
      Enum.any?(lines, &(&1.status == :ordered)) -> :on_order
      true -> :to_pick
    end
  end

  @doc "The day a kit of `lines`, at least one, is ready by."
  @spec ready_by([line(), ...]) :: Date.t()
  def ready_by(lines), do: lines |> Enum.map(& &1.ready_by) |> Enum.max(Date)

  @doc "Whether a line is in stock or received."
  @spec ready?(line()) :: boolean()
  def ready?(line), do: line.status in [:in_stock, :received]

  @doc """
  The kit lines an order's lines need, `{sku, label, quantity, lead_days}`: one per SKU, in the
  order the components first name them. A component's quantity is per unit of its line, so a
  line of four doorsets with two leaves each needs eight; a SKU named by several lines sums
  them, with the longest lead time and the first label.
  """
  @spec lines_for([map()]) :: [{String.t(), String.t(), pos_integer(), non_neg_integer()}]
  def lines_for(order_lines) do
    components = for line <- order_lines, component <- line.components, do: {line, component}
    skus = components |> Enum.map(fn {_line, component} -> component.sku end) |> Enum.uniq()
    by_sku = Enum.group_by(components, fn {_line, component} -> component.sku end)

    for sku <- skus do
      [{_line, first} | _] = named = by_sku[sku]
      quantity = Enum.sum(for {line, component} <- named, do: line.quantity * component.quantity)
      lead_days = Enum.max(for {_line, component} <- named, do: component.lead_days)
      {sku, first.label, quantity, lead_days}
    end
  end
end
