defmodule FieldServiceWeb.ShellTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use FieldServiceWeb.ConnCase, async: false
  use EhosContract.Auth.Testing

  import Phoenix.LiveViewTest
  import FieldServiceWeb.Pages

  setup do
    seed!()
    :ok
  end

  test "the planner's sidebar names the person, their role, and the planner's pages", %{
    conn: conn
  } do
    stub_people([%{id: "rachel", email: "rachel@kestrow.example", name: "Rachel Hirst"}])
    {:ok, view, _html} = live(sign_in_as(conn, :planner, "rachel"), ~p"/schedule")

    assert has_element?(view, ".brand-name", "Field Service")
    assert has_element?(view, "#who", "Rachel Hirst")
    assert has_element?(view, "#who", "Planner")
    assert has_element?(view, "nav a", "Crew load")
    assert has_element?(view, "#nav-inbox-count-1", "1")
    assert has_element?(view, "#nav-crews", "Book crews")
    assert has_element?(view, "#nav-crews-count-1", "1")
    refute has_element?(view, "#nav-inbox-count-1.pulse-once")
    assert has_element?(view, "button[aria-label='Switch theme']")
    assert has_element?(view, "#sign-out")
  end

  test "the warehouse's sidebar holds its kits and stock, and says what is the planner's", %{
    conn: conn
  } do
    {:ok, view, _html} = live(sign_in_as(conn, :warehouse, "andy"), ~p"/kitting")

    assert has_element?(view, "nav a", "Stock counts")
    refute has_element?(view, "nav a", "Schedule")
    assert has_element?(view, "button[aria-label='Switch theme']")
    assert render(view) =~ "Orders, crews and windows belong to the planner."
  end

  test "a page of the shell leaves the root layout's top bar out", %{conn: conn} do
    html = conn |> sign_in_as(:planner, "rachel") |> get(~p"/schedule") |> html_response(200)

    refute html =~ ~s(id="sign-in-or-out")
  end
end
