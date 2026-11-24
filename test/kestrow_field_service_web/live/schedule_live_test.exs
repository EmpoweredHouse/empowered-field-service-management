defmodule KestrowFieldServiceWeb.ScheduleLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  alias KestrowFieldService.Seed.Story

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

  describe "the axis, moved" do
    # Wednesday 25 November: the axis starts on Monday 16 November, the firm two weeks from 30.
    setup do
      Mox.stub(KestrowFieldService.ClockMock, :now, fn -> Story.present(:full) end)
      :ok
    end

    test "moves on two weeks, keeps the region, and goes back to today", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/schedule?region=north")
      assert has_element?(view, "#weeks-today.on")

      view |> element("#weeks-forward") |> render_click()
      assert_patch(view, "/schedule?from=2026-11-30&region=north")
      refute has_element?(view, "#weeks-today.on")

      assert has_element?(
               view,
               ~s|#region-midlands[href="/schedule?from=2026-11-30&region=midlands"]|
             )

      view |> element("#weeks-back") |> render_click()
      assert_patch(view, "/schedule?region=north")

      view |> element("#weeks-back") |> render_click()
      assert_patch(view, "/schedule?from=2026-11-02&region=north")

      view |> element("#weeks-today") |> render_click()
      assert_patch(view, "/schedule?region=north")
    end

    test "today and the firm weeks stay where they are, off the axis once it moves", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/schedule")
      assert has_element?(view, "#today-badge")
      assert has_element?(view, "#today-line")
      assert band(view) == "left: 140px; width: 138px;"

      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-12-02")
      refute has_element?(view, "#today-badge")
      refute has_element?(view, "#today-line")
      assert band(view) == "left: 0px; width: 138px;"

      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-12-07")
      assert band(view) == "left: 0px; width: 68px;"
      assert has_element?(view, "#forecast-label[style*='left: 76px;']")

      {:ok, view, _html} = live(conn, ~p"/schedule?from=2027-01-04")
      refute has_element?(view, "#firm-band")
      assert has_element?(view, "#forecast-label[style*='left: 6px;']")

      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-09-28")
      refute has_element?(view, "#forecast-label")
    end

    test "a window that runs off the axis is cut square at its edge, and one off it is not drawn",
         %{conn: conn} do
      # KO-0093's window is Mon 18 – Mon 25 January; KO-0080's Tue 19 – Thu 21 January.
      {:ok, view, _html} = live(conn, ~p"/schedule?from=2027-01-25")

      assert window(view, "KO-0093") =~ "left: 0px; width: 12px;"
      assert window(view, "KO-0093") =~ "border-radius: 0px 4px 4px 0px;"
      refute has_element?(view, ~s|#row-KO-0080 .sg-bar[title^="Window"]|)
    end

    test "a note keeps to its window: past the axis's end with it, gone with it", %{conn: conn} do
      # KO-0090's window is Mon 7 – Fri 11 December, its kit a day late.
      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-09-28")
      assert has_element?(view, "#row-KO-0090 .sg-note[style*='left: 774px;']", "kit 1 day late")

      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-12-14")
      refute has_element?(view, "#row-KO-0090 .sg-note")
    end

    test "what happened before the axis is not pinned to its edge", %{conn: conn} do
      # KO-0087's site was not ready on its first window, 16 November; KO-0089's crew reached
      # site on 23 November.
      {:ok, view, _html} = live(conn, ~p"/schedule")
      assert has_element?(view, ~s|#row-KO-0087 .sg-bar[title^="Site not ready"]|)
      assert has_element?(view, ~s|#row-KO-0089 .sg-bar[title^="Crew on site"]|)

      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-11-30")
      refute has_element?(view, ~s|#row-KO-0087 .sg-bar[title^="Site not ready"]|)
      refute has_element?(view, ~s|#row-KO-0089 .sg-bar[title^="Crew on site"]|)
    end

    test "an unready kit's line starts at today, cut at the axis's edge when today is off it",
         %{conn: conn} do
      # KO-0082's kit waits for a leaf due on 10 December.
      {:ok, view, _html} = live(conn, ~p"/schedule?from=2026-11-30")

      assert kit(view, "KO-0082") == [
               "left: 0px; width: 124px; top: 15.5px; height: 3px; border-radius: 0px 2px 2px 0px; background: var(--load-1);"
             ]
    end
  end

  test "the warehouse goes to its kits", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/kitting"}}} =
             live(sign_in_as(conn, :warehouse, "andy"), ~p"/schedule")
  end

  # The firm band's place: its left edge and width.
  defp band(view) do
    [style] = styles(view, "#firm-band")
    Regex.run(~r/left: -?\d+px; width: \d+px;/, style) |> hd()
  end

  defp window(view, reference) do
    [style] = styles(view, ~s|#row-#{reference} .sg-bar[title^="Window"]|)
    style
  end

  defp kit(view, reference) do
    view
    |> styles("#row-#{reference} .sg-bar")
    |> Enum.filter(&(&1 =~ "height: 3px;"))
    |> Enum.map(&String.replace(&1, ~r/ --i: \d+;$/, ""))
  end

  defp styles(view, selector) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> Enum.map(&hd(LazyHTML.attribute(&1, "style")))
  end
end
