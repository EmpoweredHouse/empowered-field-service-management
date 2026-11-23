defmodule KestrowFieldService.Fulfilment.CrewTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Fulfilment.Crew

  @required [:fire_door_installer]
  @from ~D[2027-01-12]
  @to ~D[2027-01-13]

  test "a free, qualified installer suits the crew" do
    assert Crew.fit(installer(), @required, @from, @to, "order-1") == :suitable
  end

  test "an installer already on the crew is on it" do
    on_it = installer(bookings: %{"order-1" => {@from, @to}})
    assert Crew.fit(on_it, @required, @from, @to, "order-1") == :on_the_crew
  end

  test "a crew member whose leave was recorded after the booking shows the conflict" do
    on_leave = installer(bookings: %{"order-1" => {@from, @to}}, unavailable: [{@to, @to}])
    assert Crew.fit(on_leave, @required, @from, @to, "order-1") == :unavailable
  end

  test "a crew member whose certificate ends inside the window shows it" do
    expiring =
      installer(
        bookings: %{"order-1" => {@from, @to}},
        qualifications: %{fire_door_installer: @from}
      )

    assert Crew.fit(expiring, @required, @from, @to, "order-1") == :qualification_expires
  end

  defp installer(overrides \\ []) do
    Map.merge(
      %{qualifications: %{fire_door_installer: ~D[2027-06-30]}, unavailable: [], bookings: %{}},
      Map.new(overrides)
    )
  end
end
