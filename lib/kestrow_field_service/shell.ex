defmodule KestrowFieldService.Shell do
  @moduledoc """
  What the pages' sidebar counts for the person signed in: for a planner, the orders waiting for
  an answer; for the warehouse, the kits late or tight against their crew's first day.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Inbox, Kits, People}

  @doc "The sidebar's counts for `actor`'s role: `inbox` for a planner, `attention` for the warehouse."
  @spec counts(Actor.t()) :: %{optional(:inbox | :attention) => non_neg_integer()}
  def counts(%Actor{} = actor), do: counts(People.role(actor), actor)

  defp counts(:planner, actor), do: %{inbox: Inbox.waiting_count(actor)}
  defp counts(:warehouse, actor), do: %{attention: Kits.attention_count(actor)}
  defp counts(_role, _actor), do: %{}
end
