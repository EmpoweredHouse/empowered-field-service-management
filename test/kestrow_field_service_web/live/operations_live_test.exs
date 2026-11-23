defmodule KestrowFieldServiceWeb.OperationsLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  test "the twelve weeks' figures are the demo's history, labelled so", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/operations")

    assert has_element?(view, "#tile-1", "96%")
    assert has_element?(view, "#tile-1", "52 of 54")
    assert has_element?(view, "#tile-2", "45 of 49 windows")
    assert has_element?(view, "#tile-3", "46 of 49 starts")
    assert has_element?(view, "#tile-4", "3 visits")
    assert has_element?(view, "#utilisation", "Last 12 weeks · demo data")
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

  test "four weeks back narrows the figures", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/operations?range=4w2w")

    assert has_element?(view, "#range-pick", "4 weeks back · 2 ahead")
    assert has_element?(view, "#utilisation", "Last 4 weeks")
  end

  test "the warehouse goes to its kits", %{conn: conn} do
    assert {:error, {:redirect, %{to: "/kitting"}}} =
             live(sign_in_as(conn, :warehouse, "andy"), ~p"/operations")
  end
end
