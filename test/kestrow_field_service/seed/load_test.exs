defmodule KestrowFieldService.Seed.LoadTest do
  @moduledoc """
  The demo data both ways: the seed records it as `:sample_data`, the load sends it through
  `/api` as each person, and the board is the same. Each loads into a database with no orders,
  as a fresh installation has.
  """

  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  import KestrowFieldServiceWeb.Api

  alias EhOsContract.{Model, Registry}
  alias KestrowFieldService.Seed
  alias KestrowFieldService.Seed.{Load, Story}

  # The board as the UI design draws it at 15:30 on 25 November 2026: reference, quote, stage,
  # confirmed window, crew, kit.
  @board [
    {"KO-0089", "KQ-0125", "on_site", "2026-11-23", "2026-11-27", ["Tom Ashworth", "Priya Nair"],
     "ready"},
    {"KO-0085", "KQ-0108", "scheduled", "2026-11-30", "2026-12-04",
     ["Tom Ashworth", "Priya Nair"], "ready"},
    {"KO-0091", "KQ-0129", "scheduled", "2026-11-30", "2026-12-04",
     ["Dan Whitfield", "Joe Barraclough"], "ready"},
    {"KO-0087", "KQ-0121", "scheduled", "2026-12-01", "2026-12-03", ["Kasia Nowak", "Sam Okafor"],
     "ready"},
    {"KO-0084", nil, "scheduled", "2026-12-01", "2026-12-02", ["Gareth Lloyd", "Liam O'Connor"],
     "ready"},
    {"KO-0086", "KQ-0113", "scheduled", "2026-12-07", "2026-12-10",
     ["Dan Whitfield", "Joe Barraclough"], "to_pick"},
    {"KO-0090", "KQ-0127", "scheduled", "2026-12-07", "2026-12-11", ["Kasia Nowak", "Sam Okafor"],
     "on_order"},
    {"KO-0092", nil, "scheduled", "2026-12-07", "2026-12-11", ["Liam O'Connor", "Gareth Lloyd"],
     "on_order"},
    {"KO-0083", "KQ-0106", "scheduled", "2026-12-14", "2026-12-18", ["Kasia Nowak", "Sam Okafor"],
     "on_order"},
    {"KO-0088", "KQ-0124", "kitting", "2026-12-14", "2026-12-16", [], "on_order"},
    {"KO-0081", "KQ-0102", "scheduled", "2027-01-11", "2027-01-15",
     ["Dan Whitfield", "Joe Barraclough"], "to_order"},
    {"KO-0082", "KQ-0104", "scheduled", "2027-01-11", "2027-01-15", ["Kasia Nowak", "Sam Okafor"],
     "on_order"},
    {"KO-0093", "KQ-0147", "scheduled", "2027-01-18", "2027-01-25",
     ["Dan Whitfield", "Joe Barraclough"], "to_order"},
    {"KO-0080", nil, "scheduled", "2027-01-19", "2027-01-21", ["Gareth Lloyd", "Liam O'Connor"],
     "to_order"},
    {"KO-0094", "KQ-0140", "received", nil, nil, [], "to_order"},
    {"KO-0095", "KQ-0142", "received", nil, nil, [], "to_order"}
  ]

  setup do
    # The first drain is the deploy: what the log holds before it is history.
    drain()
    :ok
  end

  test "the seed records the design's board", %{conn: conn} do
    Mox.stub(KestrowFieldService.ClockMock, :now, fn -> Story.present(:full) end)
    Seed.add("full")
    drain()

    assert board(conn, credential("u-planner", capabilities(:planner))) == @board
  end

  test "the load sends the same story through /api, each step as its person", %{conn: conn} do
    # Each credential is made when it is used, so one sent at the story's time is valid then. An
    # installer's names another subject than the story's person: the load links that one.
    subject = fn
      %{role: :installer, key: key} -> "ehos-#{key}"
      person -> person.person_id
    end

    tokens =
      Map.new(Story.people(), fn person ->
        {person.key, fn -> credential(subject.(person), capabilities(person.role)) end}
      end)

    stub_people(
      for person <- Story.people(),
          do: %{id: subject.(person), email: "#{person.key}@kestrow.example", name: person.name}
    )

    req = Req.new(base_url: "http://localhost", plug: KestrowFieldServiceWeb.Endpoint)
    # `around` runs it inside the step's `EhOsContract.Clock.at/2`: it drains at the step's time.
    settle = fn -> drain(at: EhOsContract.Clock.now()) end

    # The endpoint runs in this process, so each step is sent at its time in the story, as the
    # seed records it: a window in the past is refused, and a timer fires when it would have.
    at_story_time = fn step, send -> EhOsContract.Clock.at(step.at, send) end

    outcomes =
      Load.run(
        req: req,
        tokens: tokens,
        steps: Story.steps(:full),
        settle: settle,
        wait: 3,
        around: at_story_time
      )

    assert Enum.frequencies_by(outcomes, &elem(&1, 1)) |> Map.keys() |> Enum.sort() ==
             [:added, :awaited]

    assert board(conn, tokens.rachel.()) == @board

    # Who acted is the person whose credential sent it, and the reactions are field service's.
    history =
      conn
      |> query(tokens.rachel.(), "order_history", %{order_id: Story.order_id(87)})
      |> json_response(200)
      |> Map.fetch!("rows")

    assert Enum.map(history, &{&1["fact"], &1["actor_role"]}) == [
             {"received", "sales_coordinator"},
             {"numbered", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"kit_line_opened", "field_service"},
             {"window_confirmed", "planner"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_in_stock", "warehouse"},
             {"kit_line_ordered", "warehouse"},
             {"installer_assigned", "planner"},
             {"installer_assigned", "planner"},
             {"kit_line_received", "warehouse"},
             {"kit_complete", "warehouse"},
             # Its timer fires at midnight of the window's first day, as the story has it.
             {"window_opened", "field_service"},
             {"crew_on_site", "installer"},
             {"site_not_ready", "installer"},
             {"window_rescheduled", "planner"},
             # The crew is free for the new window, so field service keeps it on.
             {"installer_assigned", "field_service"},
             {"installer_assigned", "field_service"}
           ]

    assert %{"actor_subject" => "ehos-kasia"} =
             Enum.find(history, &(&1["fact"] == "crew_on_site"))

    # Their names are EHOS's people's; a reaction has none.
    assert history |> Enum.map(& &1["actor_name"]) |> Enum.uniq() ==
             ["Ruth Ellison", nil, "Rachel Hirst", "Andy Kaye", "Kasia Nowak"]

    # A second run finds everything there already.
    again =
      Load.run(
        req: req,
        tokens: tokens,
        steps: Story.steps(:full),
        settle: settle,
        wait: 3,
        around: at_story_time
      )

    assert Enum.all?(again, fn {_key, outcome} -> outcome in [:already, :awaited] end)
  end

  test "refuses to start without a credential for everyone who sends a step" do
    assert_raise RuntimeError, ~r/no credential for andy/, fn ->
      Load.run(req: Req.new(), tokens: %{rachel: "t", ruth: "t"})
    end
  end

  defp board(conn, token) do
    for row <- conn |> query(token, "schedule_board") |> json_response(200) |> Map.fetch!("rows") do
      {row["order_reference"], row["quote_reference"], row["stage"], row["confirmed_from"],
       row["confirmed_to"], Enum.map(row["crew"], & &1["name"]), row["kit_status"]}
    end
  end

  # The capabilities a role grants, as the contracts declare them.
  defp capabilities(role) do
    granted = "kestrow-field-service.#{role}"

    for contract <- Registry.contracts(),
        {name, %{roles: roles}} <- Model.capabilities(contract),
        granted in roles,
        uniq: true,
        do: capability(name |> String.split(".") |> List.last())
  end
end
