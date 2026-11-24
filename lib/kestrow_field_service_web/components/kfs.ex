defmodule KestrowFieldServiceWeb.Kfs do
  @moduledoc """
  The design's small parts the pages share: the quiet state (a check and words), the link to
  where a fact lives, a time axis's way back and on, the field a day is chosen in, and the card
  that says a read failed, with Retry.
  """
  use Phoenix.Component

  alias KestrowFieldServiceWeb.{Format, Icons}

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

  attr :back, :string, required: true, doc: "the page with the axis a step earlier"
  attr :today, :string, required: true, doc: "the page with the axis at today"
  attr :forward, :string, required: true, doc: "the page with the axis a step later"
  attr :at_today, :boolean, required: true, doc: "whether the axis is at today"
  attr :step, :string, default: "two weeks"

  @doc "A time axis's way back, on, and to today, beside a chart's other segments: .seg"
  def weeks(assigns) do
    ~H"""
    <nav class="seg" aria-label="Weeks shown" id="weeks">
      <.link
        patch={@back}
        style="padding: 0 8px;"
        aria-label={"Back #{@step}"}
        title={"Back #{@step}"}
        id="weeks-back"
      ><Icons.icon name={:back} size={14} stroke="1.8" /></.link>
      <.link
        patch={@today}
        class={@at_today && "on"}
        aria-current={@at_today && "date"}
        id="weeks-today"
      >Today</.link>
      <.link
        patch={@forward}
        style="padding: 0 8px;"
        aria-label={"On #{@step}"}
        title={"On #{@step}"}
        id="weeks-forward"
      ><Icons.icon name={:forward} size={14} stroke="1.8" /></.link>
    </nav>
    """
  end

  attr :id, :string, required: true, doc: "the input's, unique on the page, which the hook needs"
  attr :name, :string, required: true
  attr :value, :any, default: nil, doc: "the day, a Date or its ISO 8601 text"
  attr :label, :string, required: true
  attr :style, :string, default: nil, doc: "the field's own style, such as flex: 1"

  @doc """
  A day chosen from the browser's calendar, drawn as the design's field (.date-input): the day
  in words over a transparent date input, which a click anywhere on the field opens, and which
  writes the day chosen into the words at once.
  """
  def date_field(assigns) do
    assigns = assign(assigns, :day, day(assigns.value))

    ~H"""
    <label class="field" style={@style}>
      {@label}<span class="input date-input" style="width: 100%;"><Icons.icon
        name={:calendar}
        size={14}
      /><span data-day>{@day && Format.day_year(@day)}</span><input
        type="date"
        name={@name}
        value={if @day, do: Date.to_iso8601(@day), else: @value}
        id={@id}
        phx-hook=".DatePicker"
        aria-label={@label}
      /></span>
    </label>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".DatePicker">
      // A transparent date input opens no calendar on a click in Chrome: the page asks for it.
      const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
      const MONTHS = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

      export default {
        mounted() {
          this.el.addEventListener("click", () => { try { this.el.showPicker() } catch (_e) {} })
          this.el.addEventListener("change", () => {
            const words = this.el.parentElement.querySelector("[data-day]")
            const [y, m, d] = this.el.value.split("-").map(Number)
            if (!words) return
            if (!y || !m || !d) { words.textContent = ""; return }
            const day = new Date(Date.UTC(y, m - 1, d))
            words.textContent = `${DAYS[day.getUTCDay()]} ${d} ${MONTHS[m - 1]} ${y}`
          })
        }
      }
    </script>
    """
  end

  defp day(%Date{} = date), do: date

  defp day(iso) when is_binary(iso) do
    case Date.from_iso8601(iso) do
      {:ok, date} -> date
      {:error, _reason} -> nil
    end
  end

  defp day(_none), do: nil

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
