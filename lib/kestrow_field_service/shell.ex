defmodule KestrowFieldService.Shell do
  @moduledoc """
  What the pages' sidebar counts for the person signed in: for a planner, the orders waiting for
  an answer and those waiting for a crew, from one read of the board; for the warehouse, the kits
  late or tight against their crew's first day.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Crews, Inbox, Kits, People}

  @doc """
  The sidebar's counts for `actor`'s role: `inbox` and `crews` for a planner, `attention` for the
  warehouse; none when the board cannot be read.
  """
  @spec counts(Actor.t()) :: %{optional(:inbox | :crews | :attention) => non_neg_integer()}
  def counts(%Actor{} = actor), do: counts(People.role(actor), actor)

  defp counts(:planner, actor) do
    case Ask.board(actor) do
      {:ok, board} ->
        %{
          inbox: Enum.count(board, &Inbox.waiting?/1),
          crews: Enum.count(board, &Crews.waiting?/1)
        }

      {:error, _reason} ->
        %{}
    end
  end

  defp counts(:warehouse, actor), do: %{attention: Kits.attention_count(actor)}
  defp counts(_role, _actor), do: %{}
end
