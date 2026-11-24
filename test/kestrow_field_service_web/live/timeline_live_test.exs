defmodule KestrowFieldServiceWeb.TimelineLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Api, only: [command: 4]
  import KestrowFieldServiceWeb.Pages

  alias KestrowFieldService.Seed.Story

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
      assert has_element?(view, "#nav-crews-count-2", "2")
    end

    test "a window only proposed is called so, and a long axis labels only the weeks that fit",
         %{conn: conn} do
      token = credential("u-other-planner", capabilities(:planner))

      accepted!(
        command(build_conn(), token, "propose_window", %{
          order_id: Story.order_id(95),
          window_from: "2027-02-15",
          window_to: "2027-02-25"
        })
      )

      {:ok, view, _html} = live(conn, ~p"/orders/KO-0095/timeline")

      assert render(view) =~ ~r/proposed window\s+<span class="strong">Mon 15 – Thu 25 Feb</
      lefts = view |> render() |> week_lefts()

      assert length(lefts) >= 4
      assert lefts |> Enum.chunk_every(2, 1, :discard) |> Enum.all?(fn [a, b] -> b - a >= 44 end)
      assert List.last(lefts) + 44 <= 510
    end

    test "an order the board does not know says so", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0000/timeline")

      assert has_element?(view, "#not-found", "No order KO-0000")
    end
  end

  defp week_lefts(html) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(".ot-week")
    |> Enum.map(fn week ->
      [style] = LazyHTML.attribute(week, "style")
      [_all, left] = Regex.run(~r/left: ([\d.]+)px/, style)
      String.to_float(left <> if(String.contains?(left, "."), do: "", else: ".0"))
    end)
  end
end
