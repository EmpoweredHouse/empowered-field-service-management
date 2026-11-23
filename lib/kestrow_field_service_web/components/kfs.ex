defmodule KestrowFieldServiceWeb.Kfs do
  @moduledoc """
  The design's small parts the pages share: the quiet state (a check and words), the link to
  where a fact lives, and the card that says a read failed, with Retry.
  """
  use Phoenix.Component

  alias KestrowFieldServiceWeb.Icons

  attr :kind, :atom, values: [:ok, :err, :muted], default: :ok
  attr :rest, :global
  slot :inner_block, required: true

  @doc "A normal state said in words, with a check: .state"
  def state(assigns) do
    ~H"""
    <span class={["state", @kind == :err && "state-err", @kind == :muted && "state-muted"]} {@rest}>
      <Icons.icon :if={@kind != :err} name={:check} size={14} stroke="2" />
      <Icons.icon :if={@kind == :err} name={:alert} size={14} stroke="2" />
      {render_slot(@inner_block)}
    </span>
    """
  end

  attr :retry, :string, default: "retry", doc: "the event Retry sends"
  attr :title, :string, default: "Could not load"
  slot :inner_block, required: true

  @doc "A read that failed: the outcome card with Retry."
  def failed(assigns) do
    ~H"""
    <div
      style="display: flex; flex-direction: column; align-items: flex-start; gap: 12px;"
      id="failed"
    >
      <EhosDesign.Components.outcome kind={:error} title={@title}>
        {render_slot(@inner_block)}
      </EhosDesign.Components.outcome>
      <button type="button" class="btn btn-secondary btn-sm" phx-click={@retry}>Retry</button>
    </div>
    """
  end
end
