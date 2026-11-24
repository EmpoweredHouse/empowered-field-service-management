defmodule KestrowFieldService.AskTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldService.DataCase, async: false

  alias EhOsContract.Actor
  alias KestrowFieldService.Ask
  alias KestrowFieldService.Contracts.Workforce
  alias KestrowFieldService.Contracts.Workforce.Commands.RegisterInstaller

  @planner Actor.credential("u-planner", ["kestrow-field-service.installers"])

  setup do
    EhOsContract.Testing.drain()
    :ok
  end

  describe "roster/1" do
    test "reads the whole roster by name, past the 200 installers a page holds" do
      names = for n <- 1..201, do: "Installer #{String.pad_leading("#{n}", 3, "0")}"

      for name <- Enum.shuffle(names) do
        {:ok, _receipt} =
          EhOsContract.dispatch(
            Workforce,
            %RegisterInstaller{installer_id: Ecto.UUID.generate(), name: name, region: :north},
            actor: Actor.system(:sample_data)
          )
      end

      assert {:ok, page} = Ask.query(@planner, "installers", %{"limit" => 500})
      assert length(page) == 200

      assert {:ok, roster} = Ask.roster(@planner)
      assert Enum.map(roster, & &1.name) == names
    end
  end
end
