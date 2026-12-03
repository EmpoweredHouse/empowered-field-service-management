defmodule KestrowFieldServiceWeb.LoadLive do
  @moduledoc """
  The crews' load, in three views a segment switches between: `/load`, each installer's hours a
  working day over eight weeks, a day opening beside the cell clicked, `?from=2027-01-04` starting
  them on that week's Monday instead of next week's; `/load/capacity`,
  capacity against demand by qualification (`?set=fd|security`), with the week's decision; and
  `/load/region`, where the crews go and the work at risk.
  """
  use KestrowFieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias KestrowFieldService.Load
  alias KestrowFieldServiceWeb.{Axis, LoadComponents, LoadViews}

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       selected: nil,
       set: :fd,
       renewing: nil,
       refusal: nil,
       key: Ecto.UUID.generate(),
       called: MapSet.new()
     )}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    set = if params["set"] == "security", do: :security, else: :fd

    {:noreply,
     socket
     |> assign(
       set: set,
       from: Axis.monday(params["from"]),
       selected: nil,
       page_title: title(socket.assigns.live_action)
     )
     |> load()}
  end

  @impl true
  def handle_event("select", %{"installer" => id, "day" => day}, socket) do
    selected = if socket.assigns.selected == {id, day}, do: nil, else: {id, day}
    {:noreply, assign(socket, :selected, selected)}
  end

  def handle_event("close", _params, socket), do: {:noreply, assign(socket, :selected, nil)}

  def handle_event("renew", %{"installer" => id}, socket),
    do: {:noreply, assign(socket, renewing: id, refusal: nil)}

  def handle_event("cancel_renewal", _params, socket),
    do: {:noreply, assign(socket, :renewing, nil)}

  def handle_event("record", %{"installer" => id, "renewal" => params}, socket)
      when is_map(params) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, _receipt} <- KestrowFieldService.Crews.renew(actor, id, params, socket.assigns.key) do
      {:noreply,
       socket |> assign(renewing: nil, refusal: nil, key: Ecto.UUID.generate()) |> load()}
    else
      {:error, _reason} ->
        {:noreply,
         assign(
           socket,
           :refusal,
           "The renewal could not be recorded. Check the date and try again."
         )}
    end
  end

  def handle_event("called", %{"order" => ref}, socket) do
    called = socket.assigns.called

    called =
      if MapSet.member?(called, ref),
        do: MapSet.delete(called, ref),
        else: MapSet.put(called, ref)

    {:noreply, assign(socket, :called, called)}
  end

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- read(socket.assigns.live_action, actor, socket.assigns) do
      assign(socket, view: view, error: nil)
    else
      {:error, reason} -> assign(socket, error: reason, view: nil)
    end
  end

  defp read(:by_installer, actor, assigns), do: Load.by_installer(actor, assigns.from)
  defp read(:capacity, actor, assigns), do: Load.capacity(actor, assigns.set)
  defp read(:region, actor, _assigns), do: Load.region(actor)

  defp title(:by_installer), do: "Crew load"
  defp title(:capacity), do: "Capacity"
  defp title(:region), do: "Region and risk"

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:load} counts={@counts} now={@view && @view.now}>
      <:crumbs>
        <span>Crew load</span><span aria-hidden="true">/</span><span class="here">{crumb(@live_action)}</span>
      </:crumbs>
      <:top_right :if={@live_action == :capacity and @view}>
        <span class="linked"><span class="dot dot-live"></span>Linked to Sales</span>
        <span class="num t3">{LoadViews.capacity_when(@view)}</span>
      </:top_right>
      <LoadComponents.by_installer
        :if={@live_action == :by_installer}
        view={@view}
        error={@error}
        selected={@selected}
      />
      <LoadViews.capacity
        :if={@live_action == :capacity}
        view={@view}
        error={@error}
        set={@set}
        renewing={@renewing}
        refusal={@refusal}
      />
      <LoadViews.region :if={@live_action == :region} view={@view} error={@error} called={@called} />
    </Layouts.app>
    """
  end

  defp crumb(:by_installer), do: "By installer"
  defp crumb(:capacity), do: "Capacity"
  defp crumb(:region), do: "Region and risk"
end
