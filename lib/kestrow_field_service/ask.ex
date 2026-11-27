defmodule KestrowFieldService.Ask do
  @moduledoc """
  How the pages' contexts reach the contracts as the person signed in: a query or a command by
  its name in the domain, through `EhOsContract.call/3`, so the engine asks whether they may
  first. A command takes the form's params as the form sent them (`form: true`), with what the
  page decided in `data:`.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.Clock

  @domain "kestrow-field-service."
  @roster_page 200

  @doc "Asks query `name` with `params`: its rows, its one row, or why not."
  @spec query(Actor.t(), String.t(), map()) :: {:ok, term()} | {:error, term()}
  def query(%Actor{} = actor, name, params \\ %{}),
    do: EhOsContract.call({:query, @domain <> name}, params, actor: actor)

  @doc """
  Issues command `name` with a form's `params` and the page's `data`, under `key`, the form's
  idempotency key: the receipt, or the refusal. The command is stamped at the time
  `KestrowFieldService.Clock` gives, the one the page decided by, so the contract judges a date the
  page offered against the same today.
  """
  @spec command(Actor.t(), String.t(), map(), map(), String.t()) ::
          {:ok, EhOsContract.Receipt.t()} | {:error, term()}
  def command(%Actor{} = actor, name, params, data, key) do
    EhOsContract.Clock.at(Clock.current().now(), fn ->
      EhOsContract.call({:command, @domain <> name}, params,
        actor: actor,
        form: true,
        data: data,
        idempotency_key: key
      )
    end)
  end

  @doc """
  The whole roster, by name: `installers` answers it a page at a time, and each page after the
  first starts after the installer the one before ended with.
  """
  @spec roster(Actor.t()) :: {:ok, [map()]} | {:error, term()}
  def roster(%Actor{} = actor), do: roster(actor, %{}, [])

  defp roster(actor, params, rows) do
    with {:ok, page} <- query(actor, "installers", params), do: more(actor, page, rows ++ page)
  end

  defp more(_actor, page, rows) when length(page) < @roster_page, do: {:ok, rows}

  defp more(actor, page, rows),
    do: roster(actor, %{"after" => List.last(page).installer_id}, rows)

  @doc """
  The board, every order by its window, as `schedule_board` answers it: the orders installed in
  the last four weeks, or since `from` when it is given.
  """
  @spec board(Actor.t(), Date.t() | nil) :: {:ok, [map()]} | {:error, term()}
  def board(actor, from \\ nil)
  def board(actor, nil), do: query(actor, "schedule_board")

  def board(actor, %Date{} = from),
    do: query(actor, "schedule_board", %{"from" => Date.to_iso8601(from)})

  @doc "The board's order whose reference or id is `ref`."
  @spec find([map()], String.t() | nil) :: map() | nil
  def find(_board, nil), do: nil
  def find(board, ref), do: Enum.find(board, &(&1.order_reference == ref or &1.order_id == ref))
end
