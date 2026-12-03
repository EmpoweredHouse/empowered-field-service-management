defmodule KestrowFieldServiceWeb.InboxLive do
  @moduledoc """
  The planner's inbox, `/inbox`: each order Sales hands over, answered within four working hours
  with a confirmed window or another one proposed. `?order=KO-0093` chooses one.

  An order Sales hands over drops in at the top at once: the page hears of it as it is accepted
  (`Inbox.subscribe/0`), a moment before the order can be read, so it looks again until the order
  is there. It also asks again every few seconds, which catches what it did not hear of: an answer
  given elsewhere, a deadline passing, an order accepted on another node.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias KestrowFieldService.Inbox
  alias KestrowFieldServiceWeb.{InboxComponents, Orders}

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @refresh_ms 5_000
  # How often, and how many times, it looks for an order it heard of before the order can be read.
  @look_ms 100
  @looks 20

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Inbox.subscribe()
      Process.send_after(self(), :refresh, @refresh_ms)
    end

    {:ok,
     socket
     |> assign(:page_title, "Orders to answer")
     |> assign(:mode, :confirm)
     |> assign(:proposal, nil)
     |> assign(:refusal, nil)
     |> assign(:seen, nil)
     |> assign(:arrived, MapSet.new())
     |> assign(:pulse, nil)
     |> assign(:just_answered, nil)
     |> assign(:key, Ecto.UUID.generate())}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, socket |> assign(reference: params["order"], just_answered: nil) |> load()}
  end

  @impl true
  def handle_info(:refresh, socket) do
    Process.send_after(self(), :refresh, @refresh_ms)
    {:noreply, load(socket)}
  end

  def handle_info({:order_accepted, order_id}, socket),
    do: handle_info({:look_for, order_id, @looks}, socket)

  def handle_info({:look_for, order_id, left}, socket) do
    socket = load(socket)

    if left > 1 and not waiting?(socket.assigns.view, order_id),
      do: Process.send_after(self(), {:look_for, order_id, left - 1}, @look_ms)

    {:noreply, socket}
  end

  @impl true
  def handle_event("choose", %{"order" => reference}, socket) do
    {:noreply,
     socket
     |> assign(mode: :confirm, proposal: nil, refusal: nil)
     |> push_patch(to: ~p"/inbox?#{[order: reference]}")}
  end

  def handle_event("propose", _params, socket) do
    {:noreply,
     assign(socket,
       mode: :propose,
       refusal: nil,
       proposal: InboxComponents.proposal(socket.assigns.view.chosen)
     )}
  end

  def handle_event("cancel", _params, socket),
    do: {:noreply, assign(socket, mode: :confirm, proposal: nil, refusal: nil)}

  def handle_event("change", %{"window" => params}, socket) when is_map(params),
    do: {:noreply, assign(socket, :proposal, params)}

  def handle_event("change", _params, socket), do: {:noreply, socket}

  def handle_event("confirm", _params, socket) do
    order = socket.assigns.view.chosen
    estimate = order.estimate

    answer(socket, fn actor ->
      Inbox.confirm(
        actor,
        order.order_id,
        estimate.earliest_start,
        estimate.estimated_end,
        socket.assigns.key
      )
    end)
  end

  def handle_event("send", %{"window" => params}, socket) when is_map(params) do
    order = socket.assigns.view.chosen
    socket = assign(socket, :proposal, params)

    # A window that starts or ends on an off day is refused where it is chosen, and never sent.
    if Orders.off_day(params),
      do: {:noreply, socket},
      else: answer(socket, &Inbox.propose(&1, order.order_id, params, socket.assigns.key))
  end

  def handle_event("send", _params, socket), do: handle_event("send", %{"window" => %{}}, socket)

  # A proposal sent another way waits for the customer; once they agreed, the planner confirms it.
  def handle_event("agree", _params, socket) do
    order = socket.assigns.view.chosen

    answer(socket, fn actor ->
      Inbox.confirm(
        actor,
        order.order_id,
        order.proposed_from,
        order.proposed_to,
        socket.assigns.key
      )
    end)
  end

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp answer(socket, issue) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, _receipt} <- issue.(actor) do
      {:noreply,
       socket
       |> assign(mode: :confirm, proposal: nil, refusal: nil, key: Ecto.UUID.generate())
       |> assign(:reference, socket.assigns.view.chosen.order_reference)
       |> assign(:just_answered, socket.assigns.view.chosen.order_id)
       |> load()}
    else
      {:error, reason} -> {:noreply, socket |> assign(:refusal, reason) |> load()}
    end
  end

  # The sidebar's count glows once when it rose since this page last drew it, and keeps its glow
  # while it stays, so drawing it again does not cut the glow short; it is plain on the first
  # draw and once it falls.
  defp pulse(_assigns, nil, _count), do: nil

  defp pulse(%{counts: counts, pulse: pulse}, _seen, count) do
    previous = Map.get(counts, :inbox, 0)

    cond do
      count > previous -> :inbox
      count == previous -> pulse
      true -> nil
    end
  end

  defp waiting?(nil, _order_id), do: false
  defp waiting?(view, order_id), do: Enum.any?(view.waiting, &(&1.order_id == order_id))

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Inbox.view(actor, socket.assigns.reference) do
      ids = MapSet.new(view.waiting, & &1.order_id)
      seen = socket.assigns.seen

      arrived =
        if seen,
          do: MapSet.union(socket.assigns.arrived, MapSet.difference(ids, seen)),
          else: socket.assigns.arrived

      count = length(view.waiting)

      socket
      |> assign(
        view: view,
        error: nil,
        seen: MapSet.union(seen || MapSet.new(), ids),
        arrived: arrived,
        pulse: pulse(socket.assigns, seen, count)
      )
      |> assign(
        :counts,
        Map.merge(socket.assigns.counts, %{inbox: count, crews: view.crews_waiting})
      )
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
      nav={:inbox}
      counts={@counts}
      pulse={@pulse}
      now={@view && @view.now}
    >
      <:crumbs>
        <span>Orders</span><span aria-hidden="true">/</span><span class="here">Inbox</span>
      </:crumbs>
      <InboxComponents.page
        view={@view}
        error={@error}
        mode={@mode}
        proposal={@proposal}
        refusal={@refusal}
        arrived={@arrived}
        just_answered={@just_answered}
        key={@key}
      />
    </Layouts.app>
    """
  end
end
