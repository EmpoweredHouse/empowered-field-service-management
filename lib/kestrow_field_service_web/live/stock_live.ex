defmodule KestrowFieldServiceWeb.StockLive do
  @moduledoc "Stock counts."
  use KestrowFieldServiceWeb, :live_view

  on_mount {KestrowFieldServiceWeb.SignedIn, :kitting}

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, :page_title, "Stock counts")}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} person={@person} nav={:stock} counts={@counts}>
      <:crumbs><span class="here">Stock counts</span></:crumbs>
      <div class="content">
        <h1 class="title">Stock counts</h1>
      </div>
    </Layouts.app>
    """
  end
end
