defmodule KestrowFieldServiceWeb.SalesApiTest do
  @moduledoc """
  What Sales calls, as docs/integration.md states it: the calls a `sales_coordinator`
  credential makes, with the shapes Sales sends and reads.
  """

  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  import KestrowFieldServiceWeb.Api

  alias EhOsContract.Actor
  alias KestrowFieldService.Contracts.Workforce
  alias KestrowFieldService.Contracts.Workforce.Commands.{RecordQualification, RegisterInstaller}

  @sales ~w(accept_order estimate_installation_window order_status)

  setup do
    EhOsContract.Testing.drain()
    %{sales: credential("u-sales", Enum.map(@sales, &capability/1))}
  end

  test "Sales hands over an order, and reads where it stands", %{conn: conn, sales: sales} do
    order_id = Ecto.UUID.generate()
    order = Map.put(sales_order(), :order_id, order_id)

    assert %{"events" => [%{"type" => "kestrow-field-service.orders.order_accepted"}]} =
             conn |> command(sales, "accept_order", order) |> json_response(200)

    assert %{
             "row" => %{
               "order_reference" => "KO-0001",
               "quote_reference" => "Q-2026-0412",
               "stage" => "received",
               "confirmed_from" => nil,
               "confirmed_to" => nil,
               "crew_assigned" => false,
               "received_at" => received_at,
               "window_confirmed_at" => nil
             }
           } = conn |> query(sales, "order_status", %{order_id: order_id}) |> json_response(200)

    assert {:ok, _at, 0} = DateTime.from_iso8601(received_at)
  end

  test "an order accepted again unchanged changes nothing, and changed is refused",
       %{conn: conn, sales: sales} do
    order = Map.put(sales_order(), :order_id, Ecto.UUID.generate())

    assert %{status: 200} = command(conn, sales, "accept_order", order)
    assert %{"events" => []} = conn |> command(sales, "accept_order", order) |> json_response(200)
    assert [_once] = accepted_events(order.order_id)

    changed = put_in(order, [:lines, Access.at(0), :quantity], 6)

    assert %{"rejected" => "accepted_order_unchanged"} =
             conn |> command(sales, "accept_order", changed) |> json_response(422)
  end

  test "Sales asks for an estimate before the customer accepts", %{conn: conn, sales: sales} do
    for {id, name} <- [{"inst-dan", "Dan Okafor"}, {"inst-ana", "Ana Kowal"}] do
      register(id, name)
    end

    EhOsContract.Testing.drain()

    params = Map.merge(estimate_params(), %{requested_from: "2027-01-11", as_of: "2026-11-23"})

    assert %{
             "row" => %{
               "earliest_start" => "2027-01-11",
               "estimated_end" => "2027-01-11",
               "limited_by" => "parts",
               "qualified_installers" => 2
             }
           } = conn |> query(sales, "estimate_installation_window", params) |> json_response(200)
  end

  test "a retry under the same idempotency key answers the first receipt, whatever it sends",
       %{conn: conn, sales: sales} do
    order = Map.put(sales_order(), :order_id, Ecto.UUID.generate())
    key = [{"idempotency-key", Ecto.UUID.generate()}]

    assert %{"duplicate" => false} =
             conn |> command(sales, "accept_order", order, key) |> json_response(200)

    changed = put_in(order, [:lines, Access.at(0), :quantity], 6)

    assert %{
             "duplicate" => true,
             "events" => [%{"type" => "kestrow-field-service.orders.order_accepted"}]
           } =
             conn |> command(sales, "accept_order", changed, key) |> json_response(200)

    assert %{"rejected" => "accepted_order_unchanged"} =
             conn |> command(sales, "accept_order", changed) |> json_response(422)
  end

  test "an order with no lines, or a field missing, is refused", %{conn: conn, sales: sales} do
    order = Map.put(sales_order(), :order_id, Ecto.UUID.generate())

    assert %{"rejected" => "order_has_lines"} =
             conn |> command(sales, "accept_order", %{order | lines: []}) |> json_response(422)

    assert %{"invalid" => %{"postcode" => "required"}} =
             conn
             |> command(sales, "accept_order", Map.delete(order, :postcode))
             |> json_response(422)
  end

  test "an order never handed over has no status", %{conn: conn, sales: sales} do
    assert %{"row" => nil} =
             conn
             |> query(sales, "order_status", %{order_id: Ecto.UUID.generate()})
             |> json_response(200)
  end

  test "a credential of Sales confirms no window", %{conn: conn, sales: sales} do
    fields = %{order_id: Ecto.UUID.generate(), window_from: "2027-01-12", window_to: "2027-01-13"}
    assert %{status: 403} = command(conn, sales, "confirm_window", fields)
  end

  defp register(installer_id, name) do
    sample = Actor.system(:sample_data)

    {:ok, _} =
      EhOsContract.dispatch(
        Workforce,
        %RegisterInstaller{installer_id: installer_id, name: name, region: :north},
        actor: sample
      )

    {:ok, _} =
      EhOsContract.dispatch(
        Workforce,
        %RecordQualification{
          installer_id: installer_id,
          code: :fire_door_installer,
          valid_until: ~D[2027-06-30]
        },
        actor: sample
      )
  end

  defp accepted_events(order_id) do
    KestrowFieldService.Repo.query!(
      "SELECT 1 FROM eh_os_contract_events WHERE type = $1 AND payload->>'order_id' = $2",
      ["kestrow-field-service.orders.order_accepted", order_id]
    ).rows
  end
end
