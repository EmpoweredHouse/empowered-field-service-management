defmodule FieldServiceWeb.TimelineComponents do
  @moduledoc """
  One order's timeline as the design draws it: a row per stage on 510 px of working days, the
  plan a ring, the stage reached a dot, the day expected a grey dot, a slip a line between them;
  the confirmed window banded and today's line; beside it what is holding the order, and the
  promises with their verdicts.
  """
  use FieldServiceWeb, :html

  alias FieldService.{Kits, WorkingDays}
  alias FieldServiceWeb.{Axis, FieldComponents, Format, History, Orders, Reschedule, Sites}

  @track 510
  # A week's label needs this much room at 10 px: labels closer than that are thinned to every
  # second or fourth week, or to the months.
  @label_px 44

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :reference, :string, required: true
  attr :rescheduling, :map, default: nil
  attr :refusal, :string, default: nil

  def page(%{error: :not_found} = assigns) do
    ~H"""
    <div class="content">
      <div style="max-width: 520px;" id="not-found">
        <EhosDesign.Components.outcome kind={:error} title={"No order #{@reference}"}>
          The board has no order of that number.
        </EhosDesign.Components.outcome>
      </div>
    </div>
    """
  end

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <FieldComponents.failed>The timeline could not be read just now.</FieldComponents.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def page(assigns) do
    order = assigns.view.order
    today = Format.local_day(assigns.view.now)
    {win_from, win_to} = window(order)
    start = Enum.min([Format.local_day(order.received_at), today], Date)
    last = Date.add(win_to, 7)

    days =
      Axis.weekdays_between(
        Date.add(start, 1 - Date.day_of_week(start)),
        Date.add(last, 5 - min(Date.day_of_week(last), 5))
      )

    dw = @track / max(length(days), 1)
    today_x = Axis.index(days, today) * dw + Float.round(dw * 0.45)

    assigns =
      assign(assigns,
        order: order,
        days: days,
        dw: dw,
        weeks: weeks(days, dw, today),
        win_x: Axis.index(days, win_from) * dw,
        win_w: length(Axis.weekdays_between(win_from, win_to)) * dw,
        today_x: today_x,
        rows: rows(assigns.view, days, dw, today),
        kit_lines:
          Enum.sort_by(assigns.view.kit, &{&1.status not in [:in_stock, :received], &1.sku})
      )

    ~H"""
    <div class="content" style="gap: 16px;">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">{Sites.place(@order.site_address)}</h1>
          <p class="sub">
            {@order.customer_name} · {Sites.district(@order)} · {Orders.doorsets(@view.lines)} · {if @order.quote_reference,
              do: "from quote #{@order.quote_reference}",
              else: "direct order"} · {window_name(@order)}
            <span class="strong">{window_text(@order)}</span>
          </p>
        </div>
        <div class="head-right">
          <.link navigate={~p"/schedule"} class="btn btn-ghost btn-sm">Back to the schedule</.link>
        </div>
      </div>

      <div class="ot-grid">
        <section
          class="card in"
          style="--i: 1; display: flex; flex-direction: column; overflow: hidden;"
          aria-label="Stages, planned against reached"
          id="timeline"
        >
          <div class="card-head" style="flex: none;">
            <h2 class="h4">Stages, planned against reached</h2>
            <span class="cap" style="margin-left: auto;">working days, {Format.day_month(
              List.first(@days)
            )} to {Format.day_month(List.last(@days))}</span>
          </div>
          <%!-- The axis keeps its height: the tags above, the week labels below. On a page too short
               for every stage, the stages scroll under it rather than squeeze it. --%>
          <div
            id="axis"
            style="flex: none; display: grid; grid-template-columns: 226px 510px; height: 48px; border-bottom: 1px solid var(--border-faint);"
          >
            <div style="display: flex; align-items: flex-end; padding: 0 0 8px 18px;">
              <span class="eyebrow">Stage</span>
            </div>
            <div style="position: relative;">
              <div
                :for={w <- @weeks}
                :if={w.label}
                class="ot-week"
                style={"position: absolute; left: #{w.x}px; bottom: 8px; padding-left: 5px; white-space: nowrap;"}
              >
                <span class="num" style={"font-size: 10px; color: #{w.color};"}>{w.label}</span>
              </div>
              <div
                :if={@order.confirmed_from}
                class="fade"
                style={"position: absolute; left: #{@win_x}px; width: #{@win_w}px; top: 4px; display: flex; justify-content: center; --i: 6;"}
              >
                <span class="eyebrow" style="line-height: 1.2; color: var(--text-secondary);">Window</span>
              </div>
              <div
                class="fade"
                style={"position: absolute; left: #{@today_x}px; top: 3px; transform: translateX(-50%); --i: 16;"}
              >
                <span class="badge badge-fill" style="padding: 2px 6px;">Today</span>
              </div>
            </div>
          </div>

          <div style="flex: 1; min-height: 0; overflow-y: auto; overflow-x: hidden;">
            <div style="position: relative; min-height: 100%;">
              <div
                aria-hidden="true"
                style="position: absolute; left: 226px; top: 0; bottom: 0; width: 510px; pointer-events: none;"
              >
                <div
                  :for={w <- @weeks}
                  style={"position: absolute; left: #{w.x}px; top: 0; bottom: 0; width: 1px; background: var(--border-faint);"}
                >
                </div>
                <div
                  :if={@order.confirmed_from}
                  class="fade"
                  style={"position: absolute; left: #{@win_x}px; width: #{@win_w}px; top: 0; bottom: 0; background: var(--surface-3); box-shadow: inset 1px 0 0 var(--border-soft), inset -1px 0 0 var(--border-soft); --i: 6;"}
                >
                </div>
              </div>

              <div
                :for={row <- @rows}
                class="ot-row in"
                style={"--i: #{row.i}; position: relative;"}
                id={"stage-#{row.stage}"}
              >
                <div class="ot-label">
                  <div style="display: flex; align-items: baseline; gap: 8px;">
                    <span class="num t3">{row.n}</span><span class="h4">{row.name}</span>
                  </div>
                  <div style={"color: #{row.colour}; padding-left: 18px;"}>{row.status}</div>
                </div>
                <div class="ot-track">
                  <div style="position: absolute; left: 0; right: 0; top: 36.5px; height: 1px; background: var(--border-faint);">
                  </div>
                  <div :for={line <- row.lines} class="grow-x" style={line}></div>
                  <div
                    :for={mark <- row.marks}
                    class="ot-mark cell-in"
                    title={mark.tip}
                    style={mark.style}
                  >
                  </div>
                  <span :for={note <- row.notes} class="ot-note fade" style={note.style}>{note.text}</span>
                </div>
              </div>

              <div
                aria-hidden="true"
                class="fade"
                style={"position: absolute; left: #{226 + @today_x - 1}px; top: 0; bottom: 0; width: 2px; background: var(--accent-mark); --i: 16; pointer-events: none;"}
              >
              </div>
            </div>
          </div>

          <div style="flex: none; display: flex; align-items: center; gap: 16px; padding: 10px 18px; border-top: 1px solid var(--border-faint);">
            <span class="ot-key"><span style="width: 11px; height: 11px; border-radius: 50%; box-shadow: inset 0 0 0 2px var(--text-tertiary);"></span>Planned</span>
            <span class="ot-key"><span style="width: 11px; height: 11px; border-radius: 50%; background: var(--text-primary);"></span>Reached</span>
            <span class="ot-key"><span style="width: 11px; height: 11px; border-radius: 50%; background: var(--load-2);"></span>Expected</span>
            <span class="ot-key"><span style="width: 18px; height: 2px; background: var(--load-2);"></span>Slip</span>
            <span class="ot-key"><span style="width: 18px; height: 12px; background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-soft);"></span>Confirmed window</span>
          </div>
        </section>

        <div style="display: flex; flex-direction: column; gap: 14px; min-height: 0;">
          <.holding
            view={@view}
            order={@order}
            kit_lines={@kit_lines}
            rescheduling={@rescheduling}
            refusal={@refusal}
          />
          <.promises view={@view} order={@order} />
        </div>
      </div>
    </div>
    """
  end

  attr :view, :map, required: true
  attr :order, :map, required: true
  attr :kit_lines, :list, required: true
  attr :rescheduling, :map, default: nil
  attr :refusal, :string, default: nil

  defp holding(assigns) do
    assigns =
      assign(assigns,
        ready: Enum.count(assigns.kit_lines, &(&1.status in [:in_stock, :received])),
        line: holding_line(assigns.kit_lines)
      )

    ~H"""
    <section
      class="card in"
      style="--i: 3; position: relative; z-index: 2;"
      aria-label="What is holding it"
      id="holding"
    >
      <div class="card-head">
        <h2 class="h4">What is holding it</h2><span class="cap" style="margin-left: auto;">{spare_text(
          @order
        )}</span>
      </div>
      <div class="card-body" style="display: flex; flex-direction: column; gap: 14px;">
        <div style="display: flex; flex-direction: column; gap: 8px;" title={ready_tip(@kit_lines)}>
          <span class="strong">{@ready} of {length(@kit_lines)} kit lines ready</span>
          <div
            style={"display: grid; grid-template-columns: repeat(#{max(length(@kit_lines), 1)}, minmax(0, 1fr)); gap: 2px;"}
            role="img"
            aria-label={"#{@ready} of #{length(@kit_lines)} kit lines ready"}
          >
            <div
              :for={{line, i} <- Enum.with_index(@kit_lines)}
              class={line.status in [:in_stock, :received] && "grow-x"}
              style={segment_style(line, i, length(@kit_lines))}
            >
            </div>
          </div>
        </div>
        <div
          :if={@line}
          style="display: flex; gap: 12px; padding: 12px 14px; border-radius: 10px; background: var(--surface-2); border: 1px solid var(--border-soft);"
        >
          <div style="flex: 1; min-width: 0;">
            <div class="num t3">{@line.sku}</div>
            <div class="strong" style="margin-top: 2px;">{@line.label}</div>
            <div class="cap" style="margin-top: 2px;" title={"Lead time #{@line.lead_days} days"}>
              {line_detail(@line, @view.history)}
            </div>
          </div>
          <div style="text-align: right; flex: none;">
            <div class="strong">{Format.day(@line.ready_by)}</div>
            <div class="cap">{if @line.status == :ordered, do: "expected", else: "ready by"}</div>
          </div>
        </div>
        <div class="rule"></div>
        <p class="t2" style="line-height: 1.5;">{advice(@order, @line)}</p>
        <div
          :if={@order.crew != []}
          style="display: flex; align-items: center; gap: 8px;"
          title={crew_tip(@order)}
        >
          <div class="avatar-stack">
            <span :for={member <- @order.crew} class="avatar avatar-sm">{initials(member.name)}</span>
          </div>
          <span class="cap">{Enum.map_join(@order.crew, ", ", & &1.name)}</span>
        </div>
        <div style="display: flex; flex-wrap: wrap; gap: 8px; margin-top: 2px; position: relative;">
          <.link
            navigate={~p"/kitting?#{[kit: @order.order_reference]}"}
            class={[
              "btn btn-sm",
              if(@order.kit_status == :ready, do: "btn-secondary", else: "btn-primary")
            ]}
          >
            Open the kit
          </.link>
          <.link
            :if={@order.crew == [] and @order.confirmed_from}
            navigate={~p"/orders/#{@order.order_reference}/crew"}
            class="btn btn-primary btn-sm"
          >
            Book the crew
          </.link>
          <button
            :if={@order.confirmed_from}
            type="button"
            class="btn btn-secondary btn-sm"
            phx-click="reschedule_open"
            id="reschedule-open"
          >
            Reschedule the window
          </button>
          <Reschedule.popover
            :if={@rescheduling}
            params={@rescheduling}
            refusal={@refusal}
            style="left: 0; top: calc(100% + 8px);"
          />
        </div>
      </div>
    </section>
    """
  end

  attr :view, :map, required: true
  attr :order, :map, required: true

  defp promises(assigns) do
    ~H"""
    <section class="card in" style="--i: 4;" aria-label="Promises" id="promises">
      <div class="card-head">
        <h2 class="h4">Promises</h2>
      </div>
      <div
        class="card-body"
        style="display: flex; flex-direction: column; gap: 10px; padding-top: 12px; padding-bottom: 12px;"
      >
        <div style="display: flex; align-items: center; gap: 10px;" id="promise-answer">
          <span>Window answered within 4 hours</span>
          <.verdict promise={:window_answered_within_four_hours} view={@view} order={@order} />
        </div>
        <div class="rule"></div>
        <div style="display: flex; align-items: center; gap: 10px;" id="promise-installed">
          <span>Installed within the window</span>
          <.verdict promise={:installed_within_the_window} view={@view} order={@order} />
        </div>
      </div>
    </section>
    """
  end

  attr :promise, :atom, required: true
  attr :view, :map, required: true
  attr :order, :map, required: true

  defp verdict(assigns) do
    assigns =
      assign(assigns, :run, Enum.find(assigns.view.promises, &(&1.promise == assigns.promise)))

    ~H"""
    <%= case {@promise, @run} do %>
      <% {:window_answered_within_four_hours, %{verdict: :satisfied, resolved_at: at}} -> %>
        <FieldComponents.state style="margin-left: auto;">
          Kept · {Format.between(@order.received_at, at)}
        </FieldComponents.state>
      <% {:installed_within_the_window, %{verdict: :satisfied, via: :or_else}} -> %>
        <FieldComponents.state kind={:muted} style="margin-left: auto;">
          Rescheduled
        </FieldComponents.state>
      <% {_promise, %{verdict: :satisfied}} -> %>
        <FieldComponents.state style="margin-left: auto;">Kept</FieldComponents.state>
      <% {_promise, %{verdict: :violated}} -> %>
        <span class="badge badge-error" style="margin-left: auto;">Broken</span>
      <% {:window_answered_within_four_hours, %{deadline_at: %DateTime{} = due}} -> %>
        <span class="cap" style="margin-left: auto;">due {Format.stamp(due, " ")}</span>
      <% {:installed_within_the_window, %{deadline_at: %DateTime{} = due}} -> %>
        <span class="cap" style="margin-left: auto;">by {Format.day(Format.local_day(due))}</span>
      <% {:installed_within_the_window, _none} -> %>
        <span class="cap" style="margin-left: auto;">{if @order.confirmed_from,
          do: "from #{Format.day(@order.confirmed_from)}",
          else: "once a window is confirmed"}</span>
      <% _none -> %>
        <span class="cap" style="margin-left: auto;">–</span>
    <% end %>
    """
  end

  defp window(%{confirmed_from: %Date{} = from, confirmed_to: to}), do: {from, to}
  defp window(%{proposed_from: %Date{} = from, proposed_to: to}), do: {from, to}
  defp window(order), do: {order.requested_from, order.requested_to}

  defp window_name(%{confirmed_from: %Date{}}), do: "window"
  defp window_name(%{proposed_from: %Date{}}), do: "proposed window"
  defp window_name(_order), do: "asked for"

  defp window_text(order) do
    {from, to} = window(order)
    Format.range(from, to)
  end

  # A line each week; a label on as many as fit: every week, every second or fourth counted from
  # this week's (so it keeps its label), or else each month where it starts. A label with no room
  # before the axis ends is left out.
  defp weeks(days, dw, today) do
    this_week = Date.add(today, 1 - Date.day_of_week(today))
    mondays = days |> Enum.chunk_every(5) |> Enum.map(&hd/1)
    week_px = 5 * dw
    step = Enum.find([1, 2, 4], &(&1 * week_px >= @label_px))
    anchor = Enum.find_index(mondays, &(&1 == this_week)) || 0

    mondays
    |> Enum.with_index()
    |> Enum.map(fn {monday, w} ->
      x = Float.round(w * week_px, 1)

      %{
        x: x,
        label: if(x + @label_px <= @track, do: week_label(monday, w - anchor, step)),
        color: if(monday == this_week, do: "var(--text-primary)", else: "var(--text-tertiary)")
      }
    end)
    |> spaced()
  end

  # No label closer to the one before it than a label's room.
  defp spaced(weeks) do
    weeks
    |> Enum.map_reduce(nil, fn
      %{label: nil} = week, last -> {week, last}
      week, last when last != nil and week.x - last < @label_px -> {%{week | label: nil}, last}
      week, _last -> {week, week.x}
    end)
    |> elem(0)
  end

  defp week_label(monday, from_this_week, nil) do
    first = Date.beginning_of_month(Date.add(monday, 6))
    if from_this_week == 0 or Date.compare(first, monday) != :lt, do: Format.month(first)
  end

  defp week_label(monday, from_this_week, step) do
    if rem(from_this_week, step) == 0, do: Format.day_month(monday)
  end

  # Each stage's row: its status, its marks, the slip between them, and a note.
  defp rows(view, days, dw, today) do
    order = view.order

    view.stages
    |> Enum.map(&History.moved_arrival/1)
    |> Enum.with_index()
    |> Enum.map(fn {stage, i} ->
      planned = planned_day(stage)
      reached = stage.reached_at && Format.local_day(stage.reached_at)
      expected = expected(stage, order, reached)
      ctx = %{days: days, dw: dw, today: today, order: order}

      %{
        i: i + 2,
        n: Integer.to_string(stage.position),
        stage: stage.stage,
        name: History.name(stage.stage),
        status: status(stage, planned, reached, expected),
        colour: colour(planned, reached, expected),
        marks: marks(stage, planned, reached, expected, ctx),
        lines: lines(planned, reached, expected, stage, ctx, i),
        notes: notes(planned, reached, expected, stage, ctx)
      }
    end)
  end

  defp planned_day(%{planned_at: nil}), do: nil
  defp planned_day(%{stage: stage, planned_at: at}), do: History.planned_day(stage, at)

  # A kit not ready yet is expected on the day it is ready by.
  defp expected(%{stage: :kitted}, %{kit_ready_by: %Date{} = ready, kit_status: status}, nil)
       when status != :ready,
       do: ready

  defp expected(_stage, _order, _reached), do: nil

  defp status(%{reached_at: %DateTime{} = at}, _planned, _reached, _expected),
    do: "Reached #{Format.day(Format.local_day(at))} #{Format.clock(at)}"

  defp status(_stage, planned, nil, %Date{} = expected)
       when planned != nil and planned != expected,
       do: "Expected #{Format.day(expected)} · planned #{Format.day(planned)}"

  defp status(_stage, _planned, nil, %Date{} = expected), do: "Expected #{Format.day(expected)}"

  defp status(%{stage: stage}, %Date{} = planned, nil, _expected)
       when stage in [:scheduled, :installed],
       do: "Planned by #{Format.day(planned)}"

  defp status(_stage, %Date{} = planned, nil, _expected), do: "Planned #{Format.day(planned)}"
  defp status(_stage, nil, nil, _expected), do: "Not planned yet"

  defp colour(_planned, %Date{}, _expected), do: "var(--text-secondary)"

  defp colour(_planned, nil, %Date{}), do: "var(--text-primary)"

  defp colour(_planned, _reached, _expected), do: "var(--text-tertiary)"

  defp cx(ctx, date), do: Axis.index(ctx.days, date) * ctx.dw + ctx.dw / 2

  defp marks(stage, planned, reached, expected, ctx) do
    ring =
      planned && Axis.on?(ctx.days, planned) &&
        %{
          tip: "Planned #{Format.day(planned)}",
          style:
            "left: #{px(cx(ctx, planned) - 6)}px; box-shadow: 0 0 0 2px var(--surface-1), inset 0 0 0 2px var(--text-tertiary); background: var(--surface-1); --c: 6;"
        }

    hit =
      reached && Axis.on?(ctx.days, reached) &&
        %{
          tip: "Reached #{Format.stamp(stage.reached_at)}",
          style:
            "left: #{px(cx(ctx, reached) - 6)}px; background: var(--text-primary); box-shadow: 0 0 0 2px var(--surface-1); --c: 12;"
        }

    exp =
      expected && Axis.on?(ctx.days, expected) &&
        %{
          tip: "Expected #{Format.day(expected)}, when the kit's last line arrives",
          style:
            "left: #{px(cx(ctx, expected) - 6)}px; background: var(--load-2); box-shadow: 0 0 0 2px var(--surface-1); --c: 14;"
        }

    Enum.filter([ring, hit, exp], & &1)
  end

  # The slips: reached after the plan, booked well before it, expected after it, and the days
  # an expected kit leaves before the window.
  defp lines(planned, reached, expected, stage, ctx, i) do
    [
      late_span(planned, reached),
      ahead_span(planned, reached, stage),
      late_span(planned, expected),
      spare_span(expected, ctx.order.confirmed_from)
    ]
    |> Enum.zip(["var(--load-2)", "var(--load-1)", "var(--load-2)", "var(--border-strong)"])
    |> Enum.with_index()
    |> Enum.flat_map(fn
      {{nil, _colour}, _n} -> []
      {{{from, to}, colour}, n} -> [line(ctx, from, to, colour, i + div(n, 3))]
    end)
  end

  defp late_span(%Date{} = planned, %Date{} = actual) do
    if Date.compare(actual, planned) == :gt, do: {planned, actual}
  end

  defp late_span(_planned, _actual), do: nil

  defp ahead_span(%Date{} = planned, %Date{} = reached, %{stage: :scheduled}) do
    if Date.diff(planned, reached) > 7, do: {reached, planned}
  end

  defp ahead_span(_planned, _reached, _stage), do: nil

  defp spare_span(%Date{} = expected, %Date{} = start) do
    if Date.compare(start, expected) == :gt, do: {expected, start}
  end

  defp spare_span(_expected, _start), do: nil

  defp line(ctx, from, to, colour, i) do
    a = cx(ctx, from)
    b = cx(ctx, to)

    "position: absolute; top: 36px; height: 2px; left: #{px(a)}px; width: #{px(max(b - a, 0))}px; background: #{colour}; border-radius: 1px; --i: #{i};"
  end

  defp notes(planned, reached, expected, stage, ctx) do
    [
      slip_note(ctx, late_span(planned, reached)),
      ahead_note(ctx, ahead_span(planned, reached, stage)),
      slip_note(ctx, late_span(planned, expected)),
      expected && ctx.order.confirmed_from && spare_note(ctx, expected)
    ]
    |> Enum.filter(& &1)
  end

  defp slip_note(_ctx, nil), do: nil

  # Set just left of the plan's ring, whatever its width.
  defp slip_note(ctx, {from, to}) do
    days = length(WorkingDays.between(Date.add(from, 1), to))

    %{
      text: "+#{Format.plural(days, "day", "days")}",
      style:
        "left: #{px(cx(ctx, from) - 10)}px; transform: translateX(-100%); color: var(--text-primary); --i: 12;"
    }
  end

  defp ahead_note(_ctx, nil), do: nil

  # How far ahead of the work the crew was booked: to the window's first day.
  defp ahead_note(ctx, {reached, planned}) do
    weeks = div(Date.diff(ctx.order.confirmed_from || planned, reached), 7)
    note(ctx, reached, "booked #{Format.plural(weeks, "week", "weeks")} ahead", 10, nil)
  end

  defp spare_note(ctx, expected) do
    case Kits.spare_days(expected, ctx.order.confirmed_from) do
      days when days >= 0 ->
        note(
          ctx,
          WorkingDays.next(Date.add(expected, 1)),
          "#{Format.plural(days, "day", "days")} spare",
          -10,
          nil
        )

      _late ->
        nil
    end
  end

  defp note(ctx, date, text, dx, colour) do
    colour = if colour, do: " color: #{colour};", else: ""
    %{text: text, style: "left: #{px(cx(ctx, date) + dx)}px;#{colour} --i: 12;"}
  end

  defp px(value), do: :erlang.float_to_binary(value * 1.0, decimals: 1)

  defp holding_line(kit_lines) do
    kit_lines
    |> Enum.reject(&(&1.status in [:in_stock, :received]))
    |> Enum.max_by(& &1.ready_by, Date, fn -> nil end)
  end

  defp spare_text(%{kit_status: :ready}), do: "kit ready"
  defp spare_text(%{confirmed_from: nil}), do: "no window yet"
  defp spare_text(%{kit_ready_by: nil}), do: ""

  defp spare_text(order) do
    case Kits.spare_days(order.kit_ready_by, order.confirmed_from) do
      days when days < 0 -> "#{Format.plural(-days, "working day", "working days")} late"
      days -> "#{Format.plural(days, "working day", "working days")} spare"
    end
  end

  defp ready_tip(kit_lines) do
    ready =
      for line <- kit_lines,
          line.status in [:in_stock, :received],
          do: "#{line.label} (#{status_word(line.status)} #{Format.day_month(line.ready_by)})"

    if ready == [], do: "No line is ready yet.", else: "Ready: " <> Enum.join(ready, "; ") <> "."
  end

  defp status_word(:in_stock), do: "in stock"
  defp status_word(:received), do: "received"

  defp segment_style(line, i, count) do
    radius =
      cond do
        count == 1 -> "border-radius: 3px;"
        i == 0 -> "border-radius: 3px 0 0 3px;"
        i == count - 1 -> "border-radius: 0 3px 3px 0;"
        true -> ""
      end

    fill =
      if line.status in [:in_stock, :received],
        do: "background: var(--text-primary); --i: #{i + 4};",
        else: "background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-soft);"

    "height: 6px; #{radius} #{fill}"
  end

  defp line_detail(%{status: :ordered} = line, history) do
    ordered = Enum.find(history, &(&1.fact == :kit_line_ordered and &1.sku == line.sku))

    on =
      if ordered,
        do: " · ordered #{Format.day_month(Format.local_day(ordered.occurred_at))}",
        else: ""

    "#{line.quantity} needed#{on}"
  end

  defp line_detail(%{from_stock: true} = line, _history),
    do: "#{line.quantity} needed · to pick from stock"

  defp line_detail(line, _history),
    do: "#{line.quantity} needed · to order, #{line.lead_days} days lead"

  defp advice(%{confirmed_from: nil}, _line),
    do: "Answer the order first: the kit is gathered for the window confirmed."

  defp advice(%{kit_status: :ready, crew: []}, _line),
    do: "The kit is ready: book a crew of two for the window."

  defp advice(%{kit_status: :ready}, _line),
    do: "The kit is ready and the crew is booked: nothing holds it."

  defp advice(_order, nil), do: "Every line is in."

  defp advice(order, %{status: :ordered} = line) do
    start = order.confirmed_from

    "Ask the supplier to confirm #{weekday_name(line.ready_by)}. If the #{line |> Orders.line_name() |> Orders.in_sentence()} slip past #{Format.day(WorkingDays.previous(start))}, reschedule before #{weekday_name(start)}."
  end

  defp advice(order, %{from_stock: true}),
    do:
      "Everything is on the shelves: the warehouse picks it before #{Format.day(WorkingDays.previous(order.confirmed_from))}."

  defp advice(_order, line),
    do:
      "Order the #{line |> Orders.line_name() |> Orders.in_sentence()} now: they take #{line.lead_days} days."

  defp weekday_name(date),
    do:
      Enum.at(
        ~w(Monday Tuesday Wednesday Thursday Friday Saturday Sunday),
        Date.day_of_week(date) - 1
      )

  defp crew_tip(order),
    do: "Booked for #{window_text(order)}: #{Enum.map_join(order.crew, " and ", & &1.name)}"

  defp initials(name) do
    parts = String.split(name, " ", trim: true)
    String.upcase(String.first(List.first(parts)) <> String.first(List.last(parts)))
  end
end
