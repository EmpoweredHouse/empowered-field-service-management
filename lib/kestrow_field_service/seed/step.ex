defmodule KestrowFieldService.Seed.Step do
  @moduledoc """
  One step of a sample story: a command, the moment the story sends it, and who sends it.

  `KestrowFieldService.Seed` issues every step as `:sample_data`, stamped `at`
  (`EhOsContract.Clock.at/2`), so its facts carry the story's times whatever day it runs.
  `KestrowFieldService.Seed.Load` sends the same step through `/api` as the person `by` names, at
  the time it runs; a step `by: :reaction` is one a reaction of this application takes in a
  running installation (`open_kit`, `installation_window`), which the load waits for instead of
  sending.
  """

  @enforce_keys [:key, :contract, :command, :at, :by]
  defstruct @enforce_keys

  @type t :: %__MODULE__{
          key: String.t(),
          contract: module(),
          command: struct(),
          at: DateTime.t(),
          by: atom()
        }
end
