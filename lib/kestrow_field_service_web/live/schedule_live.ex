defmodule KestrowFieldServiceWeb.ScheduleLive do
  @moduledoc """
  The schedule, `/schedule`: every open order on one time axis of working days, its kit drawn up
  to the day it is ready, its window, what moved, and a note only where something is wrong.
  `?region=north|midlands` keeps one region, and `?from=2027-01-04` starts the axis on that week's
  Monday instead of last week's.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias KestrowFieldService.Schedule
  alias KestrowFieldServiceWeb.{Axis, ScheduleComponents}

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Schedule")}

  @impl true
  def handle_params(params, _uri, socket) do
    region =
      case params["region"] do
        "north" -> :north
        "midlands" -> :midlands
        _all -> nil
      end

    {:noreply, socket |> assign(:from, Axis.monday(params["from"])) |> region(region)}
  end

  # The axis moves over what was read for the region; another region, the first visit, or a read
  # that failed reads anew.
  defp region(%{assigns: %{view: %{region: region}, error: nil}} = socket, region), do: socket
  defp region(socket, region), do: socket |> assign(:region, region) |> load()

  @impl true
  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Schedule.view(actor, socket.assigns.region) do
      assign(socket, view: view, error: nil)
    else
      {:error, reason} -> assign(socket, error: reason, view: Map.get(socket.assigns, :view))
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      person={@person}
      nav={:schedule}
      counts={@counts}
      now={@view && @view.now}
    >
      <:crumbs>
        <span>Plan</span><span aria-hidden="true">/</span><span class="here">Schedule</span>
      </:crumbs>
      <ScheduleComponents.page view={@view} error={@error} region={@region} from={@from} />
    </Layouts.app>
    """
  end
end
