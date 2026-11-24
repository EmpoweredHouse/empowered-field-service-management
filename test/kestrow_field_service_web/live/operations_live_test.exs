defmodule KestrowFieldServiceWeb.OperationsLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  alias KestrowFieldService.Seed.Story

  setup %{conn: conn} = tags do
    if !tags[:empty_log], do: seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  test "the twelve weeks' figures are the log's: the story's", %{conn: conn} do
    Mox.stub(KestrowFieldService.ClockMock, :now, fn -> Story.present(:full) end)
    {:ok, view, _html} = live(conn, ~p"/operations")

    assert tiles(view) == [
             {"Answered within 4 working hours", "100%", "13 of 13"},
             # KO-0087's window, rescheduled when its site was not ready.
             {"Installed in the window", "0%", "0 of 1 windows"},
             {"Kit ready by the start", "100%", "1 of 1 starts"},
             # Not counted yet (docs/pages.md, "Data the contracts do not keep").
             {"Site not ready", "0 visits", "0 crew-days lost"}
           ]

    assert zones(view) == ["Last 12 weeks", "Now", "Firm", "Forecast"]
    assert has_element?(view, ".op-tile polyline")
  end

  @tag :empty_log
  test "on an empty log the twelve weeks' figures count nothing", %{conn: conn} do
    Mox.stub(KestrowFieldService.ClockMock, :now, fn -> ~U[2026-11-24 10:00:00Z] end)
    {:ok, view, _html} = live(conn, ~p"/operations")

    assert tiles(view) == [
             {"Answered within 4 working hours", "–", "No answers in this range"},
             {"Installed in the window", "–", "No windows ended in this range"},
             {"Kit ready by the start", "–", "No starts in this range"},
             {"Site not ready", "0 visits", "0 crew-days lost"}
           ]

    assert zones(view) == ["Last 12 weeks", "Now", "Firm", "Forecast"]
    # A share of nothing draws no line either.
    refute has_element?(view, ".op-tile polyline")
  end

  test "the decisions of the week, the orders at risk and where the open orders stand", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, ~p"/operations")

    assert has_element?(view, "#decisions", "Renew Priya Nair’s fire door certificate")
    assert has_element?(view, "#at-risk", "orders at risk")
    assert has_element?(view, "#stages", "Where the 16 open orders stand")
    assert has_element?(view, "#stages", "KO-0088 · no crew")
  end

  test "four weeks back narrows the range", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/operations?range=4w2w")

    assert has_element?(view, "#range-pick", "4 weeks back · 2 ahead")
    assert zones(view) == ["Last 4 weeks", "Now", "Firm", "Forecast"]
  end

  test "the warehouse goes to its kits", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/kitting"}}} =
             live(sign_in_as(conn, :warehouse, "andy"), ~p"/operations")
  end

  # Each figure's tile as the page shows it: its label, its value and the line under it.
  defp tiles(view) do
    html = view |> render() |> LazyHTML.from_document()

    for tile <- LazyHTML.query(html, ".op-tile") do
      {text(tile, ".eyebrow"), text(tile, ".h3"), text(tile, ".cap")}
    end
  end

  # The names over the utilisation chart's stretches of weeks.
  defp zones(view) do
    html = view |> element("#utilisation") |> render() |> LazyHTML.from_fragment()
    for zone <- LazyHTML.query(html, ".op-axis.eyebrow"), do: LazyHTML.text(zone)
  end

  defp text(html, selector),
    do: html |> LazyHTML.query(selector) |> LazyHTML.text() |> String.trim()
end
