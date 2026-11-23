defmodule KestrowFieldService.Fulfilment.PlanTest do
  use ExUnit.Case, async: true

  import KestrowFieldService.Factories

  alias KestrowFieldService.Fulfilment.Plan

  # The week of 7 Dec 2026 is five working days; 25 and 28 Dec are bank holidays.
  @monday ~D[2026-12-07]
  @friday ~D[2026-12-11]

  describe "day_minutes/2" do
    test "a share is worked 8 hours a day from the first, and the window's later days are held" do
      days = Plan.working_days(~D[2026-11-30], ~D[2026-12-04])

      assert Plan.day_minutes(32 * 60, days) == [
               {~D[2026-11-30], 480},
               {~D[2026-12-01], 480},
               {~D[2026-12-02], 480},
               {~D[2026-12-03], 480},
               {~D[2026-12-04], 0}
             ]
    end

    test "the last day takes what is left" do
      days = Plan.working_days(~D[2026-12-01], ~D[2026-12-03])

      assert Plan.day_minutes(1_410, days) == [
               {~D[2026-12-01], 480},
               {~D[2026-12-02], 480},
               {~D[2026-12-03], 450}
             ]
    end

    test "a share longer than 8 hours on every day is spread evenly" do
      days = Plan.working_days(~D[2026-12-07], ~D[2026-12-10])

      assert Plan.day_minutes(2_070, days) == [
               {~D[2026-12-07], 518},
               {~D[2026-12-08], 518},
               {~D[2026-12-09], 517},
               {~D[2026-12-10], 517}
             ]
    end
  end

  test "an installer's week: booked hours, a held day, leave, and a bank holiday" do
    dan =
      build(:roster_row,
        installer_id: "dan",
        name: "Dan",
        unavailable: [build(:unavailable_days, from: ~D[2026-12-24], to: ~D[2026-12-24])]
      )

    order =
      build(:board_row,
        order_id: "order-1",
        order_reference: "KO-0091",
        install_minutes: 32 * 60,
        crew: [build(:crew_member, installer_id: "dan", window_from: @monday, window_to: @friday)],
        crew_assigned: true
      )

    installers = Plan.installers([dan], [order])

    assert [%{installer_id: "dan", days: week}] =
             Plan.installer_load(installers, %{"order-1" => "KO-0091"}, @monday, @friday)

    assert Enum.map(week, &{&1.state, &1.hours, &1.order_reference}) == [
             {:booked, 8.0, "KO-0091"},
             {:booked, 8.0, "KO-0091"},
             {:booked, 8.0, "KO-0091"},
             {:booked, 8.0, "KO-0091"},
             {:held, 0.0, "KO-0091"}
           ]

    assert [%{days: christmas}] =
             Plan.installer_load(installers, %{}, ~D[2026-12-24], ~D[2026-12-28])

    assert Enum.map(christmas, &{&1.day, &1.state}) == [
             {~D[2026-12-24], :unavailable},
             {~D[2026-12-25], :bank_holiday},
             {~D[2026-12-28], :bank_holiday}
           ]
  end

  test "an installer whose every qualification has expired cannot be booked" do
    priya =
      build(:roster_row,
        installer_id: "priya",
        qualifications: [
          %KestrowFieldService.Domain.Values.HeldQualification{
            code: :fire_door_installer,
            valid_until: ~D[2026-12-04]
          }
        ]
      )

    assert [%{days: days}] =
             Plan.installer_load(Plan.installers([priya], []), %{}, ~D[2026-12-04], @monday)

    assert Enum.map(days, & &1.state) == [:free, :unbookable]
  end

  test "free pairs on each working day, in the region and overall, less what a promised window holds, and why the others are not" do
    roster = [
      build(:roster_row, installer_id: "dan", name: "Dan"),
      build(:roster_row, installer_id: "joe", name: "Joe"),
      build(:roster_row, installer_id: "kasia", name: "Kasia", region: :midlands),
      build(:roster_row, installer_id: "sam", name: "Sam", region: :midlands),
      build(:roster_row,
        installer_id: "tom",
        name: "Tom",
        unavailable: [build(:unavailable_days, from: @monday, to: @monday)]
      ),
      build(:roster_row, installer_id: "gareth", name: "Gareth", qualifications: [])
    ]

    # Confirmed in the North for the week, with only Sam booked: it still needs one installer.
    booked =
      build(:board_row,
        order_id: "order-1",
        order_reference: "KO-0090",
        crew: [build(:crew_member, installer_id: "sam", window_from: @monday, window_to: @monday)],
        crew_assigned: true
      )

    installers = Plan.installers(roster, [booked])

    assert Plan.crew_availability(
             installers,
             [booked],
             [:fire_door_installer],
             @monday,
             @monday,
             "LS2 7AB"
           ) ==
             [
               %{
                 day: @monday,
                 region: :north,
                 free_in_region: 1,
                 pairs_in_region: 0,
                 free_overall: 2,
                 pairs_overall: 1,
                 held: [
                   %{
                     order_id: "order-1",
                     order_reference: "KO-0090",
                     region: :north,
                     installers: 1
                   }
                 ],
                 blocked: [
                   %{
                     installer_id: "gareth",
                     name: "Gareth",
                     region: :north,
                     reason: :missing_qualification,
                     order_id: nil,
                     order_reference: nil
                   },
                   %{
                     installer_id: "sam",
                     name: "Sam",
                     region: :midlands,
                     reason: :booked,
                     order_id: "order-1",
                     order_reference: "KO-0090"
                   },
                   %{
                     installer_id: "tom",
                     name: "Tom",
                     region: :north,
                     reason: :unavailable,
                     order_id: nil,
                     order_reference: nil
                   }
                 ]
               }
             ]
  end

  test "a week's capacity in crew-days: what confirmed windows hold, what is soft, if renewed" do
    roster =
      for id <- ~w(dan joe tom) do
        build(:roster_row, installer_id: id, name: id)
      end ++
        [
          build(:roster_row,
            installer_id: "priya",
            name: "priya",
            qualifications: [
              %KestrowFieldService.Domain.Values.HeldQualification{
                code: :fire_door_installer,
                valid_until: ~D[2026-12-08]
              }
            ]
          )
        ]

    held = build(:board_row, confirmed_from: @monday, confirmed_to: ~D[2026-12-09])

    soft =
      build(:board_row,
        status: :received,
        confirmed_from: nil,
        confirmed_to: nil,
        requested_from: ~D[2026-12-10],
        install_minutes: 21 * 60
      )

    installers = Plan.installers(roster, [held, soft])

    assert Plan.crew_capacity(installers, [held, soft], ~D[2026-12-09], 1) == [
             %{
               week_of: @monday,
               qualifications: [:fire_door_installer],
               working_days: 5,
               capacity: 2 + 2 + 1 + 1 + 1,
               capacity_if_renewed: 10,
               capacity_by_region: %{north: 7},
               held: 3,
               soft: 2
             }
           ]
  end

  test "utilisation: booked and soft hours over the roster's" do
    roster = [
      build(:roster_row, installer_id: "dan", name: "Dan"),
      build(:roster_row,
        installer_id: "joe",
        name: "Joe",
        unavailable: [build(:unavailable_days, from: @friday, to: @friday)]
      )
    ]

    crewed =
      build(:board_row,
        install_minutes: 40 * 60,
        crew: [
          build(:crew_member, installer_id: "dan"),
          build(:crew_member, installer_id: "joe")
        ],
        crew_assigned: true
      )

    waiting = build(:board_row, install_minutes: 21 * 60)

    installers = Plan.installers(roster, [crewed, waiting])

    assert Plan.utilisation_by_week(installers, [crewed, waiting], @monday, @friday) == [
             %{
               week_of: @monday,
               working_days: 5,
               roster_hours: 72.0,
               booked_hours: 40.0,
               soft_hours: 21.0,
               booked_share: 0.5556,
               soft_share: 0.2917
             }
           ]
  end
end
