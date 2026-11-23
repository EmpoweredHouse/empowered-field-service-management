defmodule KestrowFieldServiceWeb.TimelineLive do
  @moduledoc "Timeline."
  use KestrowFieldServiceWeb, :live_view

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Timeline")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:schedule} counts={@counts}>
      <:crumbs><span class="here">Timeline</span></:crumbs>
      <div class="content">
        <h1 class="title">Timeline</h1>
      </div>
    </Layouts.app>
    """
  end
end
