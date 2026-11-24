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

  test "Sales hands over an order, and reads where it stands", %{conn: conn} do
    order_id = Ecto.UUID.generate()
    order = build(:sales_order, order_id: order_id)

    # Handed over at 09:00 on Monday 23 November 2026.
    status =
      EhOsContract.Clock.at(~U[2026-11-23 09:00:00Z], fn ->
        sales = credential("u-sales", Enum.map(@sales, &capability/1))
        receipt = conn |> command(sales, "accept_order", order) |> json_response(200)
        assert types(receipt) == ["kestrow-field-service.orders.order_accepted"]
        conn |> query(sales, "order_status", %{order_id: order_id}) |> json_response(200)
      end)

    assert status == %{
             "row" => %{
               "order_id" => order_id,
               "order_reference" => "KO-0001",
               "quote_reference" => "Q-2026-0412",
               "customer_name" => "Harrow Build Ltd",
               "site_address" => "Unit 4, Canal Wharf, Leeds",
               "postcode" => "LS11 5QR",
               "region" => "north",
               "requested_from" => "2027-01-11",
               "requested_to" => "2027-01-22",
               "required_qualifications" => ["fire_door_installer"],
               "install_minutes" => 960,
               "status" => "received",
               "stage" => "received",
               "received_at" => "2026-11-23T09:00:00.000000Z",
               "proposed_from" => nil,
               "proposed_to" => nil,
               "confirmed_from" => nil,
               "confirmed_to" => nil,
               "window_confirmed_at" => nil,
               "window_confirmed_by" => nil,
               "window_confirmed_by_name" => nil,
               "kit_status" => nil,
               "kit_ready_by" => nil,
               "kitting_at" => nil,
               "kitted_at" => nil,
               "crew" => [],
               "crew_assigned" => false,
               "scheduled_at" => nil,
               "on_site_at" => nil,
               "installed_at" => nil
             }
           }
  end

  test "an order accepted again unchanged changes nothing, and changed is refused",
       %{conn: conn, sales: sales} do
    order = build(:sales_order)

    assert command(conn, sales, "accept_order", order).status == 200
    assert conn |> command(sales, "accept_order", order) |> json_response(200) |> types() == []
    assert length(accepted_events(order.order_id)) == 1

    changed = put_in(order, [:lines, Access.at(0), :quantity], 6)

    assert conn |> command(sales, "accept_order", changed) |> json_response(422) == %{
             "rejected" => "accepted_order_unchanged"
           }
  end

  test "Sales asks for an estimate before the customer accepts", %{conn: conn, sales: sales} do
    for {id, name} <- [{"inst-dan", "Dan Okafor"}, {"inst-ana", "Ana Kowal"}] do
      register(id, name)
    end

    EhOsContract.Testing.drain()

    params = build(:estimate_params, requested_from: "2027-01-11", as_of: "2026-11-23")

    assert conn |> query(sales, "estimate_installation_window", params) |> json_response(200) ==
             %{
               "row" => %{
                 "earliest_start" => "2027-01-11",
                 "estimated_end" => "2027-01-11",
                 "limited_by" => "parts",
                 "qualified_installers" => 2,
                 "crew_size" => 2
               }
             }
  end

  test "a retry under the same idempotency key answers the first receipt, whatever it sends",
       %{conn: conn, sales: sales} do
    order = build(:sales_order)
    key = [{"idempotency-key", Ecto.UUID.generate()}]

    assert conn |> command(sales, "accept_order", order, key) |> json_response(200) |> duplicate() ==
             {false, ["kestrow-field-service.orders.order_accepted"]}

    changed = put_in(order, [:lines, Access.at(0), :quantity], 6)

    assert conn
           |> command(sales, "accept_order", changed, key)
           |> json_response(200)
           |> duplicate() ==
             {true, ["kestrow-field-service.orders.order_accepted"]}

    assert conn |> command(sales, "accept_order", changed) |> json_response(422) == %{
             "rejected" => "accepted_order_unchanged"
           }
  end

  test "an order with no lines, or a field missing, is refused", %{conn: conn, sales: sales} do
    order = build(:sales_order)

    assert conn |> command(sales, "accept_order", %{order | lines: []}) |> json_response(422) ==
             %{"rejected" => "order_has_lines"}

    assert conn
           |> command(sales, "accept_order", Map.delete(order, :postcode))
           |> json_response(422) == %{"invalid" => %{"postcode" => "required"}}
  end

  test "an order never handed over has no status", %{conn: conn, sales: sales} do
    assert conn
           |> query(sales, "order_status", %{order_id: Ecto.UUID.generate()})
           |> json_response(200) == %{"row" => nil}
  end

  test "a credential of Sales confirms no window", %{conn: conn, sales: sales} do
    fields = %{order_id: Ecto.UUID.generate(), window_from: "2027-01-12", window_to: "2027-01-13"}
    assert command(conn, sales, "confirm_window", fields).status == 403
  end

  # The types of the events a receipt names, in order.
  defp types(receipt), do: Enum.map(receipt["events"], & &1["type"])

  # Whether a receipt answers a call made before, and the types of its events.
  defp duplicate(receipt), do: {receipt["duplicate"], types(receipt)}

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
