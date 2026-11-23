defmodule KestrowFieldServiceWeb.ScheduleLive do
  @moduledoc "Schedule."
  use KestrowFieldServiceWeb, :live_view

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Schedule")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:schedule} counts={@counts}>
      <:crumbs><span class="here">Schedule</span></:crumbs>
      <div class="content">
        <h1 class="title">Schedule</h1>
      </div>
    </Layouts.app>
    """
  end
end
