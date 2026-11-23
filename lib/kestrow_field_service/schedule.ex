defmodule KestrowFieldService.Schedule do
  @moduledoc """
  Every open order on one time axis, for the planner's schedule: each order of the board not yet
  installed, by its window (`open_orders_by_window`), with its stages planned against reached
  (`order_timeline`), its kit's lines (`kit_lines`), its history (`order_history`, for a window
  that moved and a site not ready), the crew's certificates (`installers`), and, for an order not
  yet answered, the estimate of its earliest window. Read as the person signed in: only a
  planner may ask them all.

  `region` keeps the orders of one region, by the postcode's (`order_progress`'s `region`).
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock}

  @doc "The schedule now, of every region or of `region` (`:north`, `:midlands`)."
  @spec view(Actor.t(), atom() | nil) :: {:ok, map()} | {:error, term()}
  def view(%Actor{} = actor, region \\ nil) do
    now = Clock.current().now()
    today = DateTime.to_date(now)

    with {:ok, board} <- Ask.board(actor),
         {:ok, stages} <- Ask.query(actor, "order_timeline"),
         {:ok, kit} <- Ask.query(actor, "kit_lines"),
         {:ok, roster} <- Ask.query(actor, "installers"),
         open =
           Enum.filter(
             board,
             &(&1.stage != :installed and (region == nil or &1.region == region))
           ),
         {:ok, histories} <- histories(actor, open),
         {:ok, estimates} <- estimates(actor, open, today) do
      stages = Enum.group_by(stages, & &1.order_id)
      kit = Enum.group_by(kit, & &1.order_id)

      rows =
        for order <- open do
          %{
            order: order,
            stages: Enum.sort_by(Map.get(stages, order.order_id, []), & &1.position),
            kit: Map.get(kit, order.order_id, []),
            history: Map.fetch!(histories, order.order_id),
            estimate: Map.get(estimates, order.order_id)
          }
        end

      {confirmed, unconfirmed} = Enum.split_with(rows, &(&1.order.confirmed_from != nil))

      {:ok,
       %{
         now: now,
         today: today,
         region: region,
         confirmed: confirmed,
         unconfirmed: Enum.sort_by(unconfirmed, & &1.order.requested_from, Date),
         roster: Map.new(roster, &{&1.installer_id, &1})
       }}
    end
  end

  defp histories(actor, orders) do
    Enum.reduce_while(orders, {:ok, %{}}, fn order, {:ok, acc} ->
      case Ask.query(actor, "order_history", %{"order_id" => order.order_id}) do
        {:ok, history} ->
          {:cont, {:ok, Map.put(acc, order.order_id, Enum.sort_by(history, & &1.position))}}

        {:error, reason} ->
          {:halt, {:error, reason}}
      end
    end)
  end

  defp estimates(actor, orders, today) do
    orders
    |> Enum.filter(&(&1.status == :received))
    |> Enum.reduce_while({:ok, %{}}, fn order, {:ok, acc} ->
      case estimate(actor, order, today) do
        {:ok, estimate} -> {:cont, {:ok, Map.put(acc, order.order_id, estimate)}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  @doc false
  @spec estimate(Actor.t(), map(), Date.t()) :: {:ok, map()} | {:error, term()}
  def estimate(actor, order, today) do
    lead_days = if order.kit_ready_by, do: max(Date.diff(order.kit_ready_by, today), 0), else: 0

    Ask.query(actor, "estimate_installation_window", %{
      "required_qualifications" =>
        Enum.map_join(order.required_qualifications, ",", &Atom.to_string/1),
      "install_hours" => div(order.install_minutes + 59, 60),
      "parts_lead_days" => lead_days,
      "requested_from" => Date.to_iso8601(order.requested_from),
      "postcode" => order.postcode,
      "as_of" => Date.to_iso8601(today)
    })
  end
end
