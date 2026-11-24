defmodule KestrowFieldServiceWeb.OrderLive do
  @moduledoc """
  One order, `/orders/:reference`: its stages planned against reached, its window and crew, its
  lines and kit in one line, and every fact of it from site and office, newest first. The planner
  reschedules its window from here.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhOsContract.Auth.Session
  alias KestrowFieldService.{OrderView, Shell}
  alias KestrowFieldServiceWeb.{OrderComponents, Orders, Reschedule}

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(filter: :all, open: MapSet.new(), rescheduling: nil, refusal: nil)
     |> assign(:key, Ecto.UUID.generate())}
  end

  @impl true
  def handle_params(%{"reference" => reference}, _uri, socket) do
    {:noreply,
     socket |> assign(:reference, reference) |> assign(:page_title, reference) |> load()}
  end

  @impl true
  def handle_event("filter", %{"filter" => filter}, socket),
    do: {:noreply, assign(socket, :filter, if(filter == "site", do: :site, else: :all))}

  def handle_event("spec", %{"line" => line}, socket) do
    open = socket.assigns.open

    open =
      if MapSet.member?(open, line), do: MapSet.delete(open, line), else: MapSet.put(open, line)

    {:noreply, assign(socket, :open, open)}
  end

  def handle_event("reschedule_open", _params, socket) do
    params = Reschedule.params(socket.assigns.view.order, "site_not_ready")
    {:noreply, assign(socket, rescheduling: params, refusal: nil)}
  end

  def handle_event("reschedule_cancel", _params, socket),
    do: {:noreply, assign(socket, rescheduling: nil, refusal: nil)}

  def handle_event("reschedule_change", %{"window" => params}, socket) when is_map(params),
    do: {:noreply, assign(socket, :rescheduling, params)}

  # A window that starts or ends on an off day is refused where it is chosen, and never sent.
  def handle_event("reschedule", %{"window" => params}, socket) when is_map(params) do
    if Orders.off_day(params),
      do: {:noreply, assign(socket, rescheduling: params, refusal: nil)},
      else: reschedule(socket, params)
  end

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp reschedule(socket, params) do
    order = socket.assigns.view.order

    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, _receipt} <-
           OrderView.reschedule(actor, order.order_id, params, socket.assigns.key) do
      # A window moved off its crew's days waits for a crew again: the sidebar counts it.
      {:noreply,
       socket
       |> assign(rescheduling: nil, refusal: nil, key: Ecto.UUID.generate())
       |> assign(:counts, Shell.counts(actor))
       |> load()}
    else
      {:error, reason} ->
        {:noreply, assign(socket, rescheduling: params, refusal: Reschedule.refusal(reason))}
    end
  end

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- OrderView.view(actor, socket.assigns.reference) do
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
        <.link navigate={~p"/schedule"}>Schedule</.link><span aria-hidden="true">/</span><span class="here num">{@reference}</span>
      </:crumbs>
      <OrderComponents.page
        view={@view}
        error={@error}
        reference={@reference}
        filter={@filter}
        open={@open}
        rescheduling={@rescheduling}
        refusal={@refusal}
      />
    </Layouts.app>
    """
  end
end
