defmodule KestrowFieldServiceWeb.CrewsLive do
  @moduledoc """
  The orders waiting for a crew, `/crews`: each confirmed window with no crew booked yet, the
  earliest first, each opening its booking page, `/orders/:reference/crew`.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias KestrowFieldService.Crews
  alias KestrowFieldServiceWeb.CrewComponents

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, socket |> assign(:page_title, "Book crews") |> load()}

  @impl true
  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Crews.waiting(actor) do
      socket
      |> assign(view: view, error: nil)
      |> assign(:counts, Map.put(socket.assigns.counts, :crews, length(view.orders)))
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
      nav={:crews}
      counts={@counts}
      now={@view && @view.now}
    >
      <:crumbs>
        <span>Work</span><span aria-hidden="true">/</span><span class="here">Book crews</span>
      </:crumbs>
      <CrewComponents.waiting view={@view} error={@error} />
    </Layouts.app>
    """
  end
end
