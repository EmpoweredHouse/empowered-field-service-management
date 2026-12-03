defmodule KestrowFieldServiceWeb.OperationsLive do
  @moduledoc """
  The operations dashboard, `/operations`: the promises kept and the work done over the weeks
  behind, the crews' utilisation back and ahead, the decisions of the week, and where the open
  orders stand. `?range=12w6w|4w2w` and `?region=north|midlands` narrow it.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias KestrowFieldService.Operations
  alias KestrowFieldServiceWeb.OperationsComponents

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, assign(socket, page_title: "Operations", picking: false)}

  @impl true
  def handle_params(params, _uri, socket) do
    range = if params["range"] == "4w2w", do: :short, else: :long

    region =
      case params["region"] do
        "north" -> :north
        "midlands" -> :midlands
        _all -> nil
      end

    {:noreply, socket |> assign(range: range, region: region, picking: false) |> load()}
  end

  @impl true
  def handle_event("pick", _params, socket),
    do: {:noreply, assign(socket, :picking, not socket.assigns.picking)}

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Operations.view(actor, socket.assigns.range, socket.assigns.region) do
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
      nav={:operations}
      counts={@counts}
      now={@view && @view.now}
    >
      <:crumbs>
        <span>Report</span><span aria-hidden="true">/</span><span class="here">Operations</span>
      </:crumbs>
      <OperationsComponents.page
        view={@view}
        error={@error}
        range={@range}
        region={@region}
        picking={@picking}
      />
    </Layouts.app>
    """
  end
end
