defmodule KestrowFieldServiceWeb.CrewLive do
  @moduledoc """
  Booking a crew, `/orders/:reference/crew`: every installer ranked for the order's window, the
  ones who cannot take it each saying why, the pairs to book, both qualified, and where the order
  stands among those waiting for a crew (`/crews` lists them). The first installer whose
  certificate ends before the window explains themselves a moment after the page opens.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhOsContract.Auth.Session
  alias KestrowFieldService.Crews
  alias KestrowFieldServiceWeb.CrewComponents

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @explain_ms 1_800
  # The ranking follows a booking or a renewal a moment later (`crew_suggestions` reads the log
  # after the commit), so the page asks again then.
  @settle_ms 600

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "Book a crew")
     |> assign(pair: 0, open: nil, booked: nil, refusal: nil, renewing: nil)
     |> assign(:key, Ecto.UUID.generate())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket = socket |> assign(:reference, params["reference"]) |> load()

    if connected?(socket) and socket.assigns.open == nil,
      do: Process.send_after(self(), :explain, @explain_ms)

    {:noreply, socket}
  end

  @impl true
  def handle_info(:explain, %{assigns: %{view: %{order: %{}} = view, open: nil}} = socket) do
    expiring = Enum.find(view.installers, &(&1.fit == :qualification_expires))
    {:noreply, assign(socket, :open, expiring && expiring.installer_id)}
  end

  def handle_info(:explain, socket), do: {:noreply, socket}
  def handle_info(:refresh, socket), do: {:noreply, load(socket)}

  @impl true
  def handle_event("pair", %{"pair" => index}, socket),
    do: {:noreply, assign(socket, pair: String.to_integer(index), refusal: nil)}

  def handle_event("toggle", %{"installer" => id}, socket) do
    open = if socket.assigns.open == id, do: false, else: id
    {:noreply, assign(socket, open: open, renewing: nil)}
  end

  def handle_event("assign", _params, socket) do
    view = socket.assigns.view
    pair = Enum.at(view.pairs, socket.assigns.pair)
    ids = Enum.map(pair.installers, & &1.installer_id)

    with {:ok, actor} <- Session.actor(socket.assigns.session),
         :ok <- Crews.assign(actor, view.order.order_id, ids, socket.assigns.key) do
      Process.send_after(self(), :refresh, @settle_ms)

      {:noreply,
       socket
       |> assign(booked: pair.installers, refusal: nil, key: Ecto.UUID.generate())
       |> load()}
    else
      {:error, installer_id, reason, _booked} ->
        {:noreply, socket |> assign(:refusal, {installer_id, reason}) |> load()}

      {:error, reason} ->
        {:noreply, assign(socket, :refusal, {nil, reason})}
    end
  end

  def handle_event("release", %{"installer" => id}, socket) do
    act(socket, &Crews.release(&1, socket.assigns.view.order.order_id, id, socket.assigns.key))
  end

  def handle_event("renew", %{"installer" => id}, socket),
    do: {:noreply, assign(socket, :renewing, id)}

  def handle_event("record", %{"installer" => id, "renewal" => params}, socket)
      when is_map(params) do
    socket = assign(socket, :renewing, nil)
    act(socket, &Crews.renew(&1, id, params, socket.assigns.key))
  end

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp act(socket, issue) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, _receipt} <- issue.(actor) do
      Process.send_after(self(), :refresh, @settle_ms)
      {:noreply, socket |> assign(refusal: nil, key: Ecto.UUID.generate()) |> load()}
    else
      {:error, reason} -> {:noreply, assign(socket, :refusal, {nil, reason})}
    end
  end

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Crews.view(actor, socket.assigns.reference) do
      socket
      |> assign(view: view, error: nil)
      |> assign(:counts, Map.put(socket.assigns.counts, :crews, length(view.waiting)))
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
        <.link navigate={~p"/inbox"}>Orders</.link><span aria-hidden="true">/</span>
        <%= if @view && @view.order do %>
          <span class="num">{@view.order.order_reference}</span><span aria-hidden="true">/</span>
        <% end %>
        <span class="here">Crew</span>
      </:crumbs>
      <CrewComponents.page
        view={@view}
        error={@error}
        pair={@pair}
        open={@open}
        booked={@booked}
        refusal={@refusal}
        renewing={@renewing}
      />
    </Layouts.app>
    """
  end
end
