defmodule KestrowFieldService.Fulfilment.EstimateTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Fulfilment.Estimate

  doctest KestrowFieldService.Fulfilment.Regions

  @today ~D[2026-11-23]
  @valid %{fire_door_installer: ~D[2027-06-30]}

  test "a job runs over working days, skipping the weekend and Christmas" do
    crew = [installer(:north), installer(:north)]

    assert Estimate.estimate(crew, request(%{requested_from: ~D[2026-12-24]}), @today) ==
             answer(~D[2026-12-24], ~D[2026-12-30], :parts, 2, 2)
  end

  test "only installers of the postcode's region count, and every one where it has none" do
    crew = [installer(:north), installer(:midlands)]

    assert Estimate.estimate(crew, request(%{}), @today) == answer(nil, nil, :crew, 1, nil)

    assert Estimate.estimate(crew, request(%{postcode: "SW1A 1AA"}), @today) ==
             answer(~D[2026-12-08], ~D[2026-12-10], :parts, 2, 2)
  end

  test "unavailable days push the start" do
    crew = [installer(:north), installer(:north, [{~D[2026-12-07], ~D[2026-12-11]}])]

    assert Estimate.estimate(crew, request(%{}), @today) ==
             answer(~D[2026-12-14], ~D[2026-12-16], :crew, 2, 2)
  end

  describe "a confirmed window with no crew yet" do
    setup do
      %{crew: [installer(:north), installer(:north), installer(:north)]}
    end

    test "holds a pair on its days, which the estimate does not offer", %{crew: crew} do
      held = [hold(:north, [:fire_door_installer], 2)]

      assert Estimate.estimate(crew, request(%{}), @today, held) == %{
               earliest_start: ~D[2026-12-10],
               estimated_end: ~D[2026-12-14],
               limited_by: :crew,
               qualified_installers: 3,
               crew_size: 2
             }
    end

    test "with one installer booked, holds only the one it still needs", %{crew: crew} do
      held = [hold(:north, [:fire_door_installer], 1)]

      assert Estimate.estimate(crew, request(%{}), @today, held) == %{
               earliest_start: ~D[2026-12-08],
               estimated_end: ~D[2026-12-10],
               limited_by: :parts,
               qualified_installers: 3,
               crew_size: 2
             }
    end

    test "of another region, or needing other qualifications, holds nothing here",
         %{crew: crew} do
      held = [hold(:midlands, [:fire_door_installer], 2), hold(:north, [:electrician], 2)]

      assert Estimate.estimate(crew, request(%{}), @today, held) == %{
               earliest_start: ~D[2026-12-08],
               estimated_end: ~D[2026-12-10],
               limited_by: :parts,
               qualified_installers: 3,
               crew_size: 2
             }
    end
  end

  test "a code nobody knows is held by nobody" do
    assert [:fire_door_installer, :unknown] =
             Estimate.qualification_codes(" fire_door_installer, plumber ,", [
               :fire_door_installer
             ])
  end

  @tag timeout: 2_000
  test "a job longer than a year is too big for any crew, and is answered at once" do
    crew = [installer(:north), installer(:north)]

    assert Estimate.estimate(crew, request(%{install_hours: 16 * 1_000_000}), @today) ==
             %{
               earliest_start: nil,
               estimated_end: nil,
               limited_by: :size,
               qualified_installers: 0,
               crew_size: nil
             }
  end

  test "a job just past the horizon counts no more installers than one inside it" do
    crew = [installer(:north), installer(:north)]
    inside = Estimate.estimate(crew, request(%{install_hours: 16 * 366}), @today)
    past = Estimate.estimate(crew, request(%{install_hours: 16 * 367}), @today)

    assert inside.qualified_installers == past.qualified_installers
  end

  @tag timeout: 3_000
  test "a year-long job is answered quickly from a long history" do
    past = for day <- 1..200, do: {Date.add(~D[2026-01-01], day), Date.add(~D[2026-01-01], day)}
    # A booking at the far end of every job the walk tries, so no crew is ever free.
    busy = [{~D[2028-04-01], ~D[2029-06-30]} | past]

    crew =
      for _ <- 1..20 do
        %{installer(:north, busy) | qualifications: %{fire_door_installer: ~D[2030-12-31]}}
      end

    assert Estimate.estimate(crew, request(%{install_hours: 16 * 366}), @today) ==
             %{
               earliest_start: nil,
               estimated_end: nil,
               limited_by: :size,
               qualified_installers: 20,
               crew_size: nil
             }
  end

  test "an installer unavailable on the weekend inside a job is free for it" do
    crew = [installer(:north), installer(:north, [{~D[2026-12-12], ~D[2026-12-13]}])]

    assert Estimate.estimate(crew, request(%{install_hours: 32, parts_lead_days: 18}), @today) ==
             %{
               earliest_start: ~D[2026-12-11],
               estimated_end: ~D[2026-12-14],
               limited_by: :parts,
               qualified_installers: 2,
               crew_size: 2
             }
  end

  test "parts already in count from today" do
    crew = [installer(:north), installer(:north)]

    assert Estimate.estimate(
             crew,
             request(%{parts_lead_days: -30, requested_from: ~D[2026-11-02]}),
             @today
           ) ==
             %{
               earliest_start: ~D[2026-11-23],
               estimated_end: ~D[2026-11-25],
               limited_by: :parts,
               qualified_installers: 2,
               crew_size: 2
             }
  end

  describe "a job two installers would take more than two weeks over" do
    test "is planned for three when three fit it in a window" do
      crew = for _ <- 1..3, do: installer(:north)

      # 200 crew hours: two take 13 working days, three take 9, 8 to 18 December.
      assert Estimate.estimate(crew, request(%{install_hours: 200}), @today) ==
               answer(~D[2026-12-08], ~D[2026-12-18], :parts, 3, 3)
    end

    test "is limited by its size when even four would take longer" do
      crew = for _ <- 1..4, do: installer(:north)

      assert Estimate.estimate(crew, request(%{install_hours: 400}), @today) ==
               answer(nil, nil, :size, 4, nil)
    end

    test "is limited by its size when the region has too few for the larger crew" do
      crew = for _ <- 1..2, do: installer(:north)

      assert Estimate.estimate(crew, request(%{install_hours: 200}), @today) ==
               answer(nil, nil, :size, 2, nil)
    end
  end

  defp answer(start, finish, limited_by, qualified, crew_size),
    do: %{
      earliest_start: start,
      estimated_end: finish,
      limited_by: limited_by,
      qualified_installers: qualified,
      crew_size: crew_size
    }

  defp installer(region, unavailable \\ []),
    do: %{region: region, qualifications: @valid, unavailable: unavailable, bookings: %{}}

  # A window confirmed for 8–9 December, still needing `missing` installers.
  defp hold(region, required, missing),
    do: %{
      region: region,
      required: required,
      from: ~D[2026-12-08],
      to: ~D[2026-12-09],
      missing: missing
    }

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
end
