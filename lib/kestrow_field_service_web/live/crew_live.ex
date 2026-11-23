defmodule KestrowFieldServiceWeb.CrewLive do
  @moduledoc "Crew assignment."
  use KestrowFieldServiceWeb, :live_view

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Crew assignment")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:crews} counts={@counts}>
      <:crumbs><span class="here">Crew</span></:crumbs>
      <div class="content">
        <h1 class="title">Crew assignment</h1>
      </div>
    </Layouts.app>
    """
  end
end
