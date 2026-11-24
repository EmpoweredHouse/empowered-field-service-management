defmodule KestrowFieldServiceWeb.OrderLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  describe "an order" do
    test "shows its stages, window, crew, lines, kit and history", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0087")

      assert has_element?(view, "h1", "Trentside Housing Association")
      assert has_element?(view, ".sub", "from quote KQ-0121")
      # The window moved on 16 November, and its crew, free for the new days, stayed on it.
      assert has_element?(view, "#stages", "Mon 16 Nov")
      assert has_element?(view, "#stages", "crew booked")
      refute has_element?(view, "#stages", "crew booked again")
      assert has_element?(view, "#stages", "planned Thu 3 Dec")
      assert has_element?(view, ".sub", "Meadow Lane Flats, Nottingham NG2")
      assert has_element?(view, "#stages", "not ready")
      assert has_element?(view, "#window-and-crew", "Tue 1 – Thu 3 Dec")
      assert has_element?(view, "#window-and-crew", "Kasia Nowak")
      assert has_element?(view, "#line-1", "FD30S flat entrance doorset")
      assert has_element?(view, "#kit-line", "Kit complete")
      assert has_element?(view, "#feed", "Site not ready: the openings are not ready.")

      assert has_element?(
               view,
               "#feed",
               "Booked Kasia Nowak and Sam Okafor for Tue 1 – Thu 3 Dec."
             )
    end

    test "a direct order names no quote", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0092")

      assert has_element?(view, ".sub", "direct order")
      assert has_element?(view, "#feed", "Taken in as a direct order")
    end

    test "From site keeps the crew's reports", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0087")

      view |> element("#feed-site") |> render_click()

      assert has_element?(view, "#feed", "Site not ready")
      refute has_element?(view, "#feed", "Booked Kasia Nowak")
    end

    test "an order with no report from site yet says so", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0091")

      view |> element("#feed-site") |> render_click()

      assert has_element?(view, "#no-reports")
    end

    test "Spec opens a line's configuration", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0087")

      view |> element("#line-1 button", "Spec") |> render_click()

      assert has_element?(view, "#line-1 .expand.open", "Rating")
    end

    test "rescheduling moves the window, and the history says why", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0091")

      view |> element("#reschedule-open") |> render_click()

      view
      |> form("#reschedule",
        window: %{window_from: "2026-12-07", window_to: "2026-12-11", reason: "customer_request"}
      )
      |> render_submit()

      assert has_element?(view, "#window-and-crew", "Mon 7 – Fri 11 Dec")
      assert has_element?(view, "#feed", "Reason: the customer's request.")
    end

    test "the reschedule's days open the browser's calendar", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0091")

      view |> element("#reschedule-open") |> render_click()

      assert has_element?(view, ~s|#reschedule-from[type="date"][phx-hook$="DatePicker"]|)
      assert has_element?(view, ~s|#reschedule-to[type="date"][phx-hook$="DatePicker"]|)
      refute has_element?(view, ~s|input[type="date"]:not([phx-hook])|)
    end

    test "a window past two weeks is refused in one sentence", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0091")

      view |> element("#reschedule-open") |> render_click()

      view
      |> form("#reschedule",
        window: %{window_from: "2026-12-07", window_to: "2027-01-29", reason: "parts_late"}
      )
      |> render_submit()

      assert has_element?(view, "#reschedule-refusal", "A window is at most two weeks")
    end

    test "a window starting on a weekend, or ending on a bank holiday, is refused as it is chosen",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0091")
      view |> element("#reschedule-open") |> render_click()

      weekend = %{window_from: "2026-12-12", window_to: "2026-12-18", reason: "parts_late"}
      view |> form("#reschedule", window: weekend) |> render_change()

      assert has_element?(
               view,
               "#reschedule-off-day",
               "Sat 12 Dec is a weekend: a window starts on a working day."
             )

      assert has_element?(view, "#reschedule-send[disabled]")

      view |> form("#reschedule", window: weekend) |> render_submit()
      assert has_element?(view, "#window-and-crew", "Mon 30 Nov – Fri 4 Dec")

      holiday = %{window_from: "2026-12-21", window_to: "2026-12-28", reason: "parts_late"}
      view |> form("#reschedule", window: holiday) |> render_change()

      assert has_element?(
               view,
               "#reschedule-off-day",
               "Mon 28 Dec is a bank holiday: a window ends on a working day."
             )
    end

    test "an order the board does not know says so", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0000")

      assert has_element?(view, "#not-found", "No order KO-0000")
    end
  end
end
