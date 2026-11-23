defmodule KestrowFieldServiceWeb.LoadLive do
  @moduledoc "Crew load."
  use KestrowFieldServiceWeb, :live_view

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Crew load")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:load} counts={@counts}>
      <:crumbs><span class="here">Crew load</span></:crumbs>
      <div class="content">
        <h1 class="title">Crew load</h1>
      </div>
    </Layouts.app>
    """
  end
end
