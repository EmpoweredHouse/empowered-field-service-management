defmodule KestrowFieldService.Fulfilment.OrderNumbers do
  @moduledoc """
  What `Orders`' `order_numbers` decides: the reference each accepted order takes, in the order
  field service accepts them. The series starts at the number a planner sets once, before any
  order is numbered, or at 1; each order takes the number after the last one given, as the
  series and four digits: KO-0084.
  """

  use KestrowFieldService.Contracts.Orders, aggregate: :order_numbers

  @series "KO"
  @numbers 1..9_999

  @doc "The series every order reference starts with."
  @spec series() :: String.t()
  def series, do: @series

  @impl true
  def start_order_numbers(%StartOrderNumbers{first_number: first}, _state)
      when first not in @numbers,
      do: reject(:first_number_in_range)

  def start_order_numbers(%StartOrderNumbers{} = command, %State{
        first_number: nil,
        last_number: nil
      }),
      do: emit(%NumberingStarted{series: command.series, first_number: command.first_number})

  def start_order_numbers(_command, _state), do: reject(:numbers_start_once)

  @impl true
  def number_order(%NumberOrder{} = command, state) do
    number = next(state)

    emit(%OrderNumbered{
      series: command.series,
      order_id: command.order_id,
      number: number,
      order_reference: reference(command.series, number)
    })
  end

  @impl true
  def evolve(state, %NumberingStarted{first_number: first}), do: %{state | first_number: first}
  def evolve(state, %OrderNumbered{number: number}), do: %{state | last_number: number}
  def evolve(state, _), do: state

  defp next(%State{last_number: last}) when is_integer(last), do: last + 1
  defp next(%State{first_number: first}) when is_integer(first), do: first
  defp next(_state), do: 1

  @doc "The reference of `number` in `series`: the series and four digits, KO-0084."
  @spec reference(String.t(), pos_integer()) :: String.t()
  def reference(series, number),
    do: series <> "-" <> String.pad_leading(Integer.to_string(number), 4, "0")
end
