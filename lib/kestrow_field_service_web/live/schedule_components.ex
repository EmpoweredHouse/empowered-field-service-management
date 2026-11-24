defmodule KestrowFieldServiceWeb.ScheduleComponents do
  @moduledoc """
  The schedule's Gantt as the design draws it: 14 px a weekday from the Monday of last week, 11
  weeks, moved two weeks a step by `?from=` (the axis's first Monday) and back to today; the firm
  two weeks banded, tied to today and cut where the axis ends; a bar that runs off the axis cut
  square at its edge; each row's kit as a line to the day it is ready with its
  diamond (filled ready, outlined expected, coral late), its window as a bar, a reached stay on
  site filled, a first window that moved as a ghost, and an unconfirmed order hatched where the
  customer asked and where it would fit.
  """
  use KestrowFieldServiceWeb, :html

  alias KestrowFieldService.Kits
  alias KestrowFieldServiceWeb.{Axis, Format, History, Kfs, Orders, Sites}

  @dw 14
  @weeks 11
  @label 355
  @step 14

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :region, :atom, default: nil
  attr :from, Date, default: nil, doc: "the axis's first Monday, when moved off today"

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <Kfs.failed>The schedule could not be read just now.</Kfs.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def page(assigns) do
    today = assigns.view.today
    # The Monday the axis starts on at today: last week's.
    [home | _] = Axis.weekdays(Date.add(today, -7), 1)
    [first | _] = days = Axis.weekdays(assigns.from || home, @weeks)
    next_monday = Date.add(today, 8 - Date.day_of_week(today))
    forecast = Date.add(next_monday, 14)
    rows = assigns.view.confirmed ++ assigns.view.unconfirmed
    moved = &schedule(assigns.region, if(&1 != home, do: &1))

    assigns =
      assign(assigns,
        days: days,
        dw: @dw,
        chart: length(days) * @dw,
        label: @label,
        weeks: weeks(days, today),
        holidays: Enum.filter(days, &KestrowFieldService.WorkingDays.bank_holiday?/1),
        firm: Axis.clip(days, next_monday, Date.add(next_monday, 11), @dw),
        forecast_x:
          if(Date.compare(forecast, List.last(days)) != :gt,
            do: Axis.x(days, forecast, @dw) + 6
          ),
        today_x: if(Axis.on?(days, today), do: Axis.x(days, today, @dw) + round(@dw * 0.45)),
        at_today: first == home,
        back: moved.(Date.add(first, -@step)),
        forward: moved.(Date.add(first, @step)),
        kept: if(first != home, do: first),
        rows: rows
      )

    ~H"""
    <div class="content" style="gap: 16px;">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">Schedule</h1>
          <p class="sub">Every open order on one time axis: the kit, the window, and what moved.</p>
        </div>
        <div class="head-right" style="gap: 16px;">
          <div class="t3" id="schedule-counts">
            <span class="num strong">{length(@rows)}</span>
            open · <span class="num strong">{length(@view.confirmed)}</span>
            confirmed · <span class="num strong">{length(@view.unconfirmed)}</span>
            not yet
          </div>
          <Kfs.weeks
            back={@back}
            today={schedule(@region, nil)}
            forward={@forward}
            at_today={@at_today}
          />
          <div class="seg" role="group" aria-label="Region">
            <.link
              patch={schedule(nil, @kept)}
              class={@region == nil && "on"}
              id="region-all"
            >All regions</.link>
            <.link
              patch={schedule(:north, @kept)}
              class={@region == :north && "on"}
              id="region-north"
            >North</.link>
            <.link
              patch={schedule(:midlands, @kept)}
              class={@region == :midlands && "on"}
              id="region-midlands"
            >Midlands</.link>
          </div>
        </div>
      </div>

      <section
        class="card in"
        style="--i: 1; flex: 1; min-height: 0; display: flex; flex-direction: column; overflow: hidden;"
        aria-label="Gantt of open orders"
      >
        <div style={"display: grid; grid-template-columns: #{@label}px #{@chart}px; border-bottom: 1px solid var(--border-faint); height: 52px; flex: none;"}>
          <div style="display: grid; grid-template-columns: 66px minmax(0, 1fr) 52px; gap: 8px; align-items: end; padding: 0 12px 8px 16px;">
            <span class="eyebrow">Order</span><span class="eyebrow">Customer · site</span><span class="eyebrow">Crew</span>
          </div>
          <div style="position: relative; height: 52px;">
            <div
              :if={@firm}
              style={"position: absolute; left: #{elem(@firm, 0)}px; width: #{elem(@firm, 1)}px; top: 6px; height: 18px; border-radius: 4px; background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-soft); display: flex; align-items: center; justify-content: center; overflow: hidden;"}
              id="firm-band"
            >
              <span
                class="eyebrow"
                style="line-height: 1; color: var(--text-secondary); white-space: nowrap;"
              >Firm · 2 weeks</span>
            </div>
            <div
              :if={@forecast_x}
              style={"position: absolute; left: #{@forecast_x}px; top: 6px; height: 18px; display: flex; align-items: center;"}
              id="forecast-label"
            >
              <span class="eyebrow" style="line-height: 1;">Forecast</span>
            </div>
            <div
              :for={w <- @weeks}
              style={"position: absolute; left: #{w.x}px; bottom: 8px; width: #{5 * @dw}px; padding-left: 5px;"}
            >
              <span
                class="num"
                style={"font-size: 10px; color: #{if w.now, do: "var(--text-primary)", else: "var(--text-tertiary)"};"}
              >{w.label}</span>
            </div>
            <div
              :if={@today_x}
              class="fade"
              style={"position: absolute; left: #{@today_x}px; top: 5px; transform: translateX(-50%); --i: 20;"}
              id="today-badge"
            >
              <span class="badge badge-fill" style="padding: 2px 6px;">Today</span>
            </div>
          </div>
        </div>

        <div style="position: relative; flex: 1; min-height: 0; overflow-y: auto;" id="gantt">
          <div
            aria-hidden="true"
            style={"position: absolute; left: #{@label}px; top: 0; bottom: 0; width: #{@chart}px; pointer-events: none;"}
          >
            <div
              :for={w <- @weeks}
              style={"position: absolute; left: #{w.x}px; top: 0; bottom: 0; width: 1px; background: var(--border-faint);"}
            >
            </div>
            <div
              :for={day <- @holidays}
              class="hatch"
              title={"#{Format.day_month(day)}, bank holiday"}
              style={"position: absolute; left: #{Axis.x(@days, day, @dw)}px; top: 0; bottom: 0; width: #{@dw}px; opacity: 0.7;"}
            >
            </div>
          </div>

          <%= for {row, i} <- Enum.with_index(@rows) do %>
            <div
              :if={i == length(@view.confirmed) and @view.unconfirmed != []}
              style="height: 26px; display: flex; align-items: center; gap: 8px; padding: 0 16px; border-bottom: 1px solid var(--border-faint); background: var(--surface-2); position: relative;"
              id="not-yet-confirmed"
            >
              <span class="eyebrow">Not yet confirmed</span><span class="cap">drawn where the customer asked, or the estimate</span>
            </div>
            <.gantt_row row={row} i={i + 2} days={@days} view={@view} label={@label} chart={@chart} />
          <% end %>
          <p
            :if={@rows == []}
            class="cap"
            style="padding: 18px; position: relative;"
            id="schedule-empty"
          >
            No open orders. New orders from Sales appear in the inbox.
          </p>

          <div
            :if={@today_x}
            aria-hidden="true"
            class="fade"
            id="today-line"
            style={"position: absolute; left: #{@label + @today_x - 1}px; top: 0; bottom: 0; width: 2px; background: var(--accent-mark); --i: 20; pointer-events: none;"}
          >
          </div>
        </div>

        <div style="flex: none; display: flex; align-items: center; gap: 20px; padding: 10px 16px; border-top: 1px solid var(--border-faint); flex-wrap: wrap;">
          <span class="sg-key"><span style="width: 22px; height: 12px; border-radius: 3px; background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-strong);"></span>Window, planned</span>
          <span class="sg-key"><span style="width: 22px; height: 12px; border-radius: 3px; background: var(--load-3);"></span>On site, reached</span>
          <span class="sg-key" title="Kit ready: filled. Expected: outlined. Late: coral.">
            <span style="width: 18px; height: 3px; border-radius: 2px; background: var(--load-3);"></span><span style="width: 8px; height: 8px; transform: rotate(45deg); background: var(--text-primary); margin-left: -2px;"></span><span style="width: 8px; height: 8px; transform: rotate(45deg); background: var(--surface-1); box-shadow: inset 0 0 0 1.5px var(--text-primary); margin-left: 3px;"></span><span style="width: 8px; height: 8px; transform: rotate(45deg); background: var(--error-ink); margin-left: 3px;"></span>Kit: ready, expected, late
          </span>
          <span class="sg-key"><span
            class="hatch-soft"
            style="width: 22px; height: 12px; border-radius: 3px; box-shadow: inset 0 0 0 1px var(--border-soft);"
          ></span>Proposed · estimate</span>
          <span class="sg-key"><span
            class="hatch"
            style="width: 22px; height: 12px; border-radius: 3px;"
          ></span>Asked for · bank holiday</span>
        </div>
      </section>
    </div>
    """
  end

  attr :row, :map, required: true
  attr :i, :integer, required: true
  attr :days, :list, required: true
  attr :view, :map, required: true
  attr :label, :integer, required: true
  attr :chart, :integer, required: true

  defp gantt_row(assigns) do
    assigns =
      assign(assigns,
        order: assigns.row.order,
        bars: bars(assigns.row, assigns.days, assigns.view.today),
        notes: notes(assigns.row, assigns.days, assigns.view)
      )

    ~H"""
    <div
      class="sg-row in"
      style={"grid-template-columns: #{@label}px #{@chart}px; --i: #{@i};"}
      id={"row-#{@order.order_reference}"}
    >
      <div class="sg-label">
        <.link navigate={~p"/orders/#{@order.order_reference}/timeline"} class="sg-ref">{@order.order_reference}</.link>
        <div style="min-width: 0;" title={window_tip(@row)}>
          <div class="sg-cust">{@order.customer_name}</div>
          <div class="sg-meta">{Sites.district(@order)}</div>
        </div>
        <div class="avatar-stack">
          <span :for={member <- @order.crew} class="avatar avatar-sm" title={member.name}>{initials(
            member.name
          )}</span>
          <span
            :if={@order.crew == [] and @order.confirmed_from}
            class="err"
            style="white-space: nowrap;"
          >No crew</span>
        </div>
      </div>
      <div class="sg-track">
        <div :for={bar <- @bars} class={bar.class} title={bar.tip} style={"#{bar.style} --i: #{@i};"}>
        </div>
        <span :for={note <- @notes} class="sg-note fade" style={note.style}>{note.text}</span>
      </div>
    </div>
    """
  end

  defp schedule(region, from) do
    query = for {key, value} <- [region: region, from: from], value, do: {key, to_string(value)}
    if query == [], do: ~p"/schedule", else: ~p"/schedule?#{query}"
  end

  defp weeks(days, today) do
    days
    |> Enum.chunk_every(5)
    |> Enum.with_index()
    |> Enum.map(fn {[monday | _], w} ->
      %{x: w * 5 * @dw, label: Format.day_month(monday), now: Date.diff(today, monday) in 0..6}
    end)
  end

  defp bars(row, days, today) do
    (kit_bars(row, days, today) ++ window_bars(row, days, today) ++ diamond(row, days))
    |> Enum.reject(&is_nil/1)
  end

  defp kit_bars(%{order: %{kit_ready_by: nil}}, _days, _today), do: []

  # From the day the order came in to the day the kit is ready; an unready kit's line is done up
  # to today, and paler from today on.
  defp kit_bars(%{order: order} = row, days, today) do
    received = Format.local_day(order.received_at)
    ready = order.kit_ready_by
    tip = kit_tip(row)

    if order.kit_status != :ready and Date.compare(ready, today) == :gt,
      do: [
        line(days, received, Enum.max([today, received], Date), "var(--load-3)", tip),
        line(days, Date.add(today, 1), ready, "var(--load-1)", tip)
      ],
      else: [line(days, received, ready, "var(--load-3)", tip)]
  end

  defp line(days, from, to, colour, tip) do
    case Axis.clip(days, from, to, @dw) do
      nil ->
        nil

      {left, width} ->
        %{
          class: "sg-bar grow-x",
          tip: tip,
          style:
            "left: #{left}px; width: #{max(4, width)}px; top: 15.5px; height: 3px; border-radius: #{radius(days, from, to, 2)}; background: #{colour};"
        }
    end
  end

  # A bar the axis cuts is square where it is cut, so it reads as going on past the edge.
  defp radius([first | _] = days, from, to, r) do
    left = if Date.compare(from, first) == :lt, do: 0, else: r
    right = if Date.compare(to, List.last(days)) == :gt, do: 0, else: r
    "#{left}px #{right}px #{right}px #{left}px"
  end

  defp window_bars(
         %{order: %{confirmed_from: %Date{} = from, confirmed_to: to} = order} = row,
         days,
         today
       ) do
    ghost(row, days) ++
      [
        bar(
          days,
          from,
          to,
          "sg-bar grow-x",
          "background: var(--surface-3); box-shadow: inset 0 0 0 1px var(--border-strong);",
          window_tip(row)
        )
      ] ++
      on_site(order, days, today)
  end

  defp window_bars(%{order: order} = row, days, _today) do
    asked =
      bar(
        days,
        order.requested_from,
        order.requested_to,
        "sg-bar hatch fade",
        "opacity: 0.75;",
        "Asked for #{Format.range(order.requested_from, order.requested_to)}"
      )

    soft =
      case soft_window(row) do
        nil ->
          []

        {from, to, tip} ->
          [
            bar(
              days,
              from,
              to,
              "sg-bar hatch-soft grow-x",
              "box-shadow: inset 0 0 0 1px var(--border-strong);",
              tip
            )
          ]
      end

    [asked | soft]
  end

  defp soft_window(%{order: %{proposed_from: %Date{} = from, proposed_to: to}}),
    do: {from, to, "Proposed #{Format.range(from, to)}, waiting for the customer"}

  defp soft_window(%{
         estimate: %{earliest_start: %Date{} = from, estimated_end: to} = estimate,
         order: order
       }) do
    due = Format.stamp(KestrowFieldService.WorkingDays.answer_due(order.received_at), " ")

    {from, to,
     "Estimate #{Format.range(from, to)}, limited by #{estimate.limited_by}. Answer due #{due}"}
  end

  defp soft_window(_row), do: nil

  defp bar(days, from, to, class, style, tip) do
    case Axis.clip(days, from, to, @dw) do
      nil ->
        nil

      {left, width} ->
        %{
          class: class,
          tip: tip,
          style:
            "left: #{left}px; width: #{width}px; top: 9px; height: 16px; border-radius: #{radius(days, from, to, 4)}; #{style}"
        }
    end
  end

  # The first window of an order that moved, and the day its site was not ready.
  defp ghost(%{history: history}, days) do
    case history |> Enum.filter(&(&1.fact == :window_rescheduled)) |> List.first() do
      %{replaced_from: %Date{} = from, replaced_to: %Date{} = to} ->
        first =
          bar(
            days,
            from,
            to,
            "sg-bar grow-x",
            "box-shadow: inset 0 0 0 1px var(--border-strong);",
            "First window #{Format.range(from, to)}"
          )

        [first | not_ready_ticks(history, days)]

      _none ->
        []
    end
  end

  defp not_ready_ticks(history, days) do
    for fact <- history,
        fact.fact == :site_not_ready,
        day = Format.local_day(fact.occurred_at),
        Axis.on?(days, day) do
      %{
        class: "sg-bar fade",
        tip:
          "Site not ready, #{Format.stamp(fact.occurred_at)}: #{History.problem(fact.site_problem)}",
        style:
          "left: #{Axis.x(days, day, @dw) + 1}px; top: 5px; width: 2px; height: 24px; border-radius: 1px; background: var(--error-ink);"
      }
    end
  end

  defp on_site(
         %{status: status, on_site_at: %DateTime{} = at, installed_at: installed},
         days,
         today
       )
       when status in [:on_site, :installed] do
    day = Format.local_day(at)
    until = if installed, do: Format.local_day(installed), else: today

    [
      bar(
        days,
        day,
        until,
        "sg-bar grow-x",
        "background: var(--load-3);",
        "On site since #{Format.stamp(at)}"
      ),
      if Axis.on?(days, day) do
        %{
          class: "sg-bar cell-in",
          tip: "Crew on site, #{Format.stamp(at)}",
          style:
            "left: #{Axis.x(days, day, @dw) + 2}px; top: 12px; width: 10px; height: 10px; border-radius: 50%; background: var(--text-primary); box-shadow: 0 0 0 2px var(--surface-1); --c: 30;"
        }
      end
    ]
  end

  defp on_site(_order, _days, _today), do: []

  defp diamond(%{order: %{confirmed_from: nil}}, _days), do: []
  defp diamond(%{order: %{kit_ready_by: nil}}, _days), do: []
  defp diamond(%{order: %{status: :on_site}}, _days), do: []

  defp diamond(%{order: order} = row, days) do
    {background, ring} =
      cond do
        order.kit_status == :ready ->
          {"var(--text-primary)", ""}

        late?(order) ->
          {"var(--error-ink)", ""}

        true ->
          {"var(--surface-1)",
           " box-shadow: 0 0 0 2px var(--surface-1), inset 0 0 0 1.5px var(--text-primary);"}
      end

    if Axis.on?(days, order.kit_ready_by) do
      [
        %{
          class: "sg-dia fade",
          tip: kit_tip(row),
          style:
            "left: #{Axis.x(days, order.kit_ready_by, @dw) + 2}px; background: #{background};#{ring} --c: 30;"
        }
      ]
    else
      []
    end
  end

  defp late?(%{kit_ready_by: ready, confirmed_from: %Date{} = start}),
    do: Date.compare(ready, start) == :gt

  defp late?(_order), do: false

  defp kit_tip(%{order: %{kit_status: :ready} = order}),
    do: "Kitting, complete #{Format.day(order.kit_ready_by)}"

  defp kit_tip(%{order: %{confirmed_from: nil} = order}),
    do: "Lines open: ready by #{Format.day(order.kit_ready_by)}"

  defp kit_tip(%{order: %{kit_status: :to_pick} = order}),
    do:
      "All in stock: pick by #{Format.day(KestrowFieldService.WorkingDays.previous(order.confirmed_from))}"

  defp kit_tip(%{order: order, kit: kit}) do
    case kit
         |> Enum.reject(&(&1.status in [:in_stock, :received]))
         |> Enum.max_by(& &1.ready_by, Date, fn -> nil end) do
      %{status: :ordered} = line ->
        "#{Orders.line_name(line)} on order, due #{Format.day(line.ready_by)}"

      _other ->
        "To order: ready by #{Format.day(order.kit_ready_by)}"
    end
  end

  defp window_tip(%{
         order: %{confirmed_from: %Date{} = from, confirmed_to: to} = order,
         history: history
       }) do
    moved =
      case Enum.find(history, &(&1.fact == :window_rescheduled)) do
        %{replaced_from: %Date{} = f, replaced_to: %Date{} = t} ->
          ", moved from #{Format.short_range(f, t)}"

        _none ->
          ""
      end

    on_site = if order.status == :on_site, do: " · on site", else: ""
    "Window #{Format.range(from, to)}#{moved}#{on_site}"
  end

  defp window_tip(%{order: order} = row) do
    soft =
      case soft_window(row) do
        {from, to, _tip} ->
          " · #{if order.proposed_from, do: "proposed", else: "estimate"} #{Format.range(from, to)}"

        nil ->
          ""
      end

    "Asked for #{Format.short_range(order.requested_from, order.requested_to)}#{soft}"
  end

  # One note, after the window, on a row with an exception: a late or tight kit, a site that was
  # not ready, a certificate that ends with the window, days past eight hours. Only where some of
  # the window is on the axis; one that runs to the axis's end has its note just past it.
  defp notes(%{order: %{confirmed_from: nil}}, _days, _view), do: []

  defp notes(%{order: order} = row, days, view) do
    at = KestrowFieldService.WorkingDays.next(Date.add(order.confirmed_to, 1))
    shown? = Axis.clip(days, order.confirmed_from, order.confirmed_to, @dw) != nil

    case shown? and note(row, view) do
      {text, colour} ->
        [%{text: text, style: "left: #{Axis.x(days, at, @dw) + 4}px;#{colour} --i: 14;"}]

      _none ->
        []
    end
  end

  defp note(%{order: order} = row, view) do
    spare = spare(order)

    Enum.find_value(
      [
        fn -> late_note(spare) end,
        fn -> moved_note(row) end,
        fn -> tight_note(spare) end,
        fn ->
          with(
            ending when is_binary(ending) <- ending_certificate(order, view.roster),
            do: {ending, ""}
          )
        end,
        fn -> with(hours when is_float(hours) <- overtime(order), do: {"#{hours} h days", ""}) end
      ],
      & &1.()
    )
  end

  defp spare(%{kit_ready_by: nil}), do: nil
  defp spare(%{kit_status: :ready}), do: nil
  defp spare(order), do: Kits.spare_days(order.kit_ready_by, order.confirmed_from)

  defp late_note(spare) when is_integer(spare) and spare < 0,
    do: {"kit #{Format.plural(-spare, "day", "days")} late", " color: var(--error-ink);"}

  defp late_note(_spare), do: nil

  defp tight_note(spare) when is_integer(spare) and spare in 0..1,
    do: {"#{Format.plural(spare, "day", "days")} spare", ""}

  defp tight_note(_spare), do: nil

  defp moved_note(%{order: %{status: :on_site}}), do: nil

  defp moved_note(%{history: history}) do
    if Enum.any?(
         history,
         &(&1.fact == :window_rescheduled and &1.reschedule_reason == :site_not_ready)
       ),
       do: {"site not ready · moved", ""}
  end

  defp ending_certificate(order, roster) do
    Enum.find_value(order.crew, fn member ->
      with %{qualifications: held} <- Map.get(roster, member.installer_id),
           %{} = q <-
             Enum.find(
               held,
               &(&1.code in order.required_qualifications and
                   Date.diff(&1.valid_until, order.confirmed_to) in 0..2)
             ) do
        "#{Format.first_name(member.name)}’s #{Orders.qualification_code(q.code)} ends #{Format.day_month(q.valid_until)}"
      end
    end)
  end

  defp overtime(%{crew: []}), do: nil

  defp overtime(order) do
    days =
      length(KestrowFieldService.WorkingDays.between(order.confirmed_from, order.confirmed_to))

    per_day = order.install_minutes / length(order.crew) / 60 / max(days, 1)
    if per_day > 8, do: Float.round(per_day, 1)
  end

  defp initials(name) do
    parts = String.split(name, " ", trim: true)
    String.upcase(String.first(List.first(parts)) <> String.first(List.last(parts)))
  end
end
