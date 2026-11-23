defmodule KestrowFieldService.Fulfilment.Progress do
  @moduledoc """
  The stage an order has reached, from where it stands: the furthest stage of the process whose
  fact still holds. A crew released or a window rescheduled takes it back; a stage's first
  timestamp stays.
  """

  @type standing :: %{
          required(:status) => atom(),
          required(:crew_assigned) => boolean(),
          required(:kit_status) => atom() | nil,
          required(:kitting_at) => DateTime.t() | nil,
          optional(atom()) => term()
        }

  @doc "The stage of an order that stands as `standing` does."
  @spec stage(standing()) :: atom()
  def stage(standing) do
    cond do
      standing.status == :installed -> :installed
      standing.status == :on_site -> :on_site
      standing.crew_assigned -> :scheduled
      standing.kit_status == :ready -> :kitted
      standing.kitting_at != nil -> :kitting
      standing.status in [:window_confirmed, :site_not_ready] -> :window_confirmed
      true -> :received
    end
  end

  @doc "The stages, in the process's order, each with its place from 1."
  @spec stages() :: [{atom(), pos_integer()}]
  def stages,
    do:
      Enum.with_index(
        ~w(received window_confirmed kitting kitted scheduled on_site installed)a,
        1
      )

  @doc "Midnight UTC at the start of `day`, or nil."
  @spec start_of(Date.t() | nil) :: DateTime.t() | nil
  def start_of(nil), do: nil
  def start_of(day), do: DateTime.new!(day, ~T[00:00:00], "Etc/UTC")
end
