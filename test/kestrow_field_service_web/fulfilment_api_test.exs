defmodule KestrowFieldServiceWeb.FulfilmentApiTest do
  @moduledoc """
  An order through fulfilment as the people who work it call `/api`: the planner, the warehouse
  and the installer, each with their role's capabilities, and the reactions that run after the
  commit drained as they would run. An installer is registered as the person `u-<first name>`,
  who reports from site on the window's first day (`report/5`).
  """

  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  import KestrowFieldServiceWeb.Api

  @planner ~w(register_installer record_qualification record_unavailability propose_window
              confirm_window reschedule_window assign_installer release_installer installers
              expiring_qualifications order_status schedule_board order_timeline
              estimate_installation_window suggest_crew kit_lines stock_levels
              start_order_numbers order_numbering order_lines order_history accept_order
              link_person)
  @warehouse ~w(record_stock mark_in_stock mark_ordered mark_received kit_lines stock_levels
                order_lines)

  setup %{conn: conn} do
    # The first drain is the deploy: what the log holds before it is history.
    EhOsContract.Testing.drain()

    tokens = %{
      planner: credential("u-planner", Enum.map(@planner, &capability/1)),
      warehouse: credential("u-warehouse", Enum.map(@warehouse, &capability/1)),
      sales: credential("u-sales", [capability("accept_order")])
    }

    {:ok, conn: conn, tokens: tokens}
  end

  test "an order is kitted, crewed and installed", %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    ana = register(conn, t.planner, "Ana Kowal", "2027-06-30")
    ok!(command(conn, t.warehouse, "record_stock", %{sku: "KD-HINGE-SS", on_hand: 200}))

    order_id = Ecto.UUID.generate()
    ok!(command(conn, t.sales, "accept_order", build(:sales_order, order_id: order_id)))
    EhOsContract.Testing.drain()

    # The kit opened, one line per SKU: the hinges from stock, the leaves to order.
    assert conn
           |> query(t.warehouse, "kit_lines", %{order_id: order_id})
           |> rows()
           |> take(~w(sku quantity from_stock status)) == [
             %{
               "sku" => "KD-FD60-LEAF",
               "quantity" => 8,
               "from_stock" => false,
               "status" => "open"
             },
             %{"sku" => "KD-HINGE-SS", "quantity" => 24, "from_stock" => true, "status" => "open"}
           ]

    window = %{order_id: order_id, window_from: "2027-01-12", window_to: "2027-01-13"}
    ok!(command(conn, t.planner, "confirm_window", window))

    line = &%{order_id: order_id, sku: &1}

    ok!(
      command(
        conn,
        t.warehouse,
        "mark_ordered",
        Map.put(line.("KD-FD60-LEAF"), :expected_on, "2026-12-04")
      )
    )

    ok!(command(conn, t.warehouse, "mark_in_stock", line.("KD-HINGE-SS")))

    assert status(conn, t.planner, order_id, ~w(stage kit_status kit_ready_by)) ==
             %{"stage" => "kitting", "kit_status" => "on_order", "kit_ready_by" => "2026-12-04"}

    ok!(command(conn, t.warehouse, "mark_received", line.("KD-FD60-LEAF")))
    EhOsContract.Testing.drain()

    assert conn
           |> query(t.planner, "suggest_crew", %{order_id: order_id})
           |> rows()
           |> take(~w(installer_id fit)) == [
             %{"installer_id" => ana, "fit" => "suitable"},
             %{"installer_id" => dan, "fit" => "suitable"}
           ]

    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: ana}))

    assert status(conn, t.planner, order_id, ~w(stage kit_status crew_assigned crew)) == %{
             "stage" => "scheduled",
             "kit_status" => "ready",
             "crew_assigned" => true,
             "crew" => [member(dan, "Dan Okafor"), member(ana, "Ana Kowal")]
           }

    ok!(report(conn, "u-dan", dan, order_id, %{report: "on_site"}))
    ok!(report(conn, "u-dan", dan, order_id, %{report: "installed"}))

    assert status(conn, t.planner, order_id, ~w(stage installed_at)) ==
             %{"stage" => "installed", "installed_at" => "2027-01-12T08:00:00.000000Z"}

    timeline = rows(query(conn, t.planner, "order_timeline", %{order_id: order_id}))

    assert Enum.map(timeline, & &1["stage"]) ==
             ~w(received window_confirmed kitting kitted scheduled on_site installed)

    assert Enum.all?(timeline, & &1["reached_at"])
  end

  test "orders are numbered from where the planner starts the series, in acceptance order",
       %{conn: conn, tokens: t} do
    ok!(command(conn, t.planner, "start_order_numbers", %{series: "KO", first_number: 84}))

    [first, second] =
      for _ <- 1..2 do
        order_id = Ecto.UUID.generate()
        ok!(command(conn, t.sales, "accept_order", build(:sales_order, order_id: order_id)))
        order_id
      end

    EhOsContract.Testing.drain()

    assert status(conn, t.planner, first, ~w(order_reference region)) ==
             %{"order_reference" => "KO-0084", "region" => "north"}

    assert status(conn, t.planner, second, ~w(order_reference)) == %{
             "order_reference" => "KO-0085"
           }

    assert conn
           |> query(t.warehouse, "kit_lines", %{order_id: second})
           |> rows()
           |> take(~w(order_reference)) == [
             %{"order_reference" => "KO-0085"},
             %{"order_reference" => "KO-0085"}
           ]

    assert Enum.all?(
             rows(query(conn, t.planner, "order_timeline", %{order_id: first})),
             &(&1["order_reference"] == "KO-0084")
           )

    assert rows(query(conn, t.planner, "order_numbering")) == [
             %{
               "series" => "KO",
               "first_number" => 84,
               "last_reference" => "KO-0085",
               "next_reference" => "KO-0086"
             }
           ]

    assert conn
           |> command(t.planner, "start_order_numbers", %{series: "KO", first_number: 1})
           |> json_response(422) == %{"rejected" => "numbers_start_once"}
  end

  test "an order's lines, and its history with who acted", %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    order_id = confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))

    ok!(report(conn, "u-dan", dan, order_id, %{report: "not_ready", problem: "no_power"}))

    assert conn
           |> query(t.warehouse, "order_lines", %{order_id: order_id})
           |> rows()
           |> take(~w(position quantity install_minutes)) == [
             %{"position" => 1, "quantity" => 4, "install_minutes" => 960}
           ]

    history = rows(query(conn, t.planner, "order_history", %{order_id: order_id}))

    assert Enum.map(history, &{&1["fact"], &1["actor_role"], &1["actor_subject"]}) == [
             {"received", "sales_coordinator", "u-sales"},
             {"numbered", "field_service", nil},
             {"window_confirmed", "planner", "u-planner"},
             {"installer_assigned", "planner", "u-planner"},
             {"site_not_ready", "installer", "u-dan"}
           ]

    assert List.last(history)["site_problem"] == "no_power"
  end

  test "Sales reads who confirmed the window, by their id and by EHOS's name for them",
       %{conn: conn, tokens: t} do
    stub_people([%{id: "u-planner", email: "rachel@kestrow.example", name: "Rachel Hirst"}])
    order_id = confirmed_order(conn, t)

    ok!(
      command(conn, t.planner, "reschedule_window", %{
        order_id: order_id,
        window_from: "2027-01-19",
        window_to: "2027-01-20",
        reason: "customer_request"
      })
    )

    sales = credential("u-sales", [capability("order_status")])
    status = row(query(conn, sales, "order_status", %{order_id: order_id}))

    assert Map.take(status, ~w(confirmed_from window_confirmed_by window_confirmed_by_name)) == %{
             "confirmed_from" => "2027-01-19",
             "window_confirmed_by" => "u-planner",
             "window_confirmed_by_name" => "Rachel Hirst"
           }

    assert conn
           |> query(t.planner, "schedule_board")
           |> rows()
           |> take(~w(window_confirmed_by_name)) == [
             %{"window_confirmed_by_name" => "Rachel Hirst"}
           ]
  end

  test "a day off recorded after a booking flags it on the board, and is not refused",
       %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    order_id = confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))
    EhOsContract.Testing.drain()

    ok!(
      command(conn, t.planner, "record_unavailability", %{
        installer_id: dan,
        unavailable_from: "2027-01-13",
        unavailable_to: "2027-01-13"
      })
    )

    EhOsContract.Testing.drain()

    assert status(conn, t.planner, order_id, ~w(crew)) == %{
             "crew" => [member(dan, "Dan Okafor", %{"flagged" => "unavailable"})]
           }
  end

  test "a kit line still to order is ready its lead days from today, as days pass",
       %{conn: conn, tokens: t} do
    order_id = Ecto.UUID.generate()
    ok!(command(conn, t.sales, "accept_order", build(:sales_order, order_id: order_id)))
    EhOsContract.Testing.drain()

    # A month on, nobody has ordered the leaves (15 days) nor picked the hinges (2).
    Hammox.stub(KestrowFieldService.ClockMock, :today, fn -> ~D[2027-01-04] end)

    assert conn
           |> query(t.warehouse, "kit_lines", %{order_id: order_id})
           |> rows()
           |> Enum.map(&{&1["sku"], &1["status"], &1["ready_by"]}) == [
             {"KD-FD60-LEAF", "open", "2027-01-19"},
             {"KD-HINGE-SS", "open", "2027-01-06"}
           ]

    assert status(conn, t.planner, order_id, ~w(kit_ready_by)) == %{
             "kit_ready_by" => "2027-01-19"
           }
  end

  test "a planner takes in a direct order, and its history names the planner",
       %{conn: conn, tokens: t} do
    order_id = Ecto.UUID.generate()

    direct =
      :sales_order
      |> build(order_id: order_id)
      |> Map.delete(:quote_reference)

    ok!(command(conn, t.planner, "accept_order", direct))
    EhOsContract.Testing.drain()

    assert status(conn, t.planner, order_id, ~w(quote_reference)) == %{"quote_reference" => nil}

    assert conn
           |> query(t.planner, "order_history", %{order_id: order_id})
           |> rows()
           |> List.first()
           |> Map.take(~w(fact actor_role actor_subject)) ==
             %{"fact" => "received", "actor_role" => "planner", "actor_subject" => "u-planner"}
  end

  test "a booked installer is not booked onto another order in the same days",
       %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    [first, second] = for _ <- 1..2, do: confirmed_order(conn, t)

    ok!(command(conn, t.planner, "assign_installer", %{order_id: first, installer_id: dan}))

    assert conn
           |> command(t.planner, "assign_installer", %{order_id: second, installer_id: dan})
           |> json_response(422) == %{"rejected" => "free_in_the_window"}
  end

  test "a certificate that expires before the window keeps its holder off the crew",
       %{conn: conn, tokens: t} do
    sam = register(conn, t.planner, "Sam Whitfield", "2026-12-04")
    order_id = confirmed_order(conn, t)

    assert conn
           |> command(t.planner, "assign_installer", %{order_id: order_id, installer_id: sam})
           |> json_response(422) == %{"rejected" => "holds_every_qualification"}

    assert conn
           |> query(t.planner, "expiring_qualifications", %{as_of: "2026-11-23"})
           |> rows()
           |> take(~w(installer_id)) == [%{"installer_id" => sam}]
  end

  test "a rescheduled window keeps a crew member free for it, booked for the new days",
       %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    order_id = confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))
    EhOsContract.Testing.drain()

    ok!(
      command(conn, t.planner, "reschedule_window", %{
        order_id: order_id,
        window_from: "2027-01-19",
        window_to: "2027-01-20",
        reason: "customer_request"
      })
    )

    # Before installation_window keeps him, the board shows the booking with its old window, and
    # nobody booked for the new one.
    assert status(conn, t.planner, order_id, ~w(crew crew_assigned stage)) == %{
             "crew" => [member(dan, "Dan Okafor")],
             "crew_assigned" => false,
             "stage" => "window_confirmed"
           }

    EhOsContract.Testing.drain()

    assert status(conn, t.planner, order_id, ~w(crew crew_assigned confirmed_from)) == %{
             "crew" => [
               member(dan, "Dan Okafor", %{
                 "window_from" => "2027-01-19",
                 "window_to" => "2027-01-20"
               })
             ],
             "crew_assigned" => true,
             "confirmed_from" => "2027-01-19"
           }
  end

  test "a rescheduled window releases a crew member who is booked elsewhere then",
       %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    [order_id, elsewhere] = for _ <- 1..2, do: confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))
    EhOsContract.Testing.drain()

    ok!(
      command(conn, t.planner, "reschedule_window", %{
        order_id: elsewhere,
        window_from: "2027-01-19",
        window_to: "2027-01-20",
        reason: "customer_request"
      })
    )

    ok!(command(conn, t.planner, "assign_installer", %{order_id: elsewhere, installer_id: dan}))

    ok!(
      command(conn, t.planner, "reschedule_window", %{
        order_id: order_id,
        window_from: "2027-01-19",
        window_to: "2027-01-20",
        reason: "customer_request"
      })
    )

    EhOsContract.Testing.drain()

    assert status(conn, t.planner, order_id, ~w(crew crew_assigned)) ==
             %{"crew" => [], "crew_assigned" => false}
  end

  test "a window rescheduled to the same days keeps its crew", %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    order_id = confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))

    ok!(report(conn, "u-dan", dan, order_id, %{report: "not_ready", problem: "no_power"}))
    EhOsContract.Testing.drain()

    ok!(
      command(conn, t.planner, "reschedule_window", %{
        order_id: order_id,
        window_from: "2027-01-12",
        window_to: "2027-01-13",
        reason: "site_not_ready"
      })
    )

    EhOsContract.Testing.drain()

    assert status(conn, t.planner, order_id, ~w(crew crew_assigned stage)) == %{
             "crew" => [member(dan, "Dan Okafor")],
             "crew_assigned" => true,
             "stage" => "scheduled"
           }

    assert conn
           |> command(t.planner, "assign_installer", %{order_id: order_id, installer_id: dan})
           |> json_response(422) == %{"rejected" => "on_the_crew_once"}
  end

  test "leave recorded in a window keeps the installer off its crew", %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    order_id = confirmed_order(conn, t)

    ok!(
      command(conn, t.planner, "record_unavailability", %{
        installer_id: dan,
        unavailable_from: "2027-01-13",
        unavailable_to: "2027-01-15"
      })
    )

    EhOsContract.Testing.drain()

    assert conn
           |> query(t.planner, "suggest_crew", %{order_id: order_id})
           |> rows()
           |> take(~w(installer_id fit)) == [%{"installer_id" => dan, "fit" => "unavailable"}]
  end

  test "another window is proposed, then confirmed as proposed", %{conn: conn, tokens: t} do
    order_id = Ecto.UUID.generate()
    ok!(command(conn, t.sales, "accept_order", build(:sales_order, order_id: order_id)))
    proposed = %{order_id: order_id, window_from: "2027-02-01", window_to: "2027-02-02"}
    ok!(command(conn, t.planner, "propose_window", proposed))

    assert status(
             conn,
             t.planner,
             order_id,
             ~w(status stage proposed_from proposed_to confirmed_from)
           ) == %{
             "status" => "window_proposed",
             "stage" => "received",
             "proposed_from" => "2027-02-01",
             "proposed_to" => "2027-02-02",
             "confirmed_from" => nil
           }

    ok!(command(conn, t.planner, "confirm_window", proposed))

    assert status(conn, t.planner, order_id, ~w(status confirmed_from)) ==
             %{"status" => "window_confirmed", "confirmed_from" => "2027-02-01"}
  end

  test "a site found not ready, and an installer released", %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    order_id = confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))

    ok!(
      report(conn, "u-dan", dan, order_id, %{report: "not_ready", problem: "openings_not_ready"})
    )

    assert status(conn, t.planner, order_id, ~w(status crew_assigned)) ==
             %{"status" => "site_not_ready", "crew_assigned" => true}

    ok!(
      command(conn, t.planner, "release_installer", %{
        order_id: order_id,
        installer_id: dan,
        reason: "planner_decision"
      })
    )

    assert status(conn, t.planner, order_id, ~w(crew crew_assigned)) ==
             %{"crew" => [], "crew_assigned" => false}
  end

  test "a report from site comes from the installer's person, booked on the order, on a day of it",
       %{conn: conn, tokens: t} do
    dan = register(conn, t.planner, "Dan Okafor", "2027-06-30")
    ana = register(conn, t.planner, "Ana Kowal", "2027-06-30")
    order_id = confirmed_order(conn, t)
    ok!(command(conn, t.planner, "assign_installer", %{order_id: order_id, installer_id: dan}))
    on_site = %{report: "on_site"}

    assert conn |> report("u-ana", dan, order_id, on_site) |> json_response(422) == %{
             "rejected" => "reported_by_the_installer"
           }

    assert conn |> report("u-ana", ana, order_id, on_site) |> json_response(422) == %{
             "rejected" => "reported_by_the_crew"
           }

    assert conn
           |> report("u-dan", dan, order_id, on_site, ~U[2027-01-14 08:00:00Z])
           |> json_response(422) == %{"rejected" => "reported_on_a_day_of_the_booking"}

    assert conn |> report("u-dan", dan, order_id, %{report: "installed"}) |> json_response(422) ==
             %{"rejected" => "reported_as_the_site_stands"}

    ok!(report(conn, "u-dan", dan, order_id, on_site))

    assert status(conn, t.planner, order_id, ~w(stage)) == %{"stage" => "on_site"}
  end

  test "an order with no answer four working hours on is overdue, in its history",
       %{conn: conn, tokens: t} do
    answered = Ecto.UUID.generate()
    unanswered = Ecto.UUID.generate()

    # Handed over at 15:00 on Friday 20 November: due at 11:00 on Monday 23.
    EhOsContract.Clock.at(~U[2026-11-20 15:00:00Z], fn ->
      sales = credential("u-sales", [capability("accept_order")])

      for order_id <- [answered, unanswered],
          do: ok!(command(conn, sales, "accept_order", build(:sales_order, order_id: order_id)))

      EhOsContract.Testing.drain()
    end)

    EhOsContract.Clock.at(~U[2026-11-23 10:30:00Z], fn ->
      planner = credential("u-planner", [capability("propose_window")])
      window = %{order_id: answered, window_from: "2027-02-01", window_to: "2027-02-02"}
      ok!(command(conn, planner, "propose_window", window))
      EhOsContract.Testing.drain()
    end)

    # A timer fires once it is due by the engine's clock.
    EhOsContract.Clock.at(~U[2026-11-23 11:01:00Z], fn -> EhOsContract.Testing.drain() end)

    facts = fn order_id ->
      conn
      |> query(t.planner, "order_history", %{order_id: order_id})
      |> rows()
      |> Enum.map(&{&1["fact"], &1["actor_role"]})
    end

    assert {"answer_overdue", "field_service"} in facts.(unanswered)
    refute {"answer_overdue", "field_service"} in facts.(answered)

    assert [[due_at]] =
             KestrowFieldService.Repo.query!(
               "SELECT payload->>'due_at' FROM eh_os_contract_events WHERE type = $1 AND payload->>'order_id' = $2",
               ["kestrow-field-service.orders.answer_overdue", unanswered]
             ).rows

    assert {:ok, ~U[2026-11-23 11:00:00Z], 0} = DateTime.from_iso8601(due_at)
  end

  test "a window opens on its first day", %{conn: conn, tokens: t} do
    # Tuesday 24 November 2026, 09:00: a window confirmed for that day and the next.
    today = ~D[2026-11-24]
    order_id = Ecto.UUID.generate()

    order =
      build(:sales_order,
        order_id: order_id,
        requested_from: today,
        requested_to: Date.add(today, 7)
      )

    EhOsContract.Clock.at(~U[2026-11-24 09:00:00Z], fn ->
      sales = credential("u-sales", [capability("accept_order")])
      planner = credential("u-planner", [capability("confirm_window")])
      ok!(command(conn, sales, "accept_order", order))
      window = %{order_id: order_id, window_from: today, window_to: Date.add(today, 1)}
      ok!(command(conn, planner, "confirm_window", window))
      EhOsContract.Testing.drain()
      EhOsContract.Testing.drain()
    end)

    on_site =
      Enum.find(
        rows(query(conn, t.planner, "order_timeline", %{order_id: order_id})),
        &(&1["stage"] == "on_site")
      )

    assert on_site["planned_at"] =~ Date.to_iso8601(today)
    assert [_opened] = events(order_id, "kestrow-field-service.orders.window_opened")
  end

  defp register(conn, planner, name, valid_until) do
    id = Ecto.UUID.generate()

    ok!(
      command(conn, planner, "register_installer", %{
        installer_id: id,
        name: name,
        region: "north"
      })
    )

    ok!(
      command(conn, planner, "record_qualification", %{
        installer_id: id,
        code: "fire_door_installer",
        valid_until: valid_until
      })
    )

    person = "u-" <> (name |> String.split() |> hd() |> String.downcase())
    ok!(command(conn, planner, "link_person", %{installer_id: id, person_id: person}))
    EhOsContract.Testing.drain()
    id
  end

  # A crew member's report from site, sent as `person` at `at`, 08:00 on the window's first day
  # unless said, with a credential of that moment.
  defp report(conn, person, installer_id, order_id, report, at \\ ~U[2027-01-12 08:00:00Z]) do
    EhOsContract.Clock.at(at, fn ->
      installer = credential(person, [capability("report_from_site")])
      params = Map.merge(%{order_id: order_id, installer_id: installer_id}, report)
      command(conn, installer, "report_from_site", params)
    end)
  end

  defp confirmed_order(conn, t) do
    order_id = Ecto.UUID.generate()
    ok!(command(conn, t.sales, "accept_order", build(:sales_order, order_id: order_id)))

    ok!(
      command(conn, t.planner, "confirm_window", %{
        order_id: order_id,
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      })
    )

    order_id
  end

  # The fields of an order's status that a step is about, compared whole.
  defp status(conn, token, order_id, keys),
    do: conn |> query(token, "order_status", %{order_id: order_id}) |> row() |> Map.take(keys)

  # The fields of each row that a step is about, in the answer's order.
  defp take(rows, keys), do: Enum.map(rows, &Map.take(&1, keys))

  # A crew member as the board shows them, booked for 12–13 January 2027 unless said.
  defp member(installer_id, name, overrides \\ %{}) do
    Map.merge(
      %{
        "installer_id" => installer_id,
        "name" => name,
        "window_from" => "2027-01-12",
        "window_to" => "2027-01-13",
        "flagged" => nil
      },
      overrides
    )
  end

  defp ok!(conn), do: json_response(conn, 200)
  defp row(conn), do: json_response(conn, 200)["row"]
  defp rows(conn), do: json_response(conn, 200)["rows"]

  defp events(order_id, type) do
    KestrowFieldService.Repo.query!(
      "SELECT 1 FROM eh_os_contract_events WHERE type = $1 AND payload->>'order_id' = $2",
      [type, order_id]
    ).rows
  end
end
