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
