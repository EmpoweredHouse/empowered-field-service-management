defmodule KestrowFieldService.Fulfilment.Requirements do
  @moduledoc """
  What an order requires of its crew: every qualification any of its lines names, once each. The
  one place it is derived, for the crew rule, the estimate, the crew suggestions and the order's
  progress.
  """

  @doc "The qualifications `lines` require, each once, in the order the lines first name them."
  @spec of([%{required_qualifications: [atom()]}]) :: [atom()]
  def of(lines), do: lines |> Enum.flat_map(& &1.required_qualifications) |> Enum.uniq()
end
