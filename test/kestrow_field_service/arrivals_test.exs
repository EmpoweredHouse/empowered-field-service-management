defmodule KestrowFieldService.ArrivalsTest do
  use ExUnit.Case, async: true

  alias KestrowFieldService.Arrivals

  test "a subscriber hears of each order announced, by its id" do
    :ok = Arrivals.subscribe()
    order_id = Ecto.UUID.generate()

    assert Arrivals.announce(order_id) == :ok
    assert_receive {:order_accepted, ^order_id}
  end
end
