defmodule KestrowFieldServiceWeb.KittingComponents do
  @moduledoc """
  Kitting as the design draws it: every open kit against its crew's first day, grouped and
  filtered, and the chosen kit's lines with their marks; the note that says what to do about the
  kit, and the banner once it is complete.
  """
  use KestrowFieldServiceWeb, :html

  alias KestrowFieldService.WorkingDays
  alias KestrowFieldServiceWeb.{Format, Icons, Kfs, Orders, Sites}

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :show, :atom, required: true
  attr :marks?, :boolean, default: false
  attr :flashed, :any, default: nil
  attr :completed, :any, default: nil
  attr :refusal, :any, default: nil
  attr :ordering, :string, default: nil

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <Kfs.failed>The kits could not be read just now.</Kfs.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def page(assigns) do
    assigns = assign(assigns, :groups, groups(assigns.view, assigns.show))

    ~H"""
    <div class="content">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">Kits to gather</h1>
          <p class="sub">Mark each line in stock, ordered with the supplier's day, or received.</p>
        </div>
      </div>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 640px minmax(0, 1fr); gap: 24px;">
        <section
          class="card in"
          style="--i: 1; display: flex; flex-direction: column; min-height: 0; overflow: hidden;"
          aria-label="Open kits"
        >
          <div class="card-head" style="padding: 10px 14px 10px 18px;">
            <h2 class="h4">Every open kit</h2>
            <span class="cap">ready by against the crew's first day</span>
            <div class="seg" style="margin-left: auto;" role="tablist" aria-label="Show">
              <button
                type="button"
                class={@show == :all && "on"}
                phx-click="show"
                phx-value-show="all"
                id="show-all"
              >
                All<span class="n">{length(@view.kits)}</span>
              </button>
              <button
                type="button"
                class={@show == :attention && "on"}
                phx-click="show"
                phx-value-show="attention"
                id="show-attention"
              >
                Attention<span class="n">{length(@view.attention)}</span>
              </button>
              <button
                type="button"
                class={@show == :ready && "on"}
                phx-click="show"
                phx-value-show="ready"
                id="show-ready"
              >
                Ready<span class="n">{Enum.count(@view.kits, &(&1.flag == :ready))}</span>
              </button>
            </div>
          </div>
          <div
            class="kit-row"
            style="height: 30px; font-family: var(--mono); font-size: 11px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-tertiary);"
          >
            <span>Order</span><span>Site</span><span>Kit</span><span>Ready by</span><span title="The crew's first day on site">Starts</span><span
              style="text-align: right;"
              title="Working days between the kit being ready and the crew's first day"
            >Spare days</span>
          </div>
          <div style="min-height: 0; overflow-y: auto;">
            <div
              :for={{label, kits} <- @groups}
              id={"group-#{label |> String.downcase() |> String.replace(~r/[^a-z]+/, "-")}"}
            >
              <div
                class="eyebrow"
                style="padding: 8px 14px 5px; border-bottom: 1px solid var(--border-faint); background: var(--surface-2);"
              >
                {label}
              </div>
              <.kit_row
                :for={kit <- kits}
                kit={kit}
                view={@view}
                chosen?={@view.chosen && @view.chosen.order_id == kit.order_id}
              />
            </div>
            <div :if={@groups == []} class="cap fade" style="padding: 18px;" id="kits-empty">
              {empty(@show, @view)}
            </div>
          </div>
        </section>

        <.kit
          :if={@view.chosen}
          kit={@view.chosen}
          view={@view}
          marks?={@marks?}
          flashed={@flashed}
          completed={@completed}
          refusal={@refusal}
          ordering={@ordering}
        />
      </div>
    </div>
    """
  end

  attr :kit, :map, required: true
  attr :view, :map, required: true
  attr :chosen?, :boolean, default: false

  defp kit_row(assigns) do
    ~H"""
    <button
      type="button"
      class={["kit-row", @chosen? && "sel"]}
      phx-click="pick"
      phx-value-kit={@kit.order_reference}
      aria-pressed={to_string(@chosen?)}
      id={"kit-#{@kit.order_reference}"}
    >
      <span class={["num", if(strong?(@kit), do: "strong", else: "t2")]}>{@kit.order_reference}</span>
      <span
        class="kit-cut"
        style={strong?(@kit) && "color: var(--text-primary);"}
        title={Sites.short(@kit.site_address)}
      >
        {Sites.short(@kit.site_address)}
      </span>
      <span>
        <Kfs.state :if={@kit.flag == :ready}>Ready</Kfs.state>
        <span :if={@kit.flag != :ready}>{kit_word(@kit.kit_status)}</span>
      </span>
      <span>{ready_by(@kit, @view.today)}</span>
      <span>{if @kit.starts_on, do: Format.day(@kit.starts_on), else: "not yet"}</span>
      <span style="text-align: right; display: flex; align-items: center; justify-content: flex-end; gap: 6px;">
        <span
          :if={new?(@kit, @view.now)}
          class="dot dot-live"
          title={"New at #{Format.clock(@kit.received_at)}, no window yet"}
        ></span>
        <.flag kit={@kit} now={@view.now} />
      </span>
    </button>
    """
  end

  attr :kit, :map, required: true
  attr :now, :any, required: true

  defp flag(%{kit: %{flag: :late}} = assigns),
    do:
      ~H|<span class="badge badge-error">{Format.plural(-@kit.spare, "day", "days")} late</span>|

  defp flag(%{kit: %{flag: :tight}} = assigns),
    do: ~H|<span class="badge badge-ink">Tight · {@kit.spare}</span>|

  defp flag(%{kit: %{flag: :spare}} = assigns), do: ~H|<span class="num t2">{@kit.spare}</span>|

  defp flag(%{kit: %{flag: :no_window}} = assigns) do
    ~H|<span :if={new?(@kit, @now)} class="t3">new</span>|
  end

  defp flag(assigns), do: ~H""

  attr :kit, :map, required: true
  attr :view, :map, required: true
  attr :marks?, :boolean, default: false
  attr :flashed, :any, default: nil
  attr :completed, :any, default: nil
  attr :refusal, :any, default: nil
  attr :ordering, :string, default: nil

  defp kit(assigns) do
    assigns =
      assign(assigns,
        complete?: assigns.kit.flag == :ready,
        pct: round(assigns.kit.lines_ready * 100 / max(length(assigns.kit.lines), 1))
      )

    ~H"""
    <section
      class="card in"
      style="--i: 2; display: flex; flex-direction: column; min-height: 0; overflow: hidden;"
      aria-label="Kit lines"
      id="kit"
    >
      <div style="padding: 14px 18px 12px; border-bottom: 1px solid var(--border-faint); display: flex; flex-direction: column; gap: 8px;">
        <div style="display: flex; align-items: center; gap: 10px;">
          <span class="num strong">{@kit.order_reference}</span>
          <span class="cap" style="margin-left: auto;">{@kit.customer_name}</span>
        </div>
        <h2 class="h3">{@kit.site_address}</h2>
        <div style="display: grid; grid-template-columns: 120px 120px minmax(0, 1fr); gap: 12px;">
          <div>
            <div class="eyebrow">Ready by</div>
            <div class="strong" style="margin-top: 3px;" id="kit-ready-by">
              {ready_long(@kit, @view.today)}
            </div>
          </div>
          <div>
            <div class="eyebrow">Crew starts</div>
            <div class="strong" style="margin-top: 3px;">
              {if @kit.starts_on, do: Format.day(@kit.starts_on), else: "No window yet"}
            </div>
          </div>
          <div style="min-width: 0;">
            <div class="eyebrow">Crew</div>
            <div class="t2 kit-cut" style="margin-top: 3px;">
              {if @kit.crew == [], do: "Not booked", else: Enum.join(@kit.crew, ", ")}
            </div>
          </div>
        </div>
        <div style="display: flex; align-items: center; gap: 10px;">
          <div style="flex: 1; height: 6px; border-radius: 3px; background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-faint); overflow: hidden;">
            <div
              class="kit-bar"
              style={"width: #{@pct}%; background: #{if @complete?, do: "var(--accent-mark)", else: "var(--text-primary)"};"}
            >
            </div>
          </div>
          <span class="num t2" style="white-space: nowrap;" id="kit-progress">{@kit.lines_ready} of {length(
            @kit.lines
          )} lines ready</span>
        </div>
      </div>

      <div
        :if={@complete?}
        class="in"
        style="margin: 14px 18px 0; padding: 14px 16px; border-radius: 10px; background: var(--accent-soft); border: 1px solid var(--accent-border); display: flex; gap: 14px; align-items: center;"
        id="kit-complete"
      >
        <div class={["kit-disc", @completed == @kit.order_id && "pulse-once"]}>
          <svg
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="none"
            stroke="#0B0B0C"
            stroke-width="2.2"
            stroke-linejoin="miter"
            aria-hidden="true"
          >
            <path class={@completed == @kit.order_id && "check-draw"} d="M20 6 9 17l-5-5"></path>
          </svg>
        </div>
        <div style="display: flex; flex-direction: column; gap: 2px;">
          <span class="strong">Kit complete</span><span class="t2">{done_line(@kit)}</span>
        </div>
      </div>
      <div :if={!@complete?} class="fade" style={note_style(@kit)} id="kit-note">
        <Icons.icon name={:alert} size={15} style="flex: none; margin-top: 2px;" />
        <span title={note_more(@kit)}>{note(@kit, @view)}</span>
      </div>

      <div
        class="kit-line"
        style="padding-top: 10px; padding-bottom: 5px; font-family: var(--mono); font-size: 11px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-tertiary);"
      >
        <span>Component</span><span style="text-align: right;">Qty</span><span
          title="Stock counts are not reserved: two kits can count on the same units until one is marked in stock."
          style="cursor: help; text-decoration: underline dotted; text-underline-offset: 3px;"
        >Status</span><span></span>
      </div>
      <div style="min-height: 0; overflow-y: auto;">
        <.line
          :for={line <- @kit.lines}
          line={line}
          kit={@kit}
          on_hand={Map.get(@view.on_hand, line.sku)}
          marks?={@marks?}
          flashed?={@flashed == {@kit.order_id, line.sku}}
          refusal={refusal_for(@refusal, line.sku)}
          ordering?={@ordering == line.sku}
        />
      </div>
    </section>
    """
  end

  attr :line, :map, required: true
  attr :kit, :map, required: true
  attr :on_hand, :integer, default: nil
  attr :marks?, :boolean, default: false
  attr :flashed?, :boolean, default: false
  attr :refusal, :any, default: nil
  attr :ordering?, :boolean, default: false

  defp line(assigns) do
    assigns = assign(assigns, :late?, late?(assigns.line, assigns.kit))

    ~H"""
    <div class={["kit-line", @flashed? && "flash-once"]} id={"line-#{@line.sku}"}>
      <div style="display: flex; flex-direction: column; gap: 1px; min-width: 0;">
        <span class="num" style="color: var(--text-primary);">{@line.sku}</span>
        <span class="kit-cut t2" title={@line.label}>{@line.label}</span>
      </div>
      <span class="num strong" style="text-align: right;">{@line.quantity}</span>
      <div style="display: flex; flex-direction: column; min-width: 0;">
        <span :if={@line.status in [:in_stock, :received]} class="state fade">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path class={@flashed? && "check-draw"} d="M20 6 9 17l-5-5"></path></svg>{status_word(
            @line
          )}
        </span>
        <Kfs.state :if={@late?} kind={:err}>{status_word(@line)}</Kfs.state>
        <span
          :if={@line.status in [:open, :ordered] and not @late?}
          style="color: var(--text-primary);"
        >{status_word(@line)}</span>
        <span
          class="kit-cut"
          style={"color: #{if @late?, do: "var(--error-ink)", else: "var(--text-tertiary)"};"}
        >{detail(@line, @on_hand)}</span>
        <span :if={@refusal} class="err" style="white-space: normal;">{refusal(@refusal)}</span>
      </div>
      <div style="text-align: right; position: relative;">
        <button
          :if={@marks? and action(@line)}
          type="button"
          class="btn btn-secondary btn-sm"
          style="height: 28px; padding: 0 10px;"
          phx-click={elem(action(@line), 0)}
          phx-value-sku={@line.sku}
          id={"mark-#{@line.sku}"}
        >
          {elem(action(@line), 1)}
        </button>
        <.form
          :if={@ordering?}
          for={%{}}
          as={:line}
          id={"order-#{@line.sku}"}
          phx-submit="ordered"
          class="pop pop-in"
          style="right: 0; top: calc(100% + 6px); width: 240px; display: flex; flex-direction: column; gap: 10px; text-align: left;"
        >
          <input type="hidden" name="sku" value={@line.sku} />
          <label class="field">
            Expected from the supplier<span class="input date-input" style="width: 100%;"><Icons.icon
              name={:calendar}
              size={14}
            /><span>{Format.day_year(@line.ready_by)}</span><input
              type="date"
              name="line[expected_on]"
              value={Date.to_iso8601(@line.ready_by)}
              aria-label="Expected on"
              id={"expected-#{@line.sku}"}
              onchange="this.previousElementSibling.textContent = this.value"
            /></span>
          </label>
          <div style="display: flex; gap: 8px;">
            <button type="submit" class="btn btn-primary btn-sm">Mark ordered</button>
            <button type="button" class="btn btn-ghost btn-sm" phx-click="cancel_order">Cancel</button>
          </div>
        </.form>
      </div>
    </div>
    """
  end

  defp groups(view, show) do
    keep = fn kit ->
      case show do
        :all -> true
        :attention -> kit.flag in [:late, :tight]
        :ready -> kit.flag == :ready
      end
    end

    [
      {"Needs attention", view.attention},
      {"By the crew’s first day", view.by_start},
      {"No window yet", view.no_window}
    ]
    |> Enum.map(fn {label, kits} -> {label, Enum.filter(kits, keep)} end)
    |> Enum.reject(fn {_label, kits} -> kits == [] end)
  end

  defp empty(_show, %{kits: []}), do: "No open kits. A kit opens when Sales hands an order over."

  defp empty(:attention, _view),
    do: "Nothing needs attention: every kit is ready before its crew starts."

  defp empty(_show, _view), do: "No kit is ready yet."

  defp strong?(kit), do: kit.flag in [:late, :tight, :no_window] or kit.kit_status == :to_pick

  defp new?(%{flag: :no_window, status: :received} = kit, now),
    do: DateTime.diff(now, kit.received_at) < 24 * 3600

  defp new?(_kit, _now), do: false

  defp kit_word(:to_pick), do: "To pick"
  defp kit_word(:on_order), do: "On order"
  defp kit_word(:to_order), do: "To order"
  defp kit_word(:ready), do: "Ready"
  defp kit_word(_status), do: ""

  defp ready_by(%{ready_by: nil}, _today), do: ""
  defp ready_by(%{ready_by: today}, today), do: "Today"
  defp ready_by(kit, _today), do: Format.day(kit.ready_by)

  defp ready_long(%{flag: :ready}, _today), do: "Ready now"
  defp ready_long(kit, today), do: ready_by(kit, today)

  defp done_line(%{starts_on: nil} = kit),
    do: "#{Sites.place(kit.site_address)} is ready before its window is confirmed."

  defp done_line(kit) do
    crew = if kit.crew == [], do: "its crew", else: Format.and_list(kit.crew)
    "#{Sites.place(kit.site_address)} is ready for #{crew} on #{Format.day(kit.starts_on)}."
  end

  defp note_style(%{flag: :late}),
    do:
      "margin: 12px 18px 0; padding: 10px 14px; border-radius: 10px; display: flex; gap: 10px; line-height: 1.45; background: var(--error-soft); border: 1px solid var(--error-border); color: var(--error-ink);"

  defp note_style(_kit),
    do:
      "margin: 12px 18px 0; padding: 10px 14px; border-radius: 10px; display: flex; gap: 10px; line-height: 1.45; background: var(--surface-2); border: 1px solid var(--border-soft); color: var(--text-secondary);"

  # The line that decides the kit's day: the last one due.
  defp last_due(kit) do
    kit.lines
    |> Enum.reject(&(&1.status in [:in_stock, :received]))
    |> Enum.max_by(& &1.ready_by, Date, fn -> nil end)
  end

  defp note(%{flag: :tight} = kit, _view) do
    line = last_due(kit)
    days = Format.plural(kit.spare, "working day", "working days")

    "#{Orders.line_name(line)} #{are(line)} due #{Format.day(line.ready_by)}, #{days} before the crew starts: a day late and they start without #{them(line)}."
  end

  defp note(%{flag: :late} = kit, _view) do
    line = last_due(kit)
    late = if kit.spare == -1, do: "a day", else: "#{-kit.spare} days"

    "#{Orders.line_name(line)} #{arrive(line)} #{Format.day(line.ready_by)}, #{late} after the crew starts: ask the supplier for #{Format.day(WorkingDays.previous(kit.starts_on))}, or tell the planner."
  end

  defp note(%{kit_status: :to_pick, starts_on: %Date{} = starts} = kit, _view) do
    "Everything is on the shelves: pick it before #{Format.day(WorkingDays.previous(starts))}, the crew starts in #{Sites.town(kit.site_address)} on #{Format.day(starts)}."
  end

  defp note(%{flag: :no_window} = kit, _view) do
    line =
      kit.lines
      |> Enum.filter(&(&1.status == :open and not &1.from_stock))
      |> Enum.max_by(& &1.lead_days, fn -> nil end)

    case line do
      nil ->
        "No window yet: the kit can be gathered from stock once the planner confirms one."

      line ->
        "New at #{Format.clock(kit.received_at)}: order the #{Orders.line_name(line)} first, #{if line.quantity > 1, do: "they take", else: "it takes"} #{line.lead_days} days."
    end
  end

  defp note(kit, _view) do
    case last_due(kit) do
      nil ->
        "Every line is in."

      line ->
        "#{Orders.line_name(line)} #{are(line)} due #{Format.day(line.ready_by)}; the crew starts #{Format.day(kit.starts_on)}, #{Format.plural(kit.spare, "working day", "working days")} after."
    end
  end

  defp note_more(%{flag: :tight} = kit),
    do:
      "If the delivery slips a day, #{crew_names(kit)} start in #{Sites.town(kit.site_address)} without them."

  defp note_more(%{flag: :late}),
    do: "The planner can move the window if the supplier cannot bring them forward."

  defp note_more(%{kit_status: :to_pick, starts_on: %Date{}} = kit),
    do:
      "#{if kit.crew == [], do: "The crew", else: Format.and_list(kit.crew)} start on #{Format.day(kit.starts_on)}."

  defp note_more(%{flag: :no_window}),
    do: "Order the long lines now; the window is not confirmed yet."

  defp note_more(_kit), do: ""

  defp crew_names(%{crew: []}), do: "the crew"
  defp crew_names(kit), do: kit.crew |> Enum.map(&Format.first_name/1) |> Format.and_list()

  defp are(%{quantity: 1}), do: "is"
  defp are(_line), do: "are"
  defp arrive(%{quantity: 1}), do: "arrives"
  defp arrive(_line), do: "arrive"
  defp them(%{quantity: 1}), do: "it"
  defp them(_line), do: "them"

  defp late?(%{status: :ordered, expected_on: %Date{} = on}, %{starts_on: %Date{} = starts}),
    do: Date.compare(on, starts) == :gt

  defp late?(_line, _kit), do: false

  defp status_word(%{status: :in_stock}), do: "In stock"
  defp status_word(%{status: :received}), do: "Received"
  defp status_word(%{status: :ordered}), do: "Ordered"
  defp status_word(%{status: :open, from_stock: true}), do: "To pick"
  defp status_word(%{status: :open}), do: "To order"

  defp detail(%{status: status} = line, _on_hand) when status in [:in_stock, :received],
    do: Format.day(line.ready_by)

  defp detail(%{status: :ordered} = line, _on_hand),
    do: "expected #{Format.day(line.expected_on)}"

  defp detail(%{status: :open, from_stock: true}, on_hand), do: "#{on_hand || 0} on hand"

  defp detail(%{status: :open} = line, on_hand) do
    short =
      if on_hand && on_hand > 0 && on_hand < line.quantity,
        do: "#{line.quantity - on_hand} short · ",
        else: ""

    "#{short}#{line.lead_days} days lead"
  end

  defp action(%{status: :ordered}), do: {"received", "Mark received"}
  defp action(%{status: :open, from_stock: true}), do: {"in_stock", "Mark in stock"}
  defp action(%{status: :open}), do: {"order", "Mark ordered"}
  defp action(_line), do: nil

  defp refusal_for({sku, reason}, sku), do: reason
  defp refusal_for(_refusal, _sku), do: nil

  defp refusal(%EhOsContract.Rejection{invariant: :a_ready_line_stays_ready}),
    do: "This line is ready already: someone marked it a moment ago."

  defp refusal(%EhOsContract.Rejection{invariant: :only_an_open_line_is_marked}),
    do: "Only an open line is marked so: someone marked it a moment ago."

  defp refusal(%EhOsContract.Rejection{invariant: invariant}),
    do: "Refused: #{Phoenix.Naming.humanize(invariant) |> String.downcase()}."

  defp refusal(:missing_capability), do: "Only the warehouse marks kit lines."
  defp refusal({:invalid, _fields}), do: "Choose the day the supplier expects to deliver."
  defp refusal(_reason), do: "That mark could not be sent. Try again."
end
