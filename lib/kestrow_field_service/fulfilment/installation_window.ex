defmodule KestrowFieldService.Fulfilment.InstallationWindow do
  @moduledoc """
  `Orders`' `installation_window`: from the moment an order's window is confirmed until it is
  installed, it opens the window on its first day (which starts the promise to install within
  it) and remembers the crew, so a rescheduled window releases everyone booked for the old one.
  A window opens at midnight in London of its first day.
  """

  use KestrowFieldService.Contracts.Orders, process_manager: :installation_window

  @impl true
  def window_rescheduled(%WindowRescheduled{order_id: order_id}, state) do
    issue(
      for installer_id <- state.crew,
          do: %ReleaseInstaller{
            order_id: order_id,
            installer_id: installer_id,
            reason: :window_rescheduled
          }
    )
  end

  @impl true
  def order_installed(%OrderInstalled{order_id: order_id}, state) do
    issue(
      for installer_id <- state.crew,
          do: %EndBooking{order_id: order_id, installer_id: installer_id}
    )
  end

  @impl true
  def window_opens(state), do: issue(%OpenWindow{order_id: state.order_id})

  @impl true
  def evolve(state, %WindowConfirmed{window_from: from}), do: %{state | opens_at: opens_at(from)}

  def evolve(state, %WindowRescheduled{window_from: from}),
    do: %{state | opens_at: opens_at(from)}

  def evolve(state, %InstallerAssigned{installer_id: id}),
    do: %{state | crew: Enum.uniq(state.crew ++ [id])}

  def evolve(state, %InstallerReleased{installer_id: id}), do: %{state | crew: state.crew -- [id]}
  def evolve(state, _), do: state

  defp opens_at(day), do: KestrowFieldService.Clock.midnight(day)
end
