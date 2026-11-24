defmodule KestrowFieldService.SeedTest do
  # Every append to the engine's log takes one lock, held for the sandbox's whole transaction.
  use KestrowFieldService.DataCase, async: false

  alias EhOsContract.{Actor, Model, Registry}
  alias KestrowFieldService.Seed
  alias KestrowFieldService.Contracts.Orders.Commands.{AcceptOrder, ConfirmWindow, ProposeWindow}
  alias KestrowFieldService.Fulfilment.WorkingHours
  alias KestrowFieldService.Seed.{Step, Story}

  @production [environment: "production", production_environments: ["production"]]
  @in_production "sample data is an ephemeral environment's, never production's"
  @unnamed "EHOS_ENVIRONMENT names no environment, so the seed does not run"

  describe "add/2" do
    test "adds the small profile's facts to a database with none" do
      assert Seed.add("small") ==
               for(
                 %Step{key: key, command: command} <- Story.steps(:small),
                 do: {key, command.__struct__, :added}
               )
    end

    test "adds nothing the second time, in every profile" do
      for profile <- Seed.profiles() do
        added = Seed.add(profile)

        assert Seed.add(profile) ==
                 Enum.map(added, fn {key, command, _outcome} -> {key, command, :already} end)
      end
    end

    test "issues every command a person may issue, or says why not" do
      # The whole story: the default stops before KO-0094's proposed window.
      seeded = for {_key, command, _outcome} <- Seed.add("full"), into: MapSet.new(), do: command

      issued_by_people =
        for contract <- Registry.contracts(),
            {_capability, %{kind: :command, name: name}} <- Model.capabilities(contract),
            command = Model.module_for(contract, :command, name),
            command not in Seed.not_seeded(),
            into: MapSet.new(),
            do: command

      assert MapSet.difference(issued_by_people, seeded) == MapSet.new()
    end

    test "the default profile stops at Sales' present, so the next order handed over is KO-0093" do
      Seed.add("small")
      planner = Actor.credential("u-planner", ["kestrow-field-service.order_numbering"])

      assert {:ok, [%{last_reference: "KO-0092", next_reference: "KO-0093"}]} =
               EhOsContract.call({:query, "kestrow-field-service.order_numbering"}, %{},
                 actor: planner
               )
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

  describe "Story's answers" do
    # `answer_clock` would record `answer_overdue` for a late one, which the seed would then issue
    # itself, as a `:reaction` step: there is none to issue.
    test "every order is answered within four working hours, or is not due yet at the present" do
      for telling <- [:small, :full] do
        steps = Story.steps(telling)

        late =
          for %Step{command: %AcceptOrder{order_id: order_id}, at: at} <- steps,
              late?(answered_at(steps, order_id), WorkingHours.answer_due(at), telling),
              do: order_id

        assert late == []
      end
    end
  end

  describe "Story.shift/2" do
    test "moves the story so its present is now" do
      assert Story.shift(:small, ~U[2026-11-26 08:40:00Z]) == 86_400_000_000
      assert Story.shift(:small, ~U[2026-11-25 08:40:00Z]) == 0
    end

    test "never so far that a site report leaves its window" do
      # KO-0087's crew on site at 07:41 on 16 November, the window's first day.
      assert Story.shift(:small, ~U[2026-11-24 08:40:00Z]) == -(7 * 3600 + 41 * 60) * 1_000_000

      # KO-0087's site not ready at 08:05 on 16 November, two days before its window ended.
      assert Story.shift(:small, ~U[2026-12-01 00:00:00Z]) ==
               (2 * 86_400 + 15 * 3600 + 55 * 60) * 1_000_000 - 1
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

  # When the story first answers the order: a window proposed or confirmed.
  defp answered_at(steps, order_id) do
    Enum.find_value(steps, fn
      %Step{command: %module{order_id: ^order_id}, at: at}
      when module in [ProposeWindow, ConfirmWindow] ->
        at

      _step ->
        nil
    end)
  end

  defp late?(nil, due, telling), do: DateTime.compare(Story.present(telling), due) == :gt
  defp late?(answered, due, _telling), do: DateTime.compare(answered, due) == :gt
end
