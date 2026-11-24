defmodule KestrowFieldServiceWeb.StockLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :warehouse, "andy")}
  end

  test "the warehouse counts a SKU again", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/stock")

    view |> element("#count-DS-LEAF") |> render_click()
    view |> form("#record-DS-LEAF", count: %{on_hand: "42"}) |> render_submit()

    assert view |> element("#stock-DS-LEAF") |> render() =~ ">42<"
  end

  test "a count below zero is refused", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/stock")

    view |> element("#count-DS-LEAF") |> render_click()
    view |> form("#record-DS-LEAF", count: %{on_hand: "-1"}) |> render_submit()

    assert has_element?(view, "#refusal", "A count is never below zero.")
  end

  test "the planner reads the counts without counting", %{conn: conn} do
    {:ok, view, _html} = live(sign_in_as(conn, :planner, "rachel"), ~p"/stock")

    assert has_element?(view, "#stock-DS-LEAF")
    refute has_element?(view, "#count-DS-LEAF")
  end
end
