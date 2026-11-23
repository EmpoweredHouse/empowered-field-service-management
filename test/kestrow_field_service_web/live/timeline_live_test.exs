defmodule KestrowFieldServiceWeb.TimelineLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  describe "an order's timeline" do
    test "shows each stage planned against reached, what holds it, and its promises", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0092/timeline")

      assert has_element?(view, "h1", "Irwell Wharf apartments")
      assert has_element?(view, ".sub", "direct order")
      assert has_element?(view, "#stage-received", "Reached")
      assert has_element?(view, "#stage-kitted", "Expected Thu 3 Dec")
      assert has_element?(view, "#stage-scheduled", "booked 3 weeks ahead")
      assert has_element?(view, "#stage-installed", "Planned by Fri 11 Dec")
      assert has_element?(view, "#holding", "1 working day spare")
      assert has_element?(view, "#holding", "Electric strike")
      assert has_element?(view, "#promise-answer", "Kept")
      assert has_element?(view, "#promise-installed", "from Mon 7 Dec")
    end

    test "rescheduling the window for late parts moves it", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0092/timeline")

      view |> element("#reschedule-open") |> render_click()

      view
      |> form("#reschedule",
        window: %{window_from: "2026-12-14", window_to: "2026-12-18", reason: "parts_late"}
      )
      |> render_submit()

      assert has_element?(view, ".sub", "Mon 14 – Fri 18 Dec")
    end

    test "an order the board does not know says so", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0000/timeline")

      assert has_element?(view, "#not-found", "No order KO-0000")
    end
  end
end
