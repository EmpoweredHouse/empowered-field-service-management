defmodule KestrowFieldService.Fulfilment.AnswerClock do
  @moduledoc """
  `Orders`' `answer_clock`: from the moment an order is handed over until its window is confirmed,
  it waits for the answer, due four working hours on (`KestrowFieldService.Fulfilment.WorkingHours`),
  and records `answer_overdue` if none came by then. A window proposed is an answer, and stops it.
  """

  use KestrowFieldService.Contracts.Orders, process_manager: :answer_clock

  alias KestrowFieldService.Fulfilment.WorkingHours

  @impl true
  def answer_due(state),
    do: issue(%RecordAnswerOverdue{order_id: state.order_id, due_at: state.answer_due_at})

  @impl true
  def evolve(state, %OrderAccepted{} = event),
    do: %{state | answer_due_at: WorkingHours.answer_due(event.__meta__.occurred_at)}

  def evolve(state, _), do: state
end
