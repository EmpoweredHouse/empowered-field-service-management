defmodule KestrowFieldService.Fulfilment.EstimateTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Fulfilment.Estimate

  doctest KestrowFieldService.Fulfilment.Regions

  @today ~D[2026-11-23]
  @valid %{fire_door_installer: ~D[2027-06-30]}

  defp installer(region, unavailable \\ []),
    do: %{region: region, qualifications: @valid, unavailable: unavailable, bookings: %{}}

  defp request(overrides) do
    Map.merge(
      %{
        required_qualifications: [:fire_door_installer],
        install_hours: 40,
        parts_lead_days: 15,
        requested_from: ~D[2026-12-01],
        postcode: "LS11 5QR"
      },
      overrides
    )
  end

  test "a job runs over working days, skipping the weekend and Christmas" do
    crew = [installer(:north), installer(:north)]

    assert %{earliest_start: ~D[2026-12-24], estimated_end: ~D[2026-12-30], limited_by: :parts} =
             Estimate.estimate(crew, request(%{requested_from: ~D[2026-12-24]}), @today)
  end

  test "only installers of the postcode's region count, and every one where it has none" do
    crew = [installer(:north), installer(:midlands)]

    assert %{earliest_start: nil, limited_by: :crew, qualified_installers: 1} =
             Estimate.estimate(crew, request(%{}), @today)

    assert %{earliest_start: ~D[2026-12-08], qualified_installers: 2} =
             Estimate.estimate(crew, request(%{postcode: "SW1A 1AA"}), @today)
  end

  test "unavailable days push the start" do
    crew = [installer(:north), installer(:north, [{~D[2026-12-07], ~D[2026-12-11]}])]

    assert %{earliest_start: ~D[2026-12-14], limited_by: :crew} =
             Estimate.estimate(crew, request(%{}), @today)
  end

  test "a code nobody knows is held by nobody" do
    assert [:fire_door_installer, :unknown] =
             Estimate.qualification_codes(" fire_door_installer, plumber ,", [
               :fire_door_installer
             ])
  end
end
