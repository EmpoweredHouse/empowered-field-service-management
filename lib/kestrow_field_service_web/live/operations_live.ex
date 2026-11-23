defmodule KestrowFieldServiceWeb.OperationsLive do
  @moduledoc "Operations."
  use KestrowFieldServiceWeb, :live_view

  on_mount {KestrowFieldServiceWeb.SignedIn, :planner}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Operations")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:operations} counts={@counts}>
      <:crumbs><span class="here">Operations</span></:crumbs>
      <div class="content">
        <h1 class="title">Operations</h1>
      </div>
    </Layouts.app>
    """
  end
end
