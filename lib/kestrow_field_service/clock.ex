defmodule KestrowFieldService.Clock do
  @moduledoc """
  The time, as a way out of the application (docs/elixir.md, "Behaviours"). In tests it is
  `KestrowFieldService.ClockMock`: a test that must say what time it is expects it there, a test on
  `DataCase` or `ConnCase` otherwise gets the real clock from `setup_mocks/1`, and any other test
  that reaches it, or a process that test did not start, stubs or allows it first.
  """

  use Boundary

  @doc "Now, in UTC."
  @callback now() :: DateTime.t()

  @doc "Today, in London: the business's day."
  @callback today() :: Date.t()

  @zone "Europe/London"

  @doc "The business's time zone: every business date and \"today\" is London's."
  @spec zone() :: String.t()
  def zone, do: @zone

  @doc "The day `at` falls on in London."
  @spec date_of(DateTime.t()) :: Date.t()
  def date_of(%DateTime{} = at), do: at |> DateTime.shift_zone!(@zone) |> DateTime.to_date()

  @doc "Midnight in London at the start of `day`, in UTC, as the log keeps a time."
  @spec midnight(Date.t()) :: DateTime.t()
  def midnight(%Date{} = day),
    do: day |> DateTime.new!(~T[00:00:00], @zone) |> DateTime.shift_zone!("Etc/UTC")

  @impl_module Application.compile_env!(:kestrow_field_service, [__MODULE__, :impl])

  @doc "The implementation `config/*.exs` chose."
  @spec current() :: module()
  def current, do: @impl_module
end

defmodule KestrowFieldService.ClockImpl do
  @moduledoc false
  @behaviour KestrowFieldService.Clock

  @impl true
  def now, do: DateTime.utc_now()

  @impl true
  def today, do: KestrowFieldService.Clock.date_of(DateTime.utc_now())
end
