defmodule KestrowFieldService.AssistantTest do
  @moduledoc """
  What an AI assistant sees of the application, as the domain and the contracts decide it
  (`EhosContract.Assistant`). Opening a capability is a widening a promotion's review shows, so
  a change to what is open changes this test too.
  """

  use ExUnit.Case, async: true

  alias EhosContract.Assistant.Document

  setup_all do
    document =
      Document.build(EhosContract.Registry.contracts(), EhosContract.Registry.processes())

    %{capabilities: document["capabilities"]}
  end

  test "an assistant gets the stock and a stock count as tools, and finds kits and orders",
       %{capabilities: capabilities} do
    assert capabilities |> Enum.map(&{&1["name"], &1["exposure"]}) |> Enum.sort() == [
             {"estimate_installation_window", "listed"},
             {"kit_lines", "listed"},
             {"mark_in_stock", "listed"},
             {"mark_ordered", "listed"},
             {"mark_received", "listed"},
             {"order_lines", "listed"},
             {"order_timeline", "listed"},
             {"record_stock", "featured"},
             {"stock_levels", "featured"}
           ]
  end

  test "the person confirms every command an assistant may send", %{capabilities: capabilities} do
    commands = Enum.filter(capabilities, &(&1["kind"] == "command"))

    assert commands != []
    assert Enum.all?(commands, & &1["confirm"])
  end

  test "nothing that names a customer, a site or a person is open",
       %{capabilities: capabilities} do
    open = Enum.map(capabilities, & &1["name"])

    for hidden <-
          ~w(order_status schedule_board order_history suggest_crew installers expiring_qualifications) do
      refute hidden in open
    end
  end

  test "every open capability tells the assistant when to use it", %{capabilities: capabilities} do
    assert Enum.all?(capabilities, &(is_binary(&1["guidance"]) and &1["guidance"] != ""))
  end
end
