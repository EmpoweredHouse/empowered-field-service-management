defmodule KestrowFieldServiceWeb.SalesHandoverTest do
  @moduledoc """
  The order Sales hands over as an event, `kestrow-sales.order_handed_over.v1`, as
  docs/integration.md states it: taken into the orders' inbox, it is the order Sales' call to
  `accept_order` made, and taken twice it is one order. The tests run at 09:00 on Monday 23
  November 2026, so the dates it carries are ahead whatever the real day.

  No subscription runs in the tests and no inbox listens on the bus, so a test hands the message
  to the inbox as the bus's consumer does, with `EhosContract.Inbox.take/2`, which ehos_contract
  documents for no host (docs/platform-issues.md).
  """

  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Ecto.Query
  import KestrowFieldServiceWeb.Api

  alias EhosContract.{Bus, Event, Implementations, Inbox}
  alias KestrowFieldService.Repo

  @name "kestrow-sales.order_handed_over.v1"
  @inbox "kestrow-field-service.orders:inbox:order_handed_over"

  setup do
    now(~U[2026-11-23 09:00:00Z])
    drain()

    %{
      sales: {"u-sales", [capability("order_status")]},
      planner: {"u-planner", [capability("order_history")]}
    }
  end

  test "the order Sales hands over is accepted and numbered, as its call did",
       %{conn: conn, sales: sales} do
    order = build(:sales_order, order_id: Ecto.UUID.generate())

    assert take(message(order)) == :ack
    drain()

    assert [%Event{}] = accepted()

    row =
      conn
      |> query(sales, "order_status", %{order_id: order.order_id})
      |> json_response(200)
      |> Map.fetch!("row")

    assert Map.take(row, ~w(order_reference quote_reference customer_name requested_from status)) ==
             %{
               "order_reference" => "KO-0001",
               "quote_reference" => order.quote_reference,
               "customer_name" => order.customer_name,
               "requested_from" => order.requested_from,
               "status" => "received"
             }
  end

  test "the order's history says Sales handed it over", %{conn: conn, planner: planner} do
    order = build(:sales_order, order_id: Ecto.UUID.generate())

    assert take(message(order)) == :ack
    drain()

    history =
      conn
      |> query(planner, "order_history", %{order_id: order.order_id})
      |> json_response(200)
      |> Map.fetch!("rows")

    assert Enum.map(history, &{&1["fact"], &1["actor_role"]}) == [
             {"received", "sales_coordinator"},
             {"numbered", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"}
           ]
  end

  test "the hand-over delivered twice, or published again, makes one order" do
    order = build(:sales_order, order_id: Ecto.UUID.generate())
    first = message(order)

    assert take(first) == :ack
    assert take(first) == :ack
    assert take(%{first | id: Ecto.UUID.generate() <> "/" <> @name}) == :ack
    # Past the inbox, under another key: the installation accepts the same order with no event.
    assert take(%{first | id: Ecto.UUID.generate() <> "/" <> @name, key: "another"}) == :ack

    assert [_one] = accepted()
  end

  test "an order the installation refuses is taken, and recorded nowhere" do
    order = build(:sales_order, order_id: Ecto.UUID.generate(), lines: [])

    assert take(message(order)) == :ack
    assert accepted() == []
  end

  test "a hand-over whose fields do not fit is not taken, so the bus delivers it again" do
    order = build(:sales_order, order_id: Ecto.UUID.generate())
    [line] = order.lines
    unknown = %{order | lines: [%{line | required_qualifications: ["glazier"]}]}

    assert take(message(unknown)) == :nack
    assert accepted() == []
  end

  # A message as Sales' relay builds it, with the payload as JSON gives it. The relay's key is a
  # digest of the order's id; the inbox reads it as an opaque string, so one per order does.
  defp message(order) do
    %Bus.Message{
      id: Ecto.UUID.generate() <> "/" <> @name,
      key: "#{@name}/#{order.order_id}",
      name: @name,
      correlation_id: Ecto.UUID.generate(),
      payload: order |> Jason.encode!() |> Jason.decode!()
    }
  end

  defp take(message),
    do: Inbox.take(Enum.find(Implementations.inboxes(), &(&1.key == @inbox)), message)

  # Each test starts with an empty log, so every order accepted is the one it hands over.
  defp accepted do
    Repo.all(from(e in Event, where: e.type == "kestrow-field-service.orders.order_accepted"))
  end
end
