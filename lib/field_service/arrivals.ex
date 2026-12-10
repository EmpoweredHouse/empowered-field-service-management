defmodule FieldService.Arrivals do
  @moduledoc """
  Tells the pages open on this node that an order was handed over, so the planner's inbox shows
  it at once rather than at its next look.

  `FieldService.Fulfilment.OrderProgress` announces each order it takes, from inside the
  transaction that accepts it: a page can hear of an order a moment before it can read it, and
  looks again until it can (`FieldServiceWeb.InboxLive`). The message carries the order's
  id and nothing else.
  """

  @pubsub FieldService.PubSub
  @topic "orders:accepted"

  @doc "Subscribes the calling process to `{:order_accepted, order_id}`."
  @spec subscribe() :: :ok | {:error, term()}
  def subscribe, do: Phoenix.PubSub.subscribe(@pubsub, @topic)

  @doc """
  Tells the subscribers that `order_id` was accepted. Where the application's PubSub does not
  run, as in a task that only replays the log, it tells nobody.
  """
  @spec announce(String.t()) :: :ok
  def announce(order_id) do
    if Process.whereis(@pubsub),
      do: Phoenix.PubSub.broadcast(@pubsub, @topic, {:order_accepted, order_id})

    :ok
  end
end
