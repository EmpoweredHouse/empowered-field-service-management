defmodule KestrowFieldServiceWeb.KittingLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :warehouse, "andy")}
  end

  describe "the kits" do
    test "late and tight kits need attention, the others count their spare days", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/kitting")

      assert has_element?(view, "#group-needs-attention #kit-KO-0090", "1 day late")
      assert has_element?(view, "#group-needs-attention #kit-KO-0092", "Tight · 1")
      assert has_element?(view, "#kit-KO-0086", "To pick")
      assert has_element?(view, "#group-no-window-yet #kit-KO-0095")
      refute has_element?(view, "#kit-KO-0089")
      assert has_element?(view, "#nav-inbox") == false
      assert has_element?(view, "#kit", "KO-0090")
      assert has_element?(view, "#kit-note", "a day after the crew starts")

      starts =
        view
        |> render()
        |> LazyHTML.from_fragment()
        |> LazyHTML.query("#group-by-the-crew-s-first-day .kit-row")
        |> Enum.map(&hd(LazyHTML.attribute(&1, "id")))

      assert Enum.find_index(starts, &(&1 == "kit-KO-0085")) <
               Enum.find_index(starts, &(&1 == "kit-KO-0086"))
    end

    test "Attention filters the list to the late and tight kits", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/kitting")

      view |> element("#show-attention") |> render_click()

      assert has_element?(view, "#kit-KO-0090")
      refute has_element?(view, "#kit-KO-0086")
    end

    test "marking every line of a kit to pick in stock completes it", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/kitting?kit=KO-0086")

      for sku <- skus(view, "Mark in stock") do
        view |> element("#mark-#{sku}") |> render_click()
      end

      assert has_element?(view, "#kit-complete", "Kit complete")
      assert has_element?(view, "#kit-KO-0086 .state", "Ready")
    end

    test "a line to order is marked ordered with the supplier's day", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/kitting?kit=KO-0095")
      [sku | _] = skus(view, "Mark ordered")

      view |> element("#mark-#{sku}") |> render_click()
      view |> form("#order-#{sku}", line: %{expected_on: "2026-12-04"}) |> render_submit()

      assert has_element?(view, "#line-#{sku}", "expected Fri 4 Dec")
    end

    test "a line received from the supplier turns ready", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/kitting?kit=KO-0090")
      [sku | _] = skus(view, "Mark received")

      view |> element("#mark-#{sku}") |> render_click()

      assert has_element?(view, "#line-#{sku}", "Received")
    end
  end

  describe "who may open it" do
    test "the planner sees the kits, without the warehouse's marks", %{conn: conn} do
      {:ok, view, _html} = live(sign_in_as(conn, :planner, "rachel"), ~p"/kitting?kit=KO-0086")

      assert has_element?(view, "#kit", "KO-0086")
      refute has_element?(view, "button[id^=mark-]")
    end

    test "an installer goes to their access", %{conn: conn} do
      assert {:error, {:redirect, %{to: "/access"}}} =
               live(sign_in_as(conn, :installer, "kasia"), ~p"/kitting")
    end
  end

  defp skus(view, action) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("button[id^=mark-]")
    |> Enum.filter(&(LazyHTML.text(&1) |> String.trim() == action))
    |> Enum.map(&(LazyHTML.attribute(&1, "id") |> hd() |> String.replace_prefix("mark-", "")))
  end
end
