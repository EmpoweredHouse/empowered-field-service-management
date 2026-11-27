defmodule KestrowFieldServiceWeb.InboxLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Api, only: [command: 4]
  import KestrowFieldServiceWeb.Pages

  alias KestrowFieldService.Seed.Story

  setup %{conn: conn} = tags do
    if !tags[:empty_log], do: seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  describe "the inbox" do
    test "shows the order waiting for an answer, with its countdown and what fits", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox")

      assert view |> element("#waiting-count") |> render() =~ ~r/>\s*1\s*</
      assert has_element?(view, "#waiting-KO-0095", "Brightside Regeneration Ltd")
      assert has_element?(view, "#waiting-KO-0095", "8 FD30 doorsets")
      assert has_element?(view, "#waiting-KO-0095", "21 crew h")
      assert has_element?(view, "#decision", "from quote KQ-0142")
      assert has_element?(view, "#decision .chip", "Fire door installer")
      assert has_element?(view, "#free-pairs > div[title]")
      assert has_element?(view, "#pairs-cap", "fire door pairs in the North")

      assert render(view) =~
               "14 Dec: no fire door pair free in the North. KO-0088 is confirmed for 14–16 Dec and needs 2 of Dan, Joe and Tom."

      assert render(view) =~ "In 14–16 Dec KO-0088, confirmed with no crew, needs 2 of them."
      assert has_element?(view, "#confirm", "Confirm")
      assert has_element?(view, "#waiting-for-customer", "KO-0094")
    end

    test "the twelve weeks' record is the log's: the story's answers, every one in time",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox")

      assert record(view) == {"100%", "13 of 13"}
    end

    @tag :empty_log
    test "on an empty log the twelve weeks' record counts nothing", %{conn: conn} do
      now(~U[2026-11-24 10:00:00Z])
      {:ok, view, _html} = live(conn, ~p"/inbox")

      assert record(view) == {"–", "0 of 0"}
    end

    test "confirming the earliest window answers the order, and offers to book the crew", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")
      assert has_element?(view, "#nav-crews-count-1")

      view |> element("#confirm") |> render_click()

      assert has_element?(view, "#outcome", "Window confirmed")
      assert has_element?(view, "#book-the-crew")
      assert has_element?(view, "#nav-crews-count-2", "2")
      assert has_element?(view, "#answered-today", "KO-0095")
      refute has_element?(view, "#waiting-KO-0095")

      assert has_element?(
               view,
               "#inbox-empty",
               "Nothing to answer. New orders appear here, with 4 working hours to answer."
             )
    end

    test "a window confirmed here is the page's answer at the time the page shows", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")

      view |> element("#confirm") |> render_click()

      assert %{rows: [[confirmed_at]]} =
               KestrowFieldService.Repo.query!(
                 "SELECT occurred_at FROM eh_os_contract_events WHERE type = $1 AND payload->>'order_id' = $2",
                 ["kestrow-field-service.orders.window_confirmed", Story.order_id(95)]
               )

      # The log keeps a UTC time without its zone, to the microsecond.
      confirmed_at = DateTime.from_naive!(confirmed_at, "Etc/UTC")
      assert DateTime.compare(confirmed_at, Story.present(:full)) == :eq
    end

    test "the answer given here celebrates once; chosen again, or opened later, it is drawn still",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")

      view |> element("#confirm") |> render_click()

      assert celebrating?(view)

      view |> element("#answered-KO-0095") |> render_click()

      assert has_element?(view, "#outcome", "Window confirmed")
      assert still?(view)

      {:ok, later, _html} = live(conn, ~p"/inbox?order=KO-0095")

      assert has_element?(later, "#outcome", "Window confirmed")
      assert still?(later)
    end

    test "another window proposed here is agreed at once: Sales sees it confirmed by the planner",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")

      view |> element("#propose") |> render_click()

      view
      |> form("#proposal", window: %{window_from: "2027-01-04", window_to: "2027-01-05"})
      |> render_submit()

      assert has_element?(view, "#outcome", "Window confirmed")
      assert celebrating?(view)
      assert has_element?(view, "#answered-today", "KO-0095")
      refute has_element?(view, "#waiting-for-customer", "KO-0095")

      order = Enum.find(board(), &(&1.order_reference == "KO-0095"))
      assert order.status == :window_confirmed
      assert {order.confirmed_from, order.confirmed_to} == {~D[2027-01-04], ~D[2027-01-05]}
      assert order.window_confirmed_by == "rachel"
    end

    test "a proposal sent another way waits for the customer, and the planner confirms it later",
         %{conn: conn} do
      propose_elsewhere("KO-0095", "2027-01-04", "2027-01-05")
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")

      assert has_element?(view, "#waiting-for-customer", "KO-0095")
      assert has_element?(view, "#outcome", "Window proposed")

      view |> element("#agree", "Customer agreed: confirm Mon 4 – Tue 5 Jan") |> render_click()

      assert has_element?(view, "#outcome", "Window confirmed")
      assert celebrating?(view)
      refute has_element?(view, "#waiting-for-customer", "KO-0095")
    end

    test "a proposal starting on a weekend is refused as it is chosen, and never sent",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")
      view |> element("#propose") |> render_click()

      sunday = %{window_from: "2027-02-14", window_to: "2027-02-25"}
      view |> form("#proposal", window: sunday) |> render_change()

      assert has_element?(
               view,
               "#proposal-off-day",
               "Sun 14 Feb is a weekend: a window starts on a working day."
             )

      assert has_element?(view, "#send[disabled]")

      view |> form("#proposal", window: sunday) |> render_submit()
      assert has_element?(view, "#waiting-KO-0095")
    end

    test "a proposal past two weeks is refused in one plain sentence", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")

      view |> element("#propose") |> render_click()

      view
      |> form("#proposal", window: %{window_from: "2027-01-04", window_to: "2027-01-29"})
      |> render_submit()

      assert has_element?(view, "#refusal", "A window is at most two weeks")
      assert has_element?(view, "#waiting-KO-0095")
    end

    test "an order answered elsewhere a moment ago is refused, and the page shows its answer", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")
      answer_elsewhere("KO-0095")

      view |> element("#confirm") |> render_click()

      assert has_element?(view, "#refusal", "Someone answered this order a moment ago.")
      assert has_element?(view, "#outcome", "Window confirmed")
      assert still?(view)
    end

    test "a new order from Sales drops in at the top at once, without waiting for the next look",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox")
      hand_over(conn)

      assert view |> element("#waiting-count") |> render() =~ ~r/>\s*2\s*</
      assert has_element?(view, ".inbox-row.arrive", "Harrow Build Ltd")
    end

    test "the sidebar's count glows once when an order arrives, and is plain before and after",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0095")
      assert has_element?(view, "#nav-inbox-count-1")
      refute has_element?(view, "#nav-inbox-count-1.pulse-once")

      hand_over(conn)
      assert has_element?(view, "#nav-inbox-count-2.pulse-once")

      send(view.pid, :refresh)
      assert has_element?(view, "#nav-inbox-count-2.pulse-once")

      view |> element("#confirm") |> render_click()
      assert has_element?(view, "#nav-inbox-count-1")
      refute has_element?(view, "#nav-inbox-count-1.pulse-once")
    end

    test "an order heard of that cannot be read yet leaves the inbox as it was", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/inbox")

      send(view.pid, {:order_accepted, Ecto.UUID.generate()})

      assert view |> element("#waiting-count") |> render() =~ ~r/>\s*1\s*</
      refute has_element?(view, ".inbox-row.arrive")
    end

    # KO-0096 is the next order handed over; the page is opened at `now`.
    test "the countdown stands still after 17:00, and runs again at 09:00", %{conn: conn} do
      # Tuesday 1 December at 15:00: two working hours that day, two the next morning.
      hand_over(conn, ~U[2026-12-01 15:00:00Z])

      assert countdown(conn, ~U[2026-12-01 20:00:00Z]) ==
               {"2:00:00", "left · due 11:00 Wed 2 Dec", "50.00", "due 11:00 Wed 2 Dec",
                [
                  [~U[2026-12-01 15:00:00Z], ~U[2026-12-01 17:00:00Z]],
                  [~U[2026-12-02 09:00:00Z], ~U[2026-12-02 11:00:00Z]]
                ]}
    end

    test "the countdown stands still over a weekend", %{conn: conn} do
      # Friday 4 December at 16:00: one working hour that day, three on Monday.
      hand_over(conn, ~U[2026-12-04 16:00:00Z])

      assert countdown(conn, ~U[2026-12-05 12:00:00Z]) ==
               {"3:00:00", "left · due 12:00 Mon 7 Dec", "75.00", "due 12:00 Mon 7 Dec",
                [
                  [~U[2026-12-04 16:00:00Z], ~U[2026-12-04 17:00:00Z]],
                  [~U[2026-12-07 09:00:00Z], ~U[2026-12-07 12:00:00Z]]
                ]}
    end

    test "the countdown stands still on a bank holiday", %{conn: conn} do
      # Thursday 24 December at 16:00; Christmas, the weekend and Boxing Day's Monday off.
      hand_over(conn, ~U[2026-12-24 16:00:00Z])

      assert countdown(conn, ~U[2026-12-28 10:00:00Z]) ==
               {"3:00:00", "left · due 12:00 Tue 29 Dec", "75.00", "due 12:00 Tue 29 Dec",
                [
                  [~U[2026-12-24 16:00:00Z], ~U[2026-12-24 17:00:00Z]],
                  [~U[2026-12-29 09:00:00Z], ~U[2026-12-29 12:00:00Z]]
                ]}
    end
  end

  describe "who may open it" do
    test "the warehouse goes to its kits", %{conn: conn} do
      conn = sign_in_as(conn, :warehouse, "andy")

      assert {:error, {:redirect, %{to: "/kitting"}}} = live(conn, ~p"/inbox")
    end

    test "a visitor is sent to sign in through EHOS" do
      conn = build_conn() |> put_req_header("accept", "text/html") |> get(~p"/inbox")

      assert redirected_to(conn, 302) == "/auth/ehos/sign-in?return_to=%2Finbox"
    end
  end

  defp propose_elsewhere(reference, from, to) do
    order = Enum.find(board(), &(&1.order_reference == reference))
    other_planner = {"u-other-planner", capabilities(:planner)}

    accepted!(
      command(build_conn(), other_planner, "propose_window", %{
        order_id: order.order_id,
        window_from: from,
        window_to: to
      })
    )
  end

  defp answer_elsewhere(reference) do
    order = Enum.find(board(), &(&1.order_reference == reference))
    other_planner = {"u-other-planner", capabilities(:planner)}

    accepted!(
      command(build_conn(), other_planner, "confirm_window", %{
        order_id: order.order_id,
        window_from: Date.to_iso8601(order.requested_from),
        window_to: Date.to_iso8601(order.requested_from)
      })
    )
  end

  # The disc glows, the check draws itself and the promise bar seals.
  defp celebrating?(view) do
    has_element?(view, "#outcome-disc.pulse-once") and
      has_element?(view, "#outcome path.check-draw") and
      view |> element("#outcome-seal") |> render() =~ "kfs-seal"
  end

  # None of the three moves: the disc, the check and the bar are drawn as they end.
  defp still?(view) do
    not has_element?(view, "#outcome-disc.pulse-once") and
      not has_element?(view, "#outcome path.check-draw") and
      not (view |> element("#outcome-seal") |> render() =~ "kfs-seal")
  end

  # Sales hands an order over at `at`, the story's present unless a test names another: the
  # test's time moves there, and the order's reactions run then too.
  defp hand_over(conn, at \\ Story.present(:full)) do
    now(at)
    sales = {"u-sales", ["kestrow-field-service.accept_order"]}
    accepted!(command(conn |> recycle(), sales, "accept_order", build(:sales_order)))
    drain()
  end

  # KO-0096's countdown with the page opened at `now`: its clock, the line under it, the share of
  # the bar left, the row's due time, and the working periods the page ticks through.
  defp countdown(conn, now) do
    now(now)
    {:ok, view, _html} = live(conn, ~p"/inbox?order=KO-0096")
    decision = view |> element("#countdown") |> render() |> LazyHTML.from_fragment()
    row = view |> element("#waiting-KO-0096") |> render() |> LazyHTML.from_fragment()

    periods =
      for [start, stop] <-
            decision |> LazyHTML.attribute("data-periods") |> hd() |> Jason.decode!(),
          do: [utc(start), utc(stop)]

    {text(decision, "[data-clock]"), text(decision, ".cap"), width(decision),
     row |> text(".cap") |> String.replace(~r/\s+/, " "), periods}
  end

  # The answer's record as the page shows it: the share, and how many of how many.
  defp record(view) do
    html = view |> element("#answer-record .num") |> render() |> LazyHTML.from_fragment()
    count = text(html, ".t3")
    {html |> text(".num") |> String.replace_suffix(count, ""), count}
  end

  defp utc(ms), do: ms |> DateTime.from_unix!(:millisecond) |> DateTime.truncate(:second)

  defp text(html, selector),
    do: html |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim()

  defp width(html) do
    [style] = html |> LazyHTML.query("[data-bar]") |> LazyHTML.attribute("style")
    [_all, width] = Regex.run(~r/width: ([0-9.]+)%/, style)
    width
  end

  defp board do
    actor = EhOsContract.Actor.credential("u-test", capabilities(:planner))

    {:ok, board} =
      EhOsContract.call({:query, "kestrow-field-service.schedule_board"}, %{}, actor: actor)

    board
  end
end
