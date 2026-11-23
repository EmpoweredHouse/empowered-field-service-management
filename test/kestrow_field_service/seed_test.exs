defmodule KestrowFieldService.SeedTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldService.DataCase, async: false

  alias EhOsContract.{Model, Registry}
  alias KestrowFieldService.Contracts.Orders.Commands.{AcceptOrder, AssignInstaller}
  alias KestrowFieldService.Contracts.Workforce.Commands.RegisterInstaller
  alias KestrowFieldService.Seed

  @production [environment: "production", production_environments: ["production"]]
  @in_production "sample data is an ephemeral environment's, never production's"
  @unnamed "EHOS_ENVIRONMENT names no environment, so the seed does not run"

  describe "add/2" do
    test "adds the small profile's facts to a database with none" do
      added = Seed.add("small")

      assert Enum.all?(added, &match?({_key, _command, :added}, &1))
      assert {"installer-dan", RegisterInstaller, :added} in added
      assert {"canal-wharf-accept", AcceptOrder, :added} in added
      assert {"manchester-crew-sam", AssignInstaller, :added} in added
    end

    test "adds nothing the second time, in every profile" do
      for profile <- Seed.profiles() do
        added = Seed.add(profile)

        assert Seed.add(profile) ==
                 Enum.map(added, fn {key, command, _outcome} -> {key, command, :already} end)
      end
    end

    test "issues every command a person may issue, or says why not" do
      seeded = for {_key, command, _outcome} <- Seed.add("small"), into: MapSet.new(), do: command

      issued_by_people =
        for contract <- Registry.contracts(),
            {_capability, %{kind: :command, name: name}} <- Model.capabilities(contract),
            command = Model.module_for(contract, :command, name),
            command not in Seed.not_seeded(),
            into: MapSet.new(),
            do: command

      assert MapSet.difference(issued_by_people, seeded) == MapSet.new()
    end

    test "raises on an unknown profile, naming the ones it knows" do
      known = Enum.join(Seed.profiles(), ", ")

      assert_raise RuntimeError, "no sample profile huge: the seed knows #{known}", fn ->
        Seed.add("huge")
      end
    end

    test "refuses a production environment, whatever calls it" do
      assert_raise RuntimeError, @in_production, fn -> Seed.add("small", @production) end
    end
  end

  describe "run/1" do
    test "refuses where EHOS names no environment, before it starts anything" do
      for environment <- [nil, ""] do
        assert_raise RuntimeError, @unnamed, fn ->
          Seed.run(environment: environment, production_environments: ["production"])
        end
      end
    end

    test "refuses a production environment, before it starts anything" do
      assert_raise RuntimeError, @in_production, fn -> Seed.run(@production) end
    end
  end
end
