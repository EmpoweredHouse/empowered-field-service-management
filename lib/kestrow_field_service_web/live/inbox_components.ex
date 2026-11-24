defmodule KestrowFieldServiceWeb.InboxComponents do
  @moduledoc """
  The inbox as the design draws it: the head with its three figures, the list of orders waiting
  for an answer and of those answered, and the decision panel for the order chosen, with its
  countdown, what fits in the window the customer asked for, and the two answers; or what became
  of the answer.

  The countdown runs in working hours (09:00–17:00 in London on working days) to the answer's due
  time, four of them after the handover: it stands still at night, over a weekend and on a bank
  holiday. The page ticks it from the working periods it is given (`data-periods`); past the due
  time, it counts how late the answer is on the clock.
  """
  use KestrowFieldServiceWeb, :html

  alias KestrowFieldService.WorkingDays
  alias KestrowFieldServiceWeb.{Format, Icons, Orders, Sites}
  alias KestrowFieldServiceWeb.Kfs

  @answer_seconds 4 * 3600

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :mode, :atom, required: true
  attr :proposal, :map, default: nil
  attr :refusal, :any, default: nil
  attr :arrived, :any, required: true
  attr :just_answered, :string, default: nil, doc: "the order answered on this page just now"
  attr :key, :string, required: true

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <Kfs.failed retry="retry">The inbox could not be read just now.</Kfs.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns) do
    ~H"""
    <div class="content"></div>
    """
  end

  def page(assigns) do
    ~H"""
    <div class="content">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">Orders to answer</h1>
          <p class="sub">Answer each order within 4 working hours of Sales handing it over.</p>
        </div>
        <div class="head-right" style="gap: 0;">
          <div style="padding: 0 20px; border-right: 1px solid var(--border-faint);">
            <div class="eyebrow">Waiting</div>
            <div
              class="num"
              style="font-size: 20px; color: var(--text-primary); margin-top: 2px;"
              id="waiting-count"
            >
              {length(@view.waiting)}
            </div>
          </div>
          <div style="padding: 0 20px; border-right: 1px solid var(--border-faint);">
            <div class="eyebrow">Overdue</div>
            <div
              class="num"
              style="font-size: 20px; color: var(--text-primary); margin-top: 2px;"
              id="overdue-count"
            >
              {@view.overdue}
            </div>
          </div>
          <.link
            navigate={~p"/operations"}
            title={record_tip(@view.record)}
            style="padding: 0 0 0 20px; color: inherit; text-decoration: none;"
            id="answer-record"
          >
            <div class="eyebrow">Answered in 4 h · 12 wks</div>
            <div class="num" style="font-size: 20px; color: var(--text-primary); margin-top: 2px;">
              {Format.percent(@view.record.share)}<span
                class="t3"
                style="font-size: 13px; margin-left: 6px;"
              >{@view.record.within} of {@view.record.answered}</span>
            </div>
          </.link>
        </div>
      </div>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 480px minmax(0, 1fr); gap: 24px;">
        <section
          style="display: flex; flex-direction: column; gap: 10px; min-height: 0; overflow-y: auto;"
          aria-label="Orders"
          class={@error && "stale"}
        >
          <div style="display: flex; align-items: baseline; gap: 8px;" class="in">
            <h2 class="h4">Waiting for your answer</h2>
            <span class="num t3">{length(@view.waiting)}</span>
          </div>

          <div
            :if={@view.waiting == []}
            class="in cap"
            style="--i: 1; padding: 12px 16px; border-radius: 12px; border: 1px dashed var(--border-soft);"
            id="inbox-empty"
          >
            Nothing to answer. New orders appear here, with 4 working hours to answer.
          </div>

          <.waiting_row
            :for={order <- @view.waiting}
            order={order}
            now={@view.now}
            chosen?={@view.chosen && @view.chosen.order_id == order.order_id}
            arrived?={MapSet.member?(@arrived, order.order_id)}
          />

          <div
            :if={@view.proposed == [] and @view.answered_today == []}
            class="in cap"
            style="--i: 4; margin-top: 14px; padding: 12px 16px; border-radius: 12px; border: 1px dashed var(--border-soft);"
          >
            Nobody waiting on a proposal · nothing answered yet today
          </div>

          <.answered_section
            :if={@view.proposed != []}
            title="Waiting for the customer"
            id="waiting-for-customer"
            orders={@view.proposed}
          />
          <.answered_section
            :if={@view.answered_today != []}
            title="Answered today"
            id="answered-today"
            orders={@view.answered_today}
          />
        </section>

        <.decision
          :if={@view.chosen}
          order={@view.chosen}
          now={@view.now}
          mode={@mode}
          proposal={@proposal}
          refusal={@refusal}
          fresh={@view.chosen.order_id == @just_answered}
          key={@key}
        />
        <section
          :if={!@view.chosen}
          class="card"
          style="display: flex; align-items: center; justify-content: center; min-height: 0;"
          aria-label="Nothing to answer"
        >
          <p class="cap">
            Nothing to answer. New orders appear here, with 4 working hours to answer.
          </p>
        </section>
      </div>
    </div>
    """
  end

  attr :order, :map, required: true
  attr :now, :any, required: true
  attr :chosen?, :boolean, default: false
  attr :arrived?, :boolean, default: false

  defp waiting_row(assigns) do
    ~H"""
    <button
      type="button"
      id={"waiting-#{@order.order_reference}"}
      class={["inbox-row", @chosen? && "on", @arrived? && "arrive"]}
      phx-click="choose"
      phx-value-order={@order.order_reference}
      phx-hook=".Countdown"
      data-deadline={DateTime.to_iso8601(@order.deadline_at)}
      data-periods={periods(@order)}
      data-total="14400"
    >
      <div style="display: flex; align-items: center; gap: 8px; width: 100%;">
        <span class="num strong">{@order.order_reference}</span>
        <span
          :if={new?(@order, @now)}
          class="dot dot-live"
          title="New from Sales"
          aria-label="New from Sales"
        ></span>
        <span class="cap" style="margin-left: auto;">due {due_text(@order, @now)}</span>
      </div>
      <div class="h4">{@order.customer_name}</div>
      <div class="t2">{Sites.long(@order)}</div>
      <div class="t3">
        {Orders.doorsets(@order.lines)} ·
        <span class="num">{Orders.crew_hours(@order.install_minutes)} crew h</span>
        · asked {Format.short_range(@order.requested_from, @order.requested_to)}
      </div>
      <div class="bar-track" style="margin-top: 6px; width: 100%;">
        <div
          class="bar-fill xfade"
          data-bar
          style={"width: #{left_pct(@order, @now)}%; background: var(--text-primary);"}
        >
        </div>
      </div>
    </button>
    """
  end

  attr :title, :string, required: true
  attr :id, :string, required: true
  attr :orders, :list, required: true

  defp answered_section(assigns) do
    ~H"""
    <div id={@id} style="display: flex; flex-direction: column; gap: 10px;">
      <div class="in" style="display: flex; align-items: baseline; gap: 8px; margin-top: 14px;">
        <h2 class="h4">{@title}</h2>
        <span class="num t3">{length(@orders)}</span>
      </div>
      <.link
        :for={{order, i} <- Enum.with_index(@orders, 1)}
        patch={~p"/inbox?#{[order: order.order_reference]}"}
        class="in answered-row"
        style={"--i: #{i};"}
        id={"answered-#{order.order_reference}"}
      >
        <div style="display: flex; align-items: center; gap: 8px;">
          <span class="num strong">{order.order_reference}</span>
          <span class="state" style="margin-left: auto;">
            <Icons.icon name={:check} size={14} stroke="2" />{answer_badge(order)}
          </span>
        </div>
        <div class="h4">{order.customer_name}</div>
        <div class="t2">
          {answer_line(order)}<span :if={order.answered_at} class="t3"> · answered in {Format.between(
            order.received_at,
            order.answered_at
          )}</span>
        </div>
      </.link>
    </div>
    """
  end

  attr :order, :map, required: true
  attr :now, :any, required: true
  attr :mode, :atom, required: true
  attr :proposal, :map, default: nil
  attr :refusal, :any, default: nil
  attr :fresh, :boolean, default: false
  attr :key, :string, required: true

  defp decision(assigns) do
    ~H"""
    <section
      class="card"
      style="display: flex; flex-direction: column; min-height: 0; overflow: hidden;"
      aria-label={"Answer #{@order.order_reference}"}
      id="decision"
    >
      <div class="card-head in" style="--i: 3;">
        <span class="num strong">{@order.order_reference}</span>
        <span class="cap">{source(@order)}</span>
      </div>

      <.deciding
        :if={@order.status == :received}
        order={@order}
        now={@now}
        mode={@mode}
        proposal={@proposal}
        refusal={@refusal}
      />
      <.answered
        :if={@order.status != :received}
        order={@order}
        refusal={@refusal}
        fresh={@fresh}
      />
    </section>
    """
  end

  defp deciding(assigns) do
    assigns = assign(assigns, :fit, fit(assigns.order))

    ~H"""
    <div style="display: flex; flex-direction: column; flex: 1; min-height: 0;">
      <div
        class="in"
        style="--i: 4; display: flex; gap: 24px; padding: 18px 20px 16px; border-bottom: 1px solid var(--border-faint);"
      >
        <div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 6px;">
          <h2 class="h3">{@order.customer_name}</h2>
          <div class="t2" style="display: flex; align-items: center; gap: 6px;">
            <Icons.icon name={:pin} size={14} />{Sites.long(@order)}<span
              :if={@order.region}
              class="t3"
            >· {Orders.region(@order.region)}</span>
          </div>
          <div style="display: flex; gap: 6px; margin-top: 4px;">
            <span
              :for={code <- @order.required_qualifications}
              class="chip"
              title={Orders.qualification_tip(code)}
            >
              <b>{Orders.qualification_code(code)}</b>{Orders.qualification(code)}
            </span>
          </div>
        </div>
        <div
          style="width: 220px; flex: none; display: flex; flex-direction: column; gap: 6px;"
          id="countdown"
          phx-hook=".Countdown"
          data-deadline={DateTime.to_iso8601(@order.deadline_at)}
          data-periods={periods(@order)}
          data-total="14400"
        >
          <div class="eyebrow">Answer within 4 working hours</div>
          <div
            class="num"
            data-clock
            style={"font-size: 28px; line-height: 1; color: var(--text-primary); letter-spacing: -0.02em; font-weight: #{if seconds_left(@order, @now) < 3600, do: 500, else: 400};"}
          >
            {clock_text(@order, @now)}
          </div>
          <div class="cap">left · due {Format.clock(@order.deadline_at)} {due_day(@order, @now)}</div>
          <div style="position: relative; height: 6px; border-radius: 3px; background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-faint); overflow: hidden; margin-top: 2px;">
            <div
              class="xfade"
              data-bar
              style={"position: absolute; right: 0; top: 0; bottom: 0; width: #{left_pct(@order, @now)}%; background: var(--text-primary); border-radius: 3px;"}
            >
            </div>
            <div style="position: absolute; left: 25%; top: 0; bottom: 0; width: 2px; background: var(--surface-1);">
            </div>
            <div style="position: absolute; left: 50%; top: 0; bottom: 0; width: 2px; background: var(--surface-1);">
            </div>
            <div style="position: absolute; left: 75%; top: 0; bottom: 0; width: 2px; background: var(--surface-1);">
            </div>
          </div>
        </div>
      </div>

      <div
        class="in"
        style="--i: 5; display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); padding: 14px 20px; gap: 16px; border-bottom: 1px solid var(--border-faint);"
      >
        <div>
          <div class="eyebrow">Asked for</div>
          <div class="strong" style="margin-top: 4px;">
            {Format.range(@order.requested_from, @order.requested_to)}
          </div>
          <div class="cap">{length(@order.days)} working days</div>
        </div>
        <div title={Orders.work_tip(@order.lines)}>
          <div class="eyebrow">The work</div>
          <div class="strong" style="margin-top: 4px;">{Orders.quantity(@order.lines)} doorsets</div>
          <div class="cap">{Orders.kind(@order.lines)}</div>
        </div>
        <div>
          <div class="eyebrow">Crew time</div>
          <div class="strong num" style="margin-top: 4px;">
            {Orders.crew_hours(@order.install_minutes)} h
          </div>
          <div class="cap">{Orders.crew_days(@order.install_minutes)} working days for 2</div>
        </div>
      </div>

      <div
        class="in"
        style="--i: 6; padding: 18px 20px 16px; display: flex; flex-direction: column; gap: 12px;"
      >
        <div style="display: flex; align-items: baseline; gap: 8px;">
          <h3 class="h4">What fits in the window they asked for</h3>
          <span class="cap" style="margin-left: auto;" title={pairs_tip(@order)} id="pairs-cap">
            {pairs_cap(@order)}
          </span>
        </div>
        <div style="display: grid; grid-template-columns: 104px minmax(0, 1fr); row-gap: 8px; column-gap: 12px; align-items: center;">
          <div></div>
          <div style={"display: grid; grid-template-columns: repeat(#{@fit.columns}, minmax(0, 1fr)); gap: 3px;"}>
            <div :for={day <- @order.days} style="text-align: center; line-height: 1.25;">
              <div class="num t3" style="font-size: 10px;">{Format.weekday_letter(day.day)}</div>
              <div class="num t2" style="font-size: 10px;">{day.day.day}</div>
            </div>
          </div>
          <div class="cap">Free pairs</div>
          <div
            style={"display: grid; grid-template-columns: repeat(#{@fit.columns}, minmax(0, 1fr)); gap: 3px; height: 56px; align-items: end;"}
            id="free-pairs"
          >
            <div
              :for={{day, i} <- Enum.with_index(@order.days)}
              class={if pairs(day) == 0, do: "hatch fade", else: "grow-y"}
              title={day_tip(day, @order)}
              style={"height: #{bar_height(pairs(day))}px; border-radius: 3px 3px 0 0; background-color: #{bar_colour(day, @fit)}; --i: #{i};"}
            >
            </div>
          </div>
          <div class="cap">Earliest window</div>
          <div style={"display: grid; grid-template-columns: repeat(#{@fit.columns}, minmax(0, 1fr)); gap: 3px; height: 26px;"}>
            <div
              :if={@fit.span}
              class="grow-x"
              style={"grid-column: #{elem(@fit.span, 0)} / #{elem(@fit.span, 1)}; border-radius: 4px; background: var(--accent-mark); display: flex; align-items: center; padding: 0 8px; --i: 8;"}
            >
              <span style="font-size: 13px; font-weight: 500; color: var(--on-accent); white-space: nowrap; font-family: var(--mono);">{@fit.label}</span>
            </div>
            <span :if={!@fit.span} class="cap" style="grid-column: 1 / -1; align-self: center;">{@fit.label}</span>
          </div>
        </div>
        <div
          style="display: flex; gap: 8px; align-items: center;"
          class="t2"
          title={limit_tip(@order)}
        >
          <Icons.icon name={:info} size={14} style="flex: none;" />
          <span>{limit_sentence(@order)}</span>
        </div>
      </div>

      <div
        class="in"
        style="--i: 7; padding: 16px 20px 18px; display: flex; flex-direction: column; gap: 12px; margin-top: auto; border-top: 1px solid var(--border-faint);"
      >
        <.form
          :if={@mode == :propose}
          for={%{}}
          as={:window}
          id="proposal"
          phx-change="change"
          phx-submit="send"
          class="fade"
          style="display: flex; gap: 10px; align-items: flex-end;"
        >
          <label class="field" style="flex: 1;">
            From<span class="input date-input" style="width: 100%;"><Icons.icon
              name={:calendar}
              size={14}
            /><span>{date_text(@proposal["window_from"])}</span><input
              type="date"
              name="window[window_from]"
              value={@proposal["window_from"]}
              phx-hook=".DatePicker"
              id="proposal-from"
              aria-label="From"
            /></span>
          </label>
          <label class="field" style="flex: 1;">
            To<span class="input date-input" style="width: 100%;"><Icons.icon
              name={:calendar}
              size={14}
            /><span>{date_text(@proposal["window_to"])}</span><input
              type="date"
              name="window[window_to]"
              value={@proposal["window_to"]}
              phx-hook=".DatePicker"
              id="proposal-to"
              aria-label="To"
            /></span>
          </label>
          <span class="cap" style="padding-bottom: 9px;">{proposal_days(@proposal)}</span>
        </.form>
        <p
          :if={@mode == :propose and Orders.off_day(@proposal || %{})}
          class="err"
          id="proposal-off-day"
        >
          {Orders.off_day(@proposal || %{})}
        </p>
        <div style="display: flex; align-items: center; gap: 10px;">
          <%= if @mode == :confirm do %>
            <button
              :if={@order.estimate.earliest_start}
              type="button"
              class="btn btn-primary"
              title="Sales sees your answer straight away"
              phx-click="confirm"
              id="confirm"
            >
              Confirm {Format.range(@order.estimate.earliest_start, @order.estimate.estimated_end)}
            </button>
            <button type="button" class="btn btn-secondary" phx-click="propose" id="propose">
              Propose another window…
            </button>
          <% else %>
            <button
              type="submit"
              form="proposal"
              class="btn btn-primary"
              title="The customer agrees to it at once, for now: Sales sees the window confirmed"
              id="send"
              disabled={Orders.off_day(@proposal || %{}) != nil}
            >
              Send the proposal
            </button>
            <button type="button" class="btn btn-ghost" phx-click="cancel">Cancel</button>
          <% end %>
        </div>
        <p :if={@refusal} class="err" id="refusal">{refusal(@refusal)}</p>
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".Countdown">
      export default {
        mounted() { this.tick(); this.timer = setInterval(() => this.tick(), 1000) },
        updated() { this.tick() },
        destroyed() { clearInterval(this.timer) },
        tick() {
          const total = Number(this.el.dataset.total)
          const now = Date.now()
          const deadline = Date.parse(this.el.dataset.deadline)
          // Working time left: each working period's part after now. Past the due time, the clock.
          const left = now >= deadline
            ? Math.round((deadline - now) / 1000)
            : Math.round(JSON.parse(this.el.dataset.periods).reduce((sum, [start, stop]) => sum + Math.max(0, stop - Math.max(start, now)), 0) / 1000)
          const clock = this.el.querySelector("[data-clock]")
          if (clock) {
            if (left < 0) {
              const late = Math.floor(-left / 60)
              clock.textContent = late < 60 ? `Overdue ${late} min` : `Overdue ${Math.floor(late / 60)} h ${String(late % 60).padStart(2, "0")} m`
              clock.style.color = "var(--error-ink)"
              clock.style.fontSize = "20px"
            } else {
              const pad = (x) => String(x).padStart(2, "0")
              clock.textContent = `${Math.floor(left / 3600)}:${pad(Math.floor((left % 3600) / 60))}:${pad(left % 60)}`
              clock.style.fontWeight = left < 3600 ? "500" : "400"
            }
          }
          const pct = Math.max(0, Math.min(100, left / total * 100)).toFixed(2)
          this.el.querySelectorAll("[data-bar]").forEach((bar) => { bar.style.width = pct + "%" })
        }
      }
    </script>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".DatePicker">
      export default {
        mounted() {
          this.el.addEventListener("click", () => { try { this.el.showPicker() } catch (_e) {} })
        }
      }
    </script>
    """
  end

  attr :order, :map, required: true
  attr :refusal, :any, default: nil
  attr :fresh, :boolean, default: false, doc: "answered on this page just now: it celebrates"

  # The disc's glow, the check drawn and the promise sealed play for an answer given on this page
  # just now; an answer chosen later is drawn as it ends.
  defp answered(assigns) do
    ~H"""
    <div
      style="flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 16px; padding: 32px; text-align: center;"
      id="outcome"
    >
      <div
        class={@fresh && "pulse-once"}
        id="outcome-disc"
        style="width: 56px; height: 56px; border-radius: 50%; display: grid; place-items: center; background: var(--lime);"
      >
        <svg
          width="26"
          height="26"
          viewBox="0 0 24 24"
          fill="none"
          stroke="#0B0B0C"
          stroke-width="2"
          stroke-linejoin="miter"
          aria-hidden="true"
        >
          <path class={@fresh && "check-draw"} d="M20 6 9 17l-5-5"></path>
        </svg>
      </div>
      <p :if={@refusal} class="err" id="refusal">{refusal(@refusal)}</p>
      <div
        class="in"
        style="--i: 2; display: flex; flex-direction: column; gap: 6px; align-items: center;"
      >
        <h2 class="h3">{outcome_title(@order)}</h2>
        <p class="sub" style="max-width: 44ch;">{outcome_sentence(@order)}</p>
      </div>
      <div
        :if={answered_at(@order)}
        class="in"
        style="--i: 3; width: 400px; display: flex; flex-direction: column; gap: 6px; white-space: nowrap;"
      >
        <div style="position: relative; height: 6px; border-radius: 3px; background: var(--surface-3); overflow: hidden;">
          <div
            id="outcome-seal"
            style={"position: absolute; inset: 0; background: var(--accent-mark); border-radius: 3px; transform-origin: right center; #{seal(@fresh, @order)}"}
          >
          </div>
        </div>
        <div class="num t3" style="font-size: 11px; display: flex; justify-content: space-between;">
          <span>Handed over {Format.clock(@order.received_at)}</span><span>Answered {Format.clock(
            answered_at(@order)
          )} · {spare_text(@order)}</span>
        </div>
      </div>
      <div class="in" style="--i: 4; display: flex; gap: 10px; margin-top: 8px;">
        <button
          :if={@order.status == :window_proposed}
          type="button"
          class="btn btn-primary"
          title="Sales sees the window confirmed straight away"
          phx-click="agree"
          id="agree"
        >
          Customer agreed: confirm {Format.range(@order.proposed_from, @order.proposed_to)}
        </button>
        <.link
          :if={@order.status == :window_confirmed and not @order.crew_assigned}
          navigate={~p"/orders/#{@order.order_reference}/crew"}
          class="btn btn-primary"
          id="book-the-crew"
        >
          Book the crew<Icons.icon name={:arrow_right} size={15} />
        </.link>
      </div>
    </div>
    """
  end

  @doc "The proposal form's first values: the working days the job takes, from the first after the asked window."
  @spec proposal(map()) :: map()
  def proposal(order) do
    days = Orders.crew_days(order.install_minutes)
    from = Orders.next_working_day(Date.add(order.requested_to, 1))
    to = Orders.add_working_days(from, days - 1)
    %{"window_from" => Date.to_iso8601(from), "window_to" => Date.to_iso8601(to)}
  end

  defp source(%{quote_reference: nil} = order),
    do: "direct order · taken in at #{Format.clock(order.received_at)}"

  defp source(order),
    do:
      "from quote #{order.quote_reference} · handed over by Sales at #{Format.clock(order.received_at)}"

  defp new?(order, now), do: DateTime.diff(now, order.received_at) < 15 * 60

  # Working time left to the due time; past it, how late on the clock, as a negative number.
  defp seconds_left(order, now) do
    if DateTime.compare(now, order.deadline_at) == :lt,
      do: WorkingDays.working_seconds(now, order.deadline_at),
      else: DateTime.diff(order.deadline_at, now)
  end

  # The working periods from the handover to the due time, in milliseconds, for the page's tick.
  defp periods(order) do
    order.received_at
    |> WorkingDays.working_periods(order.deadline_at)
    |> Enum.map(fn {start, stop} ->
      [DateTime.to_unix(start, :millisecond), DateTime.to_unix(stop, :millisecond)]
    end)
    |> Jason.encode!()
  end

  # The due time, with its day when it is not today.
  defp due_text(order, now) do
    if Format.local_day(order.deadline_at) == Format.local_day(now),
      do: Format.clock(order.deadline_at),
      else:
        "#{Format.clock(order.deadline_at)} #{Format.day(Format.local_day(order.deadline_at))}"
  end

  defp clock_text(order, now), do: Format.countdown(seconds_left(order, now))

  defp left_pct(order, now),
    do:
      :erlang.float_to_binary(
        max(min(seconds_left(order, now) / @answer_seconds * 100, 100), 0) * 1.0,
        decimals: 2
      )

  defp due_day(order, now) do
    if Format.local_day(order.deadline_at) == Format.local_day(now),
      do: "today",
      else: Format.day(Format.local_day(order.deadline_at))
  end

  # What the estimate and the free pairs say about the asked window: where the earliest window
  # falls among its working days, and its label.
  defp fit(order) do
    days = Enum.map(order.days, & &1.day)
    estimate = order.estimate
    columns = max(length(days), 1)

    case {estimate.earliest_start, estimate.estimated_end} do
      {nil, _} ->
        %{
          columns: columns,
          span: nil,
          label: "No qualified crew is free within a year",
          window: []
        }

      {from, to} ->
        window =
          Enum.filter(days, &(Date.compare(&1, from) != :lt and Date.compare(&1, to) != :gt))

        label =
          "#{spaced_range(from, to)} · #{Format.plural(length(Orders.working_days(from, to)), "day", "days")}"

        %{columns: columns, span: span(days, window), label: label, window: window}
    end
  end

  defp span(_days, []), do: nil

  defp span(days, window) do
    first = Enum.find_index(days, &(&1 == List.first(window)))
    last = Enum.find_index(days, &(&1 == List.last(window)))
    {first + 1, last + 2}
  end

  defp spaced_range(from, to) do
    if from.month == to.month,
      do: "#{from.day} – #{to.day} #{Format.month(to)}",
      else: "#{Format.day_month(from)} – #{Format.day_month(to)}"
  end

  defp bar_height(0), do: 56
  defp bar_height(pairs), do: min(20 + pairs * 18, 56)

  # The pairs the strip counts: the site's region's, as the estimate does; every pair where the
  # postcode is in neither region.
  defp pairs(%{region: nil} = day), do: day.pairs_overall
  defp pairs(day), do: day.pairs_in_region

  defp bar_colour(day, fit) do
    cond do
      pairs(day) == 0 -> "transparent"
      day.day in fit.window -> "var(--load-3)"
      true -> "var(--load-2)"
    end
  end

  defp where(%{region: nil}), do: ""
  defp where(%{region: region}), do: " in the #{Orders.region(region)}"

  defp pairs_cap(order), do: "#{Orders.trade(order.required_qualifications)} pairs#{where(order)}"

  defp day_tip(day, order) do
    trade = Orders.trade(order.required_qualifications)

    case pairs(day) do
      0 ->
        "#{Format.day_month(day.day)}: no #{trade} pair free#{where(order)}. #{why_none(day, order)}"

      n ->
        free = free_names(day, order)
        names = if free == [], do: "", else: " (#{Enum.join(free, ", ")})"
        both = if order.region, do: ", #{day.pairs_overall} in both regions", else: ""

        "#{Format.day_month(day.day)}: #{Format.plural(n, "pair", "pairs")} free#{where(order)}#{names}#{both}"
    end
  end

  # What keeps the first days with no pair from the job.
  defp crew_note([], _order), do: ""

  defp crew_note([first | _] = blocked, order) do
    range = Format.short_range(first.day, List.last(blocked).day)

    case held(first, order) do
      [] ->
        "In #{range} #{Orders.blocked_sentence(first.blocked) |> lower_first()} "

      holds ->
        "In #{range} #{Enum.map_join(holds, ", and ", &"#{&1.order_reference}, confirmed with no crew, needs #{&1.installers} of them")}. "
    end
  end

  # Why a day has no pair: the confirmed windows with no crew that hold its installers, else who
  # is booked or away.
  defp why_none(day, order) do
    case held(day, order) do
      [] ->
        Orders.blocked_sentence(day.blocked)

      holds ->
        of = of_whom(free_names(day, order))

        Enum.map_join(
          holds,
          " ",
          &"#{&1.order_reference} is confirmed for #{hold_range(&1, order)} and needs #{&1.installers}#{of}."
        )
    end
  end

  defp of_whom([]), do: ""
  defp of_whom(free), do: " of #{Format.and_list(free)}"

  # The windows with no crew yet that hold the site's region's installers on `day`.
  defp held(day, order) do
    day
    |> Map.get(:held, [])
    |> Enum.filter(&(order.region == nil or &1.region == order.region))
  end

  # The days of the strip a hold takes.
  defp hold_range(hold, order) do
    days =
      for day <- order.days,
          Enum.any?(held(day, order), &(&1.order_id == hold.order_id)),
          do: day.day

    Format.short_range(List.first(days), List.last(days))
  end

  # Who of the site's region is free that day: those holding what the job needs, not blocked.
  defp free_names(day, order) do
    blocked = MapSet.new(day.blocked, & &1.installer_id)

    order
    |> holders(day.day)
    |> Enum.reject(&MapSet.member?(blocked, &1.installer_id))
    |> Enum.map(&Format.first_name(&1.name))
  end

  # The region's installers holding every qualification the job needs, valid on `day`.
  defp holders(order, day) do
    Enum.filter(order.roster, fn installer ->
      (order.region == nil or installer.region == order.region) and
        Enum.all?(order.required_qualifications, fn code ->
          Enum.any?(
            installer.qualifications,
            &(&1.code == code and Date.compare(&1.valid_until, day) != :lt)
          )
        end)
    end)
  end

  # The cap's title: who the estimate counts, and whose certificate ends before the work.
  defp pairs_tip(%{days: []}), do: ""

  defp pairs_tip(%{days: [first | _]} = order) do
    trade = Orders.trade(order.required_qualifications)
    holders = holders(order, first.day)

    ended =
      for installer <- order.roster,
          order.region == nil or installer.region == order.region,
          q <- installer.qualifications,
          q.code in order.required_qualifications,
          Date.compare(q.valid_until, first.day) == :lt,
          do:
            "#{installer.name}'s ends #{Format.day_month(q.valid_until)}, so #{Format.first_name(installer.name)} cannot take this work."

    lead = if order.region, do: "The estimate counts the site's region: ", else: ""
    names = Enum.map_join(holders, ", ", & &1.name)

    "#{lead}#{Format.plural(length(holders), "installer", "installers")}#{where(order)} hold a valid #{trade} certificate (#{names}). #{Enum.join(ended, " ")}"
    |> String.trim()
  end

  defp limit_sentence(%{estimate: %{earliest_start: nil}}),
    do: "No qualified crew of two is free within a year: propose another window."

  defp limit_sentence(%{estimate: %{limited_by: :crew}, kit_ready_by: ready}),
    do: "Limited by crew, not parts: the kit is ready #{Format.day(ready)}."

  defp limit_sentence(%{kit_ready_by: ready}),
    do: "Limited by parts, not crew: the kit is ready #{Format.day(ready)}."

  defp limit_tip(order) do
    blocked = Enum.filter(order.days, &(pairs(&1) == 0))

    crew = crew_note(blocked, order)

    kit =
      case order.longest_line do
        nil -> ""
        line -> "Kit: #{Orders.line_name(line)}, #{line.lead_days} days from today."
      end

    qualified = "#{order.estimate.qualified_installers} qualified#{where(order)}. "
    String.trim(qualified <> crew <> kit)
  end

  defp lower_first(<<first::utf8, rest::binary>>), do: String.downcase(<<first::utf8>>) <> rest
  defp lower_first(""), do: ""

  defp date_text(nil), do: ""
  defp date_text(""), do: ""

  defp date_text(iso) do
    case Date.from_iso8601(iso) do
      {:ok, date} -> Format.day_year(date)
      _error -> iso
    end
  end

  defp proposal_days(%{"window_from" => from, "window_to" => to}) do
    with {:ok, from} <- Date.from_iso8601(from || ""),
         {:ok, to} <- Date.from_iso8601(to || ""),
         true <- Date.compare(from, to) != :gt do
      "#{Format.plural(length(Orders.working_days(from, to)), "working day", "working days")}, at most 14"
    else
      _invalid -> "at most 14 days"
    end
  end

  defp proposal_days(_proposal), do: "at most 14 days"

  defp refusal(%EhOsContract.Rejection{invariant: :window_agreed_with_customer}),
    do: "Those dates are outside what they asked for: propose them instead."

  defp refusal(%EhOsContract.Rejection{invariant: :window_at_most_two_weeks}),
    do: "A window is at most two weeks: choose fewer days."

  defp refusal(%EhOsContract.Rejection{invariant: :window_in_order}),
    do: "The window ends before it starts: choose the days again."

  defp refusal(%EhOsContract.Rejection{invariant: :window_settled_once}),
    do: "Someone answered this order a moment ago."

  defp refusal(%EhOsContract.Rejection{invariant: invariant}),
    do: "That answer was refused: #{Phoenix.Naming.humanize(invariant) |> String.downcase()}."

  defp refusal(:missing_capability), do: "Your sign-in does not let you answer orders."
  defp refusal({:invalid, _fields}), do: "Choose both days of the window."
  defp refusal(_reason), do: "That answer could not be sent. Try again."

  defp record_tip(%{demo?: true}),
    do:
      "Both late answers came in after 15:00 on a Friday: an order handed over after 14:00 is due before the end of the day. The 12-week record is in Operations; before 23 Nov it is demo data."

  defp record_tip(_record), do: "The 12-week record is in Operations."

  defp answer_badge(%{status: :window_proposed} = order),
    do: "Proposed #{Format.short_range(order.proposed_from, order.proposed_to)}"

  defp answer_badge(order),
    do: "Confirmed #{Format.short_range(order.confirmed_from, order.confirmed_to)}"

  defp answer_line(%{status: :window_proposed} = order),
    do: "Proposed #{Format.range(order.proposed_from, order.proposed_to)}"

  defp answer_line(order),
    do: "Confirmed #{Format.range(order.confirmed_from, order.confirmed_to)}"

  defp seal(true, order),
    do: "animation: kfs-seal 700ms var(--ease) both; --left: #{spare_share(order)};"

  defp seal(false, _order), do: ""

  defp outcome_title(%{status: :window_proposed}), do: "Window proposed"
  defp outcome_title(_order), do: "Window confirmed"

  defp outcome_sentence(%{status: :window_proposed} = order),
    do:
      "#{Format.company(order.customer_name)} is asked to agree to #{Format.range(order.proposed_from, order.proposed_to, year: true)}. The order waits for the customer, and the promise to Sales is kept."

  defp outcome_sentence(order) do
    kit =
      if order.kit_ready_by,
        do: " The kit will be ready by #{Format.day(order.kit_ready_by)};",
        else: ""

    "#{Format.company(order.customer_name)} gets #{Format.range(order.confirmed_from, order.confirmed_to, year: true)}, the only date we promise.#{kit} next, book a crew of two."
  end

  defp answered_at(order), do: Map.get(order, :answered_at) || order.window_confirmed_at

  defp spare_share(order) do
    case answered_at(order) do
      nil ->
        "1"

      at ->
        :erlang.float_to_binary(
          WorkingDays.working_seconds(at, order.deadline_at) / @answer_seconds,
          decimals: 2
        )
    end
  end

  # Working time to spare before the due time; past it, how late on the clock.
  defp spare_text(order) do
    at = answered_at(order)

    if DateTime.compare(at, order.deadline_at) != :gt,
      do: "#{Format.duration(WorkingDays.working_seconds(at, order.deadline_at))} to spare",
      else: "#{Format.duration(DateTime.diff(at, order.deadline_at))} late"
  end
end
