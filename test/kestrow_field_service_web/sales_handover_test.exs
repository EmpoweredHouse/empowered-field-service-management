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
    %{sales: {"u-sales", [capability("order_status")]}}
  end

  # A message as Sales' relay builds it: the payload as JSON gives it, keyed on the order's id.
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

  test "the order Sales hands over is accepted and numbered, as its call did",
       %{conn: conn, sales: sales} do
    order_id = Ecto.UUID.generate()
    order = build(:sales_order, order_id: order_id)

    assert take(message(order)) == :ack
    drain()

    assert [%Event{}] = accepted()

    assert %{
             "order_reference" => "KO-0001",
             "quote_reference" => "Q-2026-0412",
             "customer_name" => "Harrow Build Ltd",
             "requested_from" => "2027-01-11",
             "required_qualifications" => ["fire_door_installer"],
             "status" => "received"
           } =
             conn
             |> query(sales, "order_status", %{order_id: order_id})
             |> json_response(200)
             |> Map.fetch!("row")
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
end
