defmodule KestrowFieldServiceWeb.CrewLiveTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldServiceWeb.ConnCase, async: false
  use EhOsContract.Auth.Testing

  import Phoenix.LiveViewTest
  import KestrowFieldServiceWeb.Api, only: [command: 4]
  import KestrowFieldServiceWeb.Pages

  setup %{conn: conn} do
    seed!()
    {:ok, conn: sign_in_as(conn, :planner, "rachel")}
  end

  describe "the orders waiting for a crew" do
    test "Book crews lists each confirmed window with no crew, and opens its booking", %{
      conn: conn
    } do
      {:ok, view, _html} = live(conn, ~p"/crews")

      assert has_element?(view, "h1", "Orders waiting for a crew")
      assert has_element?(view, "#nav-crews.on", "Book crews")
      assert has_element?(view, "#nav-crews .count", "1")

      assert has_element?(
               view,
               ~s|#waiting-KO-0088[href="/orders/KO-0088/crew"]|,
               "Ribble Estates Ltd"
             )

      assert has_element?(view, "#waiting-KO-0088", "North")
      assert has_element?(view, "#waiting-KO-0088", "14–16 Dec")
      assert has_element?(view, "#waiting-KO-0088", "40")
      assert rows(view) == ["KO-0088"]
    end

    test "once every window has its crew, the list says so and the count goes", %{conn: conn} do
      {:ok, booking, _html} = live(conn, ~p"/orders/KO-0088/crew")
      booking |> element("#assign") |> render_click()

      {:ok, view, _html} = live(conn, ~p"/crews")

      assert has_element?(view, "#crews-empty", "Every confirmed window has its crew.")
      assert rows(view) == []
      refute has_element?(view, "#nav-crews .count")
    end
  end

  describe "booking a crew" do
    test "ranks who can take the window and says why the others cannot", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")

      assert has_element?(view, "#suitable-line", "3 of 8 can take it · 3 of them in the North")
      assert has_element?(view, ".crew-row", "Dan Whitfield")
      assert has_element?(view, ".state-err", "Certificate ends 4 Dec")
      assert has_element?(view, ".state-err", "Booked on KO-0083")
      assert has_element?(view, ".state-err", "Not a fire door installer")
      assert has_element?(view, "#pair-0", "Dan Whitfield + Joe Barraclough")
      assert has_element?(view, "#assign", "Assign Dan and Joe")
    end

    test "the installer whose certificate ends explains, with a way to renew it", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")

      send(view.pid, :explain)

      assert has_element?(view, ".expand.open", "fire door certificate ends Fri 4 Dec")
    end

    test "assigning the pair books the crew", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")

      view |> element("#assign") |> render_click()

      assert has_element?(
               view,
               "#crew-booked",
               "Dan Whitfield and Joe Barraclough are on KO-0088"
             )

      refute has_element?(view, "#assign")
    end

    test "a booking someone made a moment ago is refused in words", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")
      book_elsewhere("KO-0088", "Dan Whitfield")

      view |> element("#assign") |> render_click()

      assert has_element?(view, "#refusal", "Dan Whitfield is on this crew already.")
    end

    test "recording a renewal puts the installer back on the list", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")
      priya = installer_id("Priya Nair")

      view |> element("#installer-#{priya}") |> render_click()
      view |> element("#renew-#{priya}") |> render_click()
      view |> form("#renewal-#{priya}", renewal: %{valid_until: "2027-12-04"}) |> render_submit()
      settle(view)

      assert has_element?(view, "#suitable-line", "4 of 8 can take it")
    end

    test "the page says where the order stands among those waiting, and leaves them once booked",
         %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")

      assert has_element?(view, ~s|#waiting-position[href="/crews"]|, "1 of 1 waiting for a crew")
      assert has_element?(view, "#nav-crews .count", "1")

      view |> element("#assign") |> render_click()

      assert has_element?(view, "#waiting-position", "None waiting for a crew")
      refute has_element?(view, "#nav-crews .count")
    end

    test "an order the board does not know says so", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0000/crew")

      assert render(view) =~ "No such order"
    end
  end

  test "the warehouse goes to its kits", %{conn: conn} do
    conn = sign_in_as(conn, :warehouse, "andy")

    assert {:error, {:redirect, %{to: "/kitting"}}} = live(conn, ~p"/orders/KO-0088/crew")
  end

  # The ranking follows a command after the commit: the reactions run, then the page asks again.
  defp settle(view) do
    EhOsContract.Testing.drain()
    send(view.pid, :refresh)
    render(view)
  end

  defp book_elsewhere(reference, name) do
    order = Enum.find(query("schedule_board"), &(&1.order_reference == reference))
    token = credential("u-other-planner", capabilities(:planner))

    accepted!(
      command(build_conn(), token, "assign_installer", %{
        order_id: order.order_id,
        installer_id: installer_id(name)
      })
    )

    EhOsContract.Testing.drain()
  end

  defp installer_id(name), do: Enum.find(query("installers"), &(&1.name == name)).installer_id

  defp query(name) do
    actor = EhOsContract.Actor.credential("u-test", capabilities(:planner))
    {:ok, rows} = EhOsContract.call({:query, "kestrow-field-service." <> name}, %{}, actor: actor)
    rows
  end

  defp rows(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#waiting-for-crew a.kit-row")
    |> Enum.map(
      &(&1
        |> LazyHTML.attribute("id")
        |> hd()
        |> String.replace_prefix("waiting-", ""))
    )
  end
end
