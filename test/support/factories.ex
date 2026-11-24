defmodule KestrowFieldService.Factories do
  @moduledoc """
  The tests' data, with ExMachina: `build(:name)` or `insert(:name)`, with any field given in its
  place. A struct more than one test builds gets a factory here, rather than a helper in a test
  file (TESTING.md, "Doubles"). The test cases import it.
  """

  use ExMachina.Ecto, repo: KestrowFieldService.Repo

  alias KestrowFieldService.Contracts.Orders.ReadModels.OrderProgress
  alias KestrowFieldService.Contracts.Workforce.ReadModels.InstallerRoster
  alias KestrowFieldService.Domain.Values.{CrewMember, HeldQualification, UnavailableDays}

  @doc "An installer of the roster, as `installers` answers one: a fire door installer of the North."
  def roster_row_factory do
    %InstallerRoster.Row{
      installer_id: sequence(:installer_id, &"inst-#{&1}"),
      name: sequence(:installer_name, &"Installer #{&1}"),
      region: :north,
      qualifications: [
        %HeldQualification{code: :fire_door_installer, valid_until: ~D[2027-06-30]}
      ],
      unavailable: []
    }
  end

  @doc """
  An order as Sales hands it over to `accept_order`, its fields as its JSON sends them: four FD60
  doorsets for Leeds, asked for 11–22 January 2027.
  """
  def sales_order_factory do
    %{
      order_id: Ecto.UUID.generate(),
      quote_reference: "Q-2026-0412",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "4d6c9b8a-1f2e-4a3b-8c7d-6e5f4a3b2c01",
          product_label: "FD60 fire doorset, double leaf",
          configuration: [
            %{attribute: "fire_rating", value: "FD60"},
            %{attribute: "leaf", value: "double"}
          ],
          quantity: 4,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15},
            %{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 6, lead_days: 2}
          ],
          required_qualifications: ["fire_door_installer"],
          install_minutes_per_unit: 240
        }
      ]
    }
  end

  @doc "What Sales asks `estimate_installation_window` with, for that order."
  def estimate_params_factory do
    %{
      required_qualifications: "fire_door_installer",
      install_hours: 16,
      parts_lead_days: 15,
      requested_from: "2027-01-11",
      postcode: "LS11 5QR"
    }
  end

  @doc """
  An installer as `Fulfilment.Crew` and `Fulfilment.Estimate` read one: of the North, a fire door
  installer to 30 June 2027, with no day off and no booking.
  """
  def crew_installer_factory do
    %{
      region: :north,
      qualifications: %{fire_door_installer: ~D[2027-06-30]},
      unavailable: [],
      bookings: %{}
    }
  end

  @doc """
  What `Fulfilment.Estimate` is asked: 40 crew hours of fire door work in Leeds, from 1 December
  2026, parts in 15 days.
  """
  def estimate_request_factory do
    %{
      required_qualifications: [:fire_door_installer],
      install_hours: 40,
      parts_lead_days: 15,
      requested_from: ~D[2026-12-01],
      postcode: "LS11 5QR"
    }
  end

  @doc """
  A window confirmed for 8–9 December 2026 that holds installers for `Fulfilment.Estimate`: of the
  North, for fire door work, still needing two.
  """
  def held_window_factory do
    %{
      region: :north,
      required: [:fire_door_installer],
      from: ~D[2026-12-08],
      to: ~D[2026-12-09],
      missing: 2
    }
  end

  @doc "Days an installer cannot work, as the roster keeps them."
  def unavailable_days_factory, do: %UnavailableDays{from: ~D[2026-12-07], to: ~D[2026-12-07]}

  @doc "A crew member on the board, booked for 7–11 Dec 2026."
  def crew_member_factory do
    %CrewMember{
      installer_id: "inst-1",
      name: "Installer 1",
      window_from: ~D[2026-12-07],
      window_to: ~D[2026-12-11]
    }
  end

  @doc """
  An order on the board, as `schedule_board` answers one: a fire door job of 40 crew hours in
  Leeds, its window confirmed for 7–11 Dec 2026, no crew yet.
  """
  def board_row_factory do
    %OrderProgress.Row{
      order_id: sequence(:order_id, &"order-#{&1}"),
      order_reference:
        sequence(:order_reference, &"KO-#{String.pad_leading("#{&1 + 84}", 4, "0")}"),
      quote_reference: "KQ-0140",
      customer_name: "Wharfedale Schools Partnership",
      site_address: "Otley Road Primary, Leeds",
      postcode: "LS16 5AB",
      region: :north,
      requested_from: ~D[2026-12-07],
      requested_to: ~D[2026-12-11],
      required_qualifications: [:fire_door_installer],
      install_minutes: 40 * 60,
      status: :window_confirmed,
      stage: :window_confirmed,
      confirmed_from: ~D[2026-12-07],
      confirmed_to: ~D[2026-12-11],
      crew: [],
      crew_assigned: false,
      received_at: ~U[2026-11-23 09:00:00.000000Z]
    }
  end
end
