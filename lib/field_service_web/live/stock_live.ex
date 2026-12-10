defmodule FieldServiceWeb.StockLive do
  @moduledoc """
  The warehouse's stock counts, `/stock`: what was last counted of each SKU, and a new count of
  one. The sidebar's second item for the warehouse; the design draws no screen of its own for it,
  so it is drawn with the kitting screen's parts.
  """
  use FieldServiceWeb, :live_view

  alias EhosContract.Auth.Session
  alias FieldService.{Kits, People}
  alias FieldServiceWeb.{FieldComponents, Format}

  on_mount {FieldServiceWeb.SignedIn, :kitting}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "Stock counts", counting: nil, counted: nil, refusal: nil)
     |> assign(:key, Ecto.UUID.generate())
     |> load()}
  end

  @impl true
  def handle_event("count", %{"sku" => sku}, socket),
    do: {:noreply, assign(socket, counting: sku, refusal: nil)}

  def handle_event("cancel", _params, socket), do: {:noreply, assign(socket, :counting, nil)}

  def handle_event("record", %{"sku" => sku, "count" => params}, socket) when is_map(params) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, _receipt} <- Kits.record_stock(actor, sku, params, socket.assigns.key) do
      {:noreply,
       socket
       |> assign(counting: nil, counted: sku, refusal: nil, key: Ecto.UUID.generate())
       |> load()}
    else
      {:error, %EhosContract.Rejection{invariant: :count_not_negative}} ->
        {:noreply, assign(socket, :refusal, "A count is never below zero.")}

      {:error, _reason} ->
        {:noreply, assign(socket, :refusal, "Give the count as a whole number.")}
    end
  end

  def handle_event("retry", _params, socket), do: {:noreply, load(socket)}

  defp load(socket) do
    with {:ok, actor} <- Session.actor(socket.assigns.session),
         {:ok, view} <- Kits.stock(actor) do
      assign(socket, view: view, error: nil, counts?: People.may?(actor, "record_stock"))
    else
      {:error, reason} -> assign(socket, error: reason, view: nil, counts?: false)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app
      flash={@flash}
      person={@person}
      nav={:stock}
      counts={@counts}
      now={@view && @view.now}
      linked={false}
    >
      <:crumbs>
        <span>Warehouse</span><span aria-hidden="true">/</span><span class="here">Stock counts</span>
      </:crumbs>
      <div class="content">
        <div class="head in" style="--i: 0;">
          <div style="display: flex; flex-direction: column; gap: 6px;">
            <h1 class="title">Stock counts</h1>
            <p class="sub">
              What was last counted of each SKU. A count is not reserved: kits draw on it as lines are marked in stock.
            </p>
          </div>
        </div>
        <FieldComponents.failed :if={@error}>
          The stock counts could not be read just now.
        </FieldComponents.failed>
        <section
          :if={@view}
          class="card in"
          style="--i: 1; display: flex; flex-direction: column; min-height: 0; overflow: hidden; max-width: 760px;"
          aria-label="Stock counts"
          id="stock"
        >
          <div
            class="kit-line"
            style="grid-template-columns: minmax(0, 1fr) 80px 160px 140px; padding-top: 12px; padding-bottom: 6px; font-family: var(--mono); font-size: 11px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-tertiary);"
          >
            <span>SKU</span><span style="text-align: right;">On hand</span><span>Counted</span><span></span>
          </div>
          <div style="min-height: 0; overflow-y: auto;">
            <div
              :for={level <- @view.levels}
              class={["kit-line", @counted == level.sku && "flash-once"]}
              style="grid-template-columns: minmax(0, 1fr) 80px 160px 140px; min-height: 40px;"
              id={"stock-#{level.sku}"}
            >
              <span class="num" style="color: var(--text-primary);">{level.sku}</span>
              <span class="num strong" style="text-align: right;">{level.on_hand}</span>
              <span class="num t3">{Format.stamp(level.counted_at, " · ")}</span>
              <div style="text-align: right;">
                <button
                  :if={@counts? and @counting != level.sku}
                  type="button"
                  class="btn btn-secondary btn-sm"
                  style="height: 28px; padding: 0 10px;"
                  phx-click="count"
                  phx-value-sku={level.sku}
                  id={"count-#{level.sku}"}
                >
                  Count again
                </button>
                <.form
                  :if={@counting == level.sku}
                  for={%{}}
                  as={:count}
                  phx-submit="record"
                  id={"record-#{level.sku}"}
                  style="display: flex; gap: 6px; justify-content: flex-end;"
                >
                  <input type="hidden" name="sku" value={level.sku} />
                  <input
                    type="number"
                    name="count[on_hand]"
                    value={level.on_hand}
                    min="0"
                    class="input"
                    style="height: 28px; width: 70px; font-size: 13px;"
                    aria-label="On hand"
                  />
                  <button
                    type="submit"
                    class="btn btn-primary btn-sm"
                    style="height: 28px; padding: 0 10px;"
                  >Record</button>
                </.form>
              </div>
            </div>
            <p :if={@view.levels == []} class="cap" style="padding: 18px;">No SKU counted yet.</p>
          </div>
          <p :if={@refusal} class="err" style="padding: 10px 18px;" id="refusal">{@refusal}</p>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
