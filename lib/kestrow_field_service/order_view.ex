defmodule KestrowFieldService.OrderView do
  @moduledoc """
  One order as the planner reads it: where it stands (`order_status`'s row, from the board), its
  stages planned against reached (`order_timeline`), its lines (`order_lines`), its kit
  (`kit_lines`), every fact of its history with who acted (`order_history`, and the people
  directory for each subject's name), and the crew's certificates (`installers`). Read as the
  person signed in: only a planner may ask them all.

  The planner reschedules its window with `reschedule/4` (`reschedule_window`).
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock, People, Planning}

  @doc """
  The order `reference` (or id) with what the pages show of it, or `{:error, :not_found}` when
  the board does not know it.
  """
  @spec view(Actor.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def view(%Actor{} = actor, reference) do
    now = Clock.current().now()

    with {:ok, board} <- Ask.board(actor),
         {:ok, order} <- found(Ask.find(board, reference)),
         params = %{"order_id" => order.order_id},
         {:ok, stages} <- Ask.query(actor, "order_timeline", params),
         {:ok, lines} <- Ask.query(actor, "order_lines", params),
         {:ok, kit} <- Ask.query(actor, "kit_lines", params),
         {:ok, history} <- Ask.query(actor, "order_history", params),
         {:ok, roster} <- Ask.query(actor, "installers") do
      subjects = for %{actor_subject: subject} when is_binary(subject) <- history, do: subject

      {:ok,
       %{
         now: now,
         order: order,
         stages: Enum.sort_by(stages, & &1.position),
         lines: Enum.sort_by(lines, & &1.position),
         kit: kit,
         history: Enum.sort_by(history, & &1.position),
         names: People.names(subjects),
         roster: Map.new(roster, &{&1.installer_id, &1})
       }}
    end
  end

  @doc """
  The order `reference` for its timeline: what `view/2` answers, with the verdict of each of
  the process's promises for it (`KestrowFieldService.Planning.promise_status/2`).
  """
  @spec timeline(Actor.t(), String.t()) :: {:ok, map()} | {:error, term()}
  def timeline(%Actor{} = actor, reference) do
    with {:ok, view} <- view(actor, reference),
         {:ok, promises} <- Planning.promise_status(actor, view.order.order_id) do
      {:ok, Map.put(view, :promises, promises)}
    end
  end

  @doc """
  Reschedules `order_id`'s window to the one the form's `params` name (`window_from`,
  `window_to`, `reason`), under `key`.
  """
  @spec reschedule(Actor.t(), String.t(), map(), String.t()) :: {:ok, term()} | {:error, term()}
  def reschedule(%Actor{} = actor, order_id, params, key) when is_map(params),
    do: Ask.command(actor, "reschedule_window", params, %{order_id: order_id}, key)

  defp found(nil), do: {:error, :not_found}
  defp found(order), do: {:ok, order}
end
