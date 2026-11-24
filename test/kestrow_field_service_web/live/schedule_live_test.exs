defmodule KestrowFieldServiceWeb.ScheduleLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  describe "the schedule" do
    test "draws every open order, notes only the exceptions", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schedule")

      assert has_element?(view, "#schedule-counts", "16")
      assert has_element?(view, "#row-KO-0090 .sg-note", "kit 1 day late")
      assert has_element?(view, "#row-KO-0092 .sg-note", "1 day spare")
      assert has_element?(view, "#row-KO-0087 .sg-note", "site not ready · moved")
      assert has_element?(view, "#row-KO-0086 .sg-note", "8.6 h days")
      assert has_element?(view, "#row-KO-0085 .sg-note", "Priya’s FD ends 4 Dec")
      assert has_element?(view, "#row-KO-0088", "No crew")
      refute has_element?(view, "#row-KO-0091 .sg-note")
      assert has_element?(view, "#not-yet-confirmed")
      assert has_element?(view, "#row-KO-0095 .hatch-soft")
    end

    test "a region keeps its own orders", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schedule")

      view |> element("#region-midlands") |> render_click()

      assert has_element?(view, "#row-KO-0087")
      refute has_element?(view, "#row-KO-0091")
    end

    test "a row's reference opens the order's timeline", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schedule")

      assert has_element?(view, ~s|#row-KO-0092 a[href="/orders/KO-0092/timeline"]|)
    end
  end

  test "the warehouse goes to its kits", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/kitting"}}} =
             live(sign_in_as(conn, :warehouse, "andy"), ~p"/schedule")
  end
end
