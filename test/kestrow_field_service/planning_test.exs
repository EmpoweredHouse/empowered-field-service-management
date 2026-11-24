defmodule KestrowFieldService.PlanningTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldService.DataCase, async: false

  alias EhOsContract.Actor
  alias KestrowFieldService.Contracts.{Orders, Workforce}

  alias KestrowFieldService.Contracts.Orders.Commands.{
    AcceptOrder,
    AssignInstaller,
    ConfirmWindow
  }

  alias KestrowFieldService.Contracts.Workforce.Commands.{RecordQualification, RegisterInstaller}
  alias KestrowFieldService.Planning

  @planner Actor.credential(
             "u-planner",
             Enum.map(~w(installers schedule_board order_status), &"kestrow-field-service.#{&1}")
           )
  @warehouse Actor.credential("u-warehouse", ["kestrow-field-service.schedule_board"])
  @seed Actor.system(:sample_data)

  setup do
    EhOsContract.Testing.drain()
    :ok
  end

  test "the planner reads each installer's load from the roster and the board" do
    dan = installer("Dan Okafor")
    order_id = confirmed_order(~D[2026-12-07], ~D[2026-12-11])
    dispatch!(Orders, %AssignInstaller{order_id: order_id, installer_id: dan})

    assert {:ok, [%{installer_id: ^dan, name: "Dan Okafor", days: days}]} =
             Planning.installer_load(@planner, ~D[2026-12-07], ~D[2026-12-11])

    assert Enum.map(days, &{&1.state, &1.hours, &1.order_reference}) == [
             {:booked, 8.0, "KO-0001"},
             {:booked, 8.0, "KO-0001"},
             {:booked, 8.0, "KO-0001"},
             {:booked, 8.0, "KO-0001"},
             {:booked, 8.0, "KO-0001"}
           ]
  end

  test "a person who may not read the roster reads no crew view" do
    assert Planning.installer_load(@warehouse, ~D[2026-12-07], ~D[2026-12-11]) ==
             {:error, :missing_capability}

    assert Planning.crew_capacity(@warehouse, ~D[2026-12-07], 2) == {:error, :missing_capability}
  end

  test "an order's promises, as the engine judges them" do
    order_id = Ecto.UUID.generate()
    dispatch!(Orders, accept(order_id))

    assert {:ok,
            [
              %{
                promise: :window_answered_within_four_hours,
                verdict: :pending,
                order_id: ^order_id
              }
            ]} =
             Planning.promise_status(@planner, order_id)

    dispatch!(Orders, %ConfirmWindow{
      order_id: order_id,
      window_from: ~D[2026-12-08],
      window_to: ~D[2026-12-09]
    })

    assert {:ok, [%{verdict: :satisfied, via: :eventually}]} =
             Planning.promise_status(@planner, order_id)

    today = Date.utc_today()

    assert {:ok,
            [
              %{
                promise: :window_answered_within_four_hours,
                counts: %{satisfied: 1, violated: 0, pending: 0},
                runs: [%{order_reference: "KO-0001", verdict: :satisfied}]
              },
              %{promise: :installed_within_the_window, runs: []}
            ]} = Planning.promise_outcomes(@planner, today, today)
  end

  defp installer(name) do
    id = Ecto.UUID.generate()
    dispatch!(Workforce, %RegisterInstaller{installer_id: id, name: name, region: :north})

    dispatch!(Workforce, %RecordQualification{
      installer_id: id,
      code: :fire_door_installer,
      valid_until: ~D[2027-06-30]
    })

    id
  end

  defp confirmed_order(from, to) do
    order_id = Ecto.UUID.generate()
    dispatch!(Orders, accept(order_id))
    dispatch!(Orders, %ConfirmWindow{order_id: order_id, window_from: from, window_to: to})
    order_id
  end

  defp accept(order_id) do
    line = %KestrowFieldService.Domain.Values.OrderLine{
      line_id: "line-1",
      product_label: "FD30 fire doorset",
      configuration: [],
      quantity: 5,
      components: [
        %KestrowFieldService.Domain.Values.Component{
          sku: "KD-FD30-LEAF",
          label: "FD30 door leaf",
          quantity: 1,
          lead_days: 10
        }
      ],
      required_qualifications: [:fire_door_installer],
      install_minutes_per_unit: 480
    }

    %AcceptOrder{
      order_id: order_id,
      quote_reference: "KQ-0140",
      customer_name: "Wharfedale Schools Partnership",
      site_address: "Otley Road Primary, Leeds",
      postcode: "LS16 5AB",
      requested_from: ~D[2026-12-07],
      requested_to: ~D[2026-12-11],
      lines: [line]
    }
  end

  defp dispatch!(contract, command) do
    {:ok, receipt} = EhOsContract.dispatch(contract, command, actor: @seed)
    receipt
  end
end
