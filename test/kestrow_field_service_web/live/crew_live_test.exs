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

  describe "booking a crew" do
    test "ranks who can take the window and says why the others cannot", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/orders/KO-0088/crew")

      assert has_element?(view, "#suitable-line", "3 of 8 can take it · 3 of them in the North")
      assert has_element?(view, ".crew-row", "Dan Whitfield")
      assert has_element?(view, ".state-err", "Certificate ends 4 Dec")
      assert has_element?(view, ".state-err", "Booked on KO-0099")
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

    test "Crews opens the first confirmed order still waiting for a crew", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/crews")

      assert has_element?(view, "h1", "Book a crew for Lune Street Offices")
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
end
