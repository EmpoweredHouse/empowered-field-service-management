defmodule FieldServiceWeb.PageControllerTest do
  use FieldServiceWeb.ConnCase, async: true

  test "the application's address leads to the inbox", %{conn: conn} do
    assert conn |> get(~p"/") |> redirected_to(302) == ~p"/inbox"
  end
end
