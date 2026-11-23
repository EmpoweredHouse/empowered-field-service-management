defmodule KestrowFieldServiceWeb.ApiTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  import KestrowFieldServiceWeb.Api

  alias KestrowFieldService.Contracts.{Kitting, Orders, Workforce}

  @order "0b6f4d5e-6c1d-4a59-9a4e-3f0a7e2c1d01"
  @installer "1c2d3e4f-5a6b-4c7d-8e9f-0a1b2c3d4e01"

  test "every command and query refuses a credential without its capability", %{conn: conn} do
    window = %{order_id: @order, window_from: "2027-01-12", window_to: "2027-01-13"}
    line = %{order_id: @order, sku: "KD-FD60-LEAF"}

    commands = %{
      "register_installer" => %{installer_id: @installer, name: "Dan Okafor", region: "north"},
      "record_qualification" => %{
        installer_id: @installer,
        code: "fire_door_installer",
        valid_until: "2027-06-30"
      },
      "record_unavailability" => %{
        installer_id: @installer,
        unavailable_from: "2026-12-21",
        unavailable_to: "2026-12-24"
      },
      "accept_order" => Map.put(sales_order(), :order_id, @order),
      "start_order_numbers" => %{series: "KO", first_number: 84},
      "propose_window" => window,
      "confirm_window" => window,
      "reschedule_window" => Map.put(window, :reason, "customer_request"),
      "report_on_site" => %{order_id: @order},
      "report_site_not_ready" => %{order_id: @order, problem: "no_power"},
      "report_installed" => %{order_id: @order},
      "assign_installer" => %{order_id: @order, installer_id: @installer},
      "release_installer" => %{
        order_id: @order,
        installer_id: @installer,
        reason: "planner_decision"
      },
      "record_stock" => %{sku: "KD-FD60-LEAF", on_hand: 3},
      "mark_in_stock" => line,
      "mark_ordered" => Map.put(line, :expected_on, "2026-12-04"),
      "mark_received" => line
    }

    queries = %{
      "installers" => %{},
      "expiring_qualifications" => %{},
      "order_status" => %{order_id: @order},
      "order_numbering" => %{},
      "order_lines" => %{order_id: @order},
      "order_history" => %{order_id: @order},
      "schedule_board" => %{},
      "order_timeline" => %{},
      "estimate_installation_window" => estimate_params(),
      "suggest_crew" => %{order_id: @order},
      "kit_lines" => %{},
      "stock_levels" => %{}
    }

    entries =
      Map.new(commands, fn {name, fields} ->
        {capability(name), &command(conn, &1, name, fields)}
      end)
      |> Map.merge(
        Map.new(queries, fn {name, params} ->
          {capability(name), &query(conn, &1, name, params)}
        end)
      )

    assert_every_entry_refuses([Workforce, Orders, Kitting], entries)
  end

  test "a call without a credential is refused", %{conn: conn} do
    assert %{status: 401} =
             post(conn, "/api/commands/kestrow-field-service.accept_order", %{})
  end
end
