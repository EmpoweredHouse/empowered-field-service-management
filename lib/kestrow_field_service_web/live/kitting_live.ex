defmodule KestrowFieldServiceWeb.KittingLive do
  @moduledoc """
  The warehouse's kits, `/kitting`: every kit whose crew has not started, each kit's ready-by day
  against the crew's first day, and the lines of the kit chosen (`?kit=KO-0092`), each marked in
  stock, ordered with the supplier's day, or received. `?show=attention|ready` filters the list.
  The planner sees the same board, without the marks, which are the warehouse's.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias KestrowFieldService.{Kits, People}
  alias KestrowFieldServiceWeb.KittingComponents

  on_mount {KestrowFieldServiceWeb.SignedIn, :kitting}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Kits to gather")
     |> assign(flashed: nil, completed: nil, refusal: nil, ordering: nil)
     |> assign(:key, Ecto.UUID.generate())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    show =
      if params["show"] in ["attention", "ready"],
        do: String.to_existing_atom(params["show"]),
        else: :all

    {:noreply,
     socket
     |> assign(reference: params["kit"] || params["order"], show: show, ordering: nil)
     |> load()}
  end

  @impl true
  def handle_event("pick", %{"kit" => reference}, socket),
    do: {:noreply, push_patch(socket, to: kitting_path(reference, socket.assigns.show))}

  def handle_event("show", %{"show" => show}, socket),
    do: {:noreply, push_patch(socket, to: kitting_path(socket.assigns.reference, show))}

  def handle_event("in_stock", %{"sku" => sku}, socket),
    do: mark(socket, sku, &Kits.mark_in_stock(&1, &2, sku, &3))

  def handle_event("received", %{"sku" => sku}, socket),
    do: mark(socket, sku, &Kits.mark_received(&1, &2, sku, &3))

  def handle_event("order", %{"sku" => sku}, socket),
    do: {:noreply, assign(socket, ordering: sku, refusal: nil)}

  def handle_event("cancel_order", _params, socket),
    do: {:noreply, assign(socket, :ordering, nil)}

  def handle_event("ordered", %{"sku" => sku, "line" => params}, socket) when is_map(params),
    do: mark(socket, sku, &Kits.mark_ordered(&1, &2, sku, params, &3))

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp mark(socket, sku, issue) do
    kit = socket.assigns.view.chosen

    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, _receipt} <- issue.(actor, kit.order_id, socket.assigns.key) do
      socket =
        socket
        |> assign(
          flashed: {kit.order_id, sku},
          refusal: nil,
          ordering: nil,
          key: Ecto.UUID.generate()
        )
        |> assign(:reference, kit.order_reference)
        |> load()

      completed = if socket.assigns.view.chosen.kit_status == :ready, do: kit.order_id

      {:noreply, assign(socket, :completed, completed)}
    else
      {:error, reason} -> {:noreply, socket |> assign(:refusal, {sku, reason}) |> load()}
    end
  end

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Kits.view(actor, socket.assigns.reference) do
      counts =
        if socket.assigns.person.role == :warehouse,
          do: %{attention: length(view.attention)},
          else: socket.assigns.counts

      socket
      |> assign(view: view, error: nil, marks?: People.may?(actor, "mark_in_stock"))
      |> assign(:counts, counts)
    else
      {:error, reason} ->
        assign(socket, error: reason, view: Map.get(socket.assigns, :view), marks?: false)
    end
  end

  defp kitting_path(nil, show), do: ~p"/kitting?#{query(show)}"
  defp kitting_path(reference, show), do: ~p"/kitting?#{[kit: reference] ++ query(show)}"

  defp query(show) when show in [:all, "all"], do: []
  defp query(show), do: [show: show]

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      person={@person}
      nav={:kitting}
      counts={@counts}
      now={@view && @view.now}
      linked={false}
    >
      <:crumbs>
        <span>{if @person.role == :warehouse, do: "Warehouse", else: "Work"}</span><span aria-hidden="true">/</span><span class="here">Kitting</span>
      </:crumbs>
      <KittingComponents.page
        view={@view}
        error={@error}
        show={@show}
        marks?={@marks?}
        flashed={@flashed}
        completed={@completed}
        refusal={@refusal}
        ordering={@ordering}
      />
    </Layouts.app>
    """
  end
end
