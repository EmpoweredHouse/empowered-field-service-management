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

  test "an assistant gets the stock and a stock count as tools, finds kits and orders, and the person confirms each command",
       %{capabilities: capabilities} do
    assert capabilities
           |> Enum.map(&{&1["name"], &1["exposure"], &1["confirm"]})
           |> Enum.sort() == [
             {"estimate_installation_window", "listed", false},
             {"kit_lines", "listed", false},
             {"mark_in_stock", "listed", true},
             {"mark_ordered", "listed", true},
             {"mark_received", "listed", true},
             {"order_lines", "listed", false},
             {"order_timeline", "listed", false},
             {"record_stock", "featured", true},
             {"stock_levels", "featured", false}
           ]
  end

  test "every open capability tells the assistant when to use it", %{capabilities: capabilities} do
    assert Enum.all?(capabilities, &(is_binary(&1["guidance"]) and &1["guidance"] != ""))
  end
end
