defmodule KestrowFieldServiceWeb.LoadLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  alias KestrowFieldService.Seed.Story

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  describe "by installer" do
    test "shows each installer's days, and the work nobody is on yet", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load")

      assert has_element?(view, ".hm-row", "Priya Nair")
      assert has_element?(view, ".hm-row .eyebrow", "FD ends 4 Dec")
      assert has_element?(view, ".hm-x")
      assert has_element?(view, "#pairs-row", "FD pairs not booked")
      assert has_element?(view, "#no-crew-row .hm-span-risk", "0088")
    end

    test "a day opens beside its cell, and closes again", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load")

      [id | _] =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("button.hm-l4")
        |> Enum.map(&hd(LazyHTML.attribute(&1, "id")))

      view |> element("##{id}") |> render_click()
      assert has_element?(view, "#day-pop", "Overtime")

      view |> element("#day-pop button[aria-label='Close the day']") |> render_click()
      refute has_element?(view, "#day-pop")
    end
  end

  describe "by installer, the weeks moved" do
    # Wednesday 25 November: the weeks start on Monday 30 November, the first two of them firm.
    setup do
      Mox.stub(KestrowFieldService.ClockMock, :now, fn -> Story.present(:full) end)
      :ok
    end

    test "move on two weeks and back to today, the firm share staying today's", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load")
      firm = firm_shares(view)
      assert has_element?(view, "#weeks-today.on")
      assert has_element?(view, ~s|[title^="Firm:"]|, "w/c 30 Nov")

      view |> element("#weeks-forward") |> render_click()
      assert_patch(view, "/load?from=2026-12-14")

      assert has_element?(view, "#heatmap", "w/c 14 Dec")
      refute has_element?(view, "#heatmap", "w/c 30 Nov")
      refute has_element?(view, ~s|[title^="Firm:"]|)
      assert firm_shares(view) == firm

      view |> element("#weeks-today") |> render_click()
      assert_patch(view, "/load")
      assert has_element?(view, ~s|[title^="Firm:"]|, "w/c 30 Nov")
    end

    test "back two weeks, the firm weeks are the later ones on the axis", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load")
      firm = firm_shares(view)

      {:ok, view, _html} = live(conn, ~p"/load?from=2026-11-16")

      assert has_element?(view, ~s|[title^="Booked:"]|, "w/c 16 Nov")
      assert has_element?(view, ~s|[title^="Booked:"]|, "w/c 23 Nov")
      assert has_element?(view, ~s|[title^="Firm:"]|, "w/c 30 Nov")
      assert has_element?(view, ~s|[title^="Firm:"]|, "w/c 7 Dec")
      assert has_element?(view, ~s|[title^="Forecast:"]|, "w/c 14 Dec")
      assert has_element?(view, ".hm-gap-firm")
      assert firm_shares(view) == firm
    end

    test "on past the firm weeks, no gap marks their end", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load?from=2026-12-14")

      refute has_element?(view, ".hm-gap-firm")
    end
  end

  describe "capacity" do
    test "draws fire door capacity, the drop when a certificate ends, and the decision", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/load/capacity")

      assert has_element?(view, "#drop", "Priya's certificate ends")
      assert has_element?(view, "#decision", "Renew Priya's fire door certificate")
      assert has_element?(view, "#renewals", "Priya Nair")
      assert has_element?(view, "#holders", "3 → 2")
    end

    test "Security draws the pairs who hold both", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load/capacity?set=security")

      assert has_element?(
               view,
               "#holders",
               "Electric locks need SD and EL: only Gareth and Liam hold both."
             )

      assert has_element?(
               view,
               "#capacity",
               "Every security job is a direct order with electric locks."
             )

      assert has_element?(view, "#decision", "Renew Priya")
      assert has_element?(view, "#capacity", "No pair in w/c 21 Dec: Liam is off.")
    end

    test "recording the renewal takes the drop away", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load/capacity")

      view |> element("#record-renewal") |> render_click()
      view |> form("#renewal", renewal: %{valid_until: "2027-12-04"}) |> render_submit()

      refute has_element?(view, "#drop")
    end
  end

  describe "region and risk" do
    test "lists the work at risk with its action, and the check-calls", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load/region")

      assert has_element?(view, "#risk-KO-0090", "Kit late")
      assert has_element?(view, "#risk-KO-0090", "The FD30 door leaves arrive")
      assert has_element?(view, "#risk-KO-0088", "No crew")
      assert has_element?(view, "#risk-KO-0088", "are free and hold what it needs")
      assert has_element?(view, "#travel", "Crew")
      assert has_element?(view, "#check-calls .chk")
    end

    test "a check-call is ticked on the page", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/load/region")

      [call | _] =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#check-calls .chk")
        |> Enum.map(&hd(LazyHTML.attribute(&1, "id")))

      view |> element("##{call}") |> render_click()

      assert has_element?(view, "##{call}.chk-on")
    end
  end

  defp firm_shares(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(".hm-pct")
    |> Enum.map(&LazyHTML.text/1)
  end
end
