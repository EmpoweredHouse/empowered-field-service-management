defmodule FieldServiceWeb.OperationsComponents do
  @moduledoc """
  The operations dashboard as the design draws it: four figures of the weeks behind with their
  sparklines, the utilisation chart (history, now, the firm weeks, the forecast) against the
  75–85% target, the decisions of the week with the count at risk, and the open orders by stage.
  """
  use FieldServiceWeb, :html

  alias FieldService.{Kits, Record}
  alias FieldServiceWeb.{FieldComponents, Format, LoadViews, Orders}

  @plot_w 600
  @max 110
  @bw 22

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :range, :atom, required: true
  attr :region, :atom, default: nil
  attr :picking, :boolean, default: false

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <FieldComponents.failed>The dashboard could not be read just now.</FieldComponents.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def page(assigns) do
    view = assigns.view
    roster = Map.new(view.roster, &{&1.installer_id, &1})
    risks = LoadViews.risks(%{board: view.board, roster: roster, today: view.today})

    assigns =
      assign(assigns,
        tiles: tiles(view.record),
        chart: chart(view),
        decisions: decisions(view),
        risks: risks,
        stages: stages(view),
        open: Enum.count(view.board, &(&1.stage != :installed))
      )

    ~H"""
    <div class="content" style="gap: 14px; padding-top: 20px;">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 5px;">
          <h1 class="title">Operations</h1>
          <p class="sub">Week of {Format.day_month(@view.this_week)} {@view.this_week.year}</p>
        </div>
        <div class="head-right" style="gap: 12px; position: relative;">
          <button
            type="button"
            class="op-pick"
            aria-haspopup="listbox"
            aria-label="Time range"
            phx-click="pick"
            id="range-pick"
          >
            {range_label(@range)}<svg
              width="14"
              height="14"
              viewBox="0 0 24 24"
              fill="none"
              stroke="currentColor"
              stroke-width="1.5"
              aria-hidden="true"
              style="color: var(--text-tertiary);"
            ><polyline points="6 9 12 15 18 9"></polyline></svg>
          </button>
          <div
            :if={@picking}
            class="pop pop-in"
            role="listbox"
            style="top: calc(100% + 6px); left: 0; padding: 6px; display: flex; flex-direction: column; gap: 2px; min-width: 200px;"
            phx-click-away="pick"
          >
            <.link
              :for={
                {key, label} <- [
                  {"12w6w", "12 weeks back · 6 ahead"},
                  {"4w2w", "4 weeks back · 2 ahead"}
                ]
              }
              patch={ops_path(key, @region)}
              class="op-option"
              role="option"
              aria-selected={to_string(range_key(@range) == key)}
            >
              {label}
            </.link>
          </div>
          <div class="seg" role="group" aria-label="Region">
            <.link patch={ops_path(range_key(@range), nil)} class={@region == nil && "on"}>All regions</.link>
            <.link
              patch={ops_path(range_key(@range), :north)}
              class={@region == :north && "on"}
              id="ops-north"
            >North</.link>
            <.link
              patch={ops_path(range_key(@range), :midlands)}
              class={@region == :midlands && "on"}
              id="ops-midlands"
            >Midlands</.link>
          </div>
        </div>
      </div>

      <div style="display: grid; grid-template-columns: repeat(4, minmax(0, 1fr)); gap: 14px; height: 104px; flex: none;">
        <section
          :for={t <- @tiles}
          class="card op-tile in"
          style={"--i: #{t.i};"}
          aria-label={t.label}
          id={"tile-#{t.i}"}
        >
          <div class="eyebrow">{t.label}</div>
          <div style="display: flex; align-items: flex-end; gap: 10px;">
            <div style="flex: 1; min-width: 0;">
              <div class="h3">{t.value}</div>
              <div class="cap" style="margin-top: 2px; white-space: nowrap;">
                {t.sub}<span :if={t.late}> · <span class="err">{t.late}</span></span>
              </div>
            </div>
            <svg
              width="96"
              height="34"
              viewBox="0 0 96 34"
              role="img"
              aria-label={t.spark}
              style="flex: none; overflow: visible;"
            >
              <%= if t.cols do %>
                <line
                  x1="0"
                  y1="33.5"
                  x2="96"
                  y2="33.5"
                  style="stroke: var(--border-soft); stroke-width: 1;"
                >
                </line>
                <path
                  :for={c <- t.cols}
                  class="grow-y"
                  d={c.d}
                  style={"fill: var(--load-3); --i: #{c.i};"}
                >
                </path>
              <% else %>
                <polyline
                  :if={t.points != ""}
                  class="draw"
                  points={t.points}
                  fill="none"
                  style="stroke: var(--load-3); stroke-width: 2; stroke-linejoin: round; stroke-linecap: round; --len: 140; --i: 3;"
                >
                </polyline>
                <circle
                  :if={t.points != ""}
                  cx={t.last_x}
                  cy={t.last_y}
                  r="4"
                  style="fill: var(--accent-mark); stroke: var(--surface-1); stroke-width: 2;"
                >
                </circle>
              <% end %>
            </svg>
          </div>
        </section>
      </div>

      <div style="display: grid; grid-template-columns: minmax(0, 1.85fr) minmax(0, 1fr); gap: 14px; flex: 1; min-height: 0;">
        <section
          class="card in"
          style="--i: 5; display: flex; flex-direction: column; overflow: hidden;"
          aria-label="Crew utilisation by week"
          id="utilisation"
        >
          <div class="card-head" style="padding: 12px 18px;">
            <h2 class="h4">Crew utilisation by week</h2>
            <div style="margin-left: auto; display: flex; gap: 14px;">
              <span class="op-key"><span style="width: 10px; height: 10px; border-radius: 2px; background: var(--load-3);"></span>Booked</span>
              <span class="op-key"><span
                class="hatch-soft"
                style="width: 10px; height: 10px; border-radius: 2px; box-shadow: inset 0 0 0 1px var(--border-soft);"
              ></span>Waiting or not dated</span>
              <span class="op-key"><span style="width: 14px; height: 10px; border-radius: 2px; background: var(--accent-soft); box-shadow: inset 0 0 0 1px var(--accent-border);"></span>Target 75–85%</span>
            </div>
          </div>
          <div
            style="position: relative; flex: 1; margin: 0 18px; min-height: 0;"
            role="img"
            aria-label="Crew utilisation by week"
            id="util-plot"
            phx-hook=".PlotHeight"
          >
            <div
              class="op-abs"
              style={"left: 34px; top: 30px; width: #{@chart.plot_w}px; height: var(--plot-h, 420px);"}
            >
              <div
                class="op-abs fade"
                style={"left: 0; right: 0; top: #{pct_top(85)}; height: #{pct_h(85, 75)}; background: var(--accent-soft); box-shadow: inset 0 1px 0 var(--accent-border), inset 0 -1px 0 var(--accent-border);"}
              >
              </div>
              <div
                :for={
                  {v, colour} <- [
                    {100, "var(--border-strong)"},
                    {60, "var(--border-soft)"},
                    {0, "var(--border-strong)"}
                  ]
                }
                class="op-abs"
                style={"left: 0; right: 0; top: #{pct_top(v)}; height: 1px; background: #{colour};"}
              >
              </div>
              <div
                :if={@chart.sep1}
                class="op-abs"
                style={"left: #{@chart.sep1}px; top: -18px; bottom: -4px; width: 1px; background: var(--border-soft);"}
              >
              </div>
              <div
                :if={@chart.sep2}
                class="op-abs"
                style={"left: #{@chart.sep2}px; top: -18px; bottom: -4px; width: 1px; background: var(--border-soft);"}
              >
              </div>
              <div :for={c <- @chart.cols} class="op-col grow-y" title={c.tip} style={c.style}></div>
              <div
                :for={c <- @chart.softs}
                class="op-col hatch-soft grow-y"
                title={c.tip}
                style={c.style}
              >
              </div>
              <span :for={v <- @chart.vals} class="op-axis fade" style={v.style}>{v.text}</span>
              <span
                :for={z <- @chart.zones}
                class="op-axis eyebrow"
                style={"top: -20px; left: #{z.x}px; line-height: 14px; font-size: 11px;"}
                title={z.tip}
              >{z.text}</span>
              <span
                :for={x <- @chart.xl}
                class="op-axis"
                style={"left: #{x.x}px; top: calc(var(--plot-h, 420px) + 6px); width: #{@chart.slot_w}px; text-align: center; color: #{x.colour};"}
              >
                {x.d}<br />{x.m}
              </span>
              <span
                :for={{v, text} <- [{100, "overtime"}, {80, "target"}, {60, "60% idle"}]}
                class="op-axis"
                style={"left: #{@chart.plot_w + 8}px; top: calc(#{pct_top(v)} - 6px);"}
              >{text}</span>
            </div>
            <span
              :for={{v, text} <- [{0, "0%"}, {50, "50%"}, {100, "100%"}]}
              class="op-axis"
              style={"left: 0; top: calc(30px + #{pct_top(v)} - 6px); width: 28px; text-align: right;"}
            >{text}</span>
          </div>
          <div style="display: flex; align-items: baseline; gap: 16px; padding: 0 18px 14px 52px;">
            <span class="cap" id="low-week">{low_week(@view)}</span>
            <.link navigate={~p"/load/capacity"} class="home-link" style="margin-left: auto;">Fire door capacity</.link>
          </div>
        </section>

        <div style="display: flex; flex-direction: column; gap: 14px; min-height: 0;">
          <section
            class="card in"
            style="--i: 6; display: flex; flex-direction: column; overflow: hidden;"
            aria-label="Needs a decision this week"
            id="decisions"
          >
            <div class="card-head" style="padding: 12px 18px;">
              <h2 class="h4">Needs a decision this week</h2>
            </div>
            <div style="display: flex; flex-direction: column;">
              <div
                :for={d <- @decisions}
                style="display: flex; align-items: center; gap: 12px; padding: 11px 18px; border-bottom: 1px solid var(--border-faint);"
              >
                <div style="flex: 1; min-width: 0;">
                  <div class="strong">{d.title}</div>
                  <div class="cap" style="line-height: 1.4;">{d.detail}</div>
                </div>
                <.link navigate={d.to} class={d.class} style="flex: none;">{d.action}</.link>
              </div>
              <div
                style="display: flex; align-items: center; gap: 12px; padding: 11px 18px;"
                title={Enum.map_join(@risks, " · ", &"#{&1.ref} #{String.downcase(&1.title)}")}
                id="at-risk"
              >
                <span
                  class={["dot", @risks != [] && "dot-err", @risks == [] && "dot-muted"]}
                  style="align-self: flex-start; margin-top: 7px;"
                ></span>
                <div style="flex: 1; min-width: 0;">
                  <div class="strong">{Format.plural(length(@risks), "order", "orders")} at risk</div>
                  <div class="cap" style="line-height: 1.4;">{risk_kinds(@risks)}</div>
                </div>
                <.link navigate={~p"/load/region"} class="home-link" style="flex: none;">Region and risk</.link>
              </div>
            </div>
          </section>

          <section
            class="card in"
            style="--i: 7; display: flex; flex-direction: column; flex: 1; min-height: 0;"
            aria-label="Where the open orders stand"
            id="stages"
          >
            <div class="card-head" style="padding: 12px 18px;">
              <h2 class="h4">Where the {@open} open orders stand</h2>
            </div>
            <div style="padding: 6px 18px 8px; display: flex; flex-direction: column; justify-content: center; flex: 1;">
              <div :for={s <- @stages} class="op-stage" title={s.tip}>
                <div style="min-width: 0; line-height: 1.3;">
                  <div style={"color: #{if s.n > 0, do: "var(--text-primary)", else: "var(--text-tertiary)"};"}>
                    {s.name}
                  </div>
                  <div
                    class="cap"
                    style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis;"
                  >
                    {s.note}
                  </div>
                </div>
                <div style="display: flex; align-items: center; gap: 8px; min-width: 0;">
                  <div
                    class="grow-x"
                    style={"height: 14px; width: #{max(2, round(s.n * s.unit))}px; border-radius: 0 4px 4px 0; background: var(--load-3); flex: none; --i: #{s.i};"}
                  >
                  </div>
                  <span class="num" style="color: var(--text-primary);">{s.n}</span>
                </div>
              </div>
            </div>
          </section>
        </div>
      </div>
    </div>
    <script :type={Phoenix.LiveView.ColocatedHook} name=".PlotHeight">
      export default {
        mounted() { this.fit(); this.observer = new ResizeObserver(() => this.fit()); this.observer.observe(this.el) },
        updated() { this.fit() },
        destroyed() { this.observer && this.observer.disconnect() },
        fit() { this.el.style.setProperty("--plot-h", Math.min(420, Math.max(this.el.clientHeight - 30 - 46, 120)) + "px") }
      }
    </script>
    """
  end

  defp range_label(:short), do: "4 weeks back · 2 ahead"
  defp range_label(_long), do: "12 weeks back · 6 ahead"

  defp range_key(:short), do: "4w2w"
  defp range_key(_long), do: "12w6w"

  defp ops_path(range, nil), do: ~p"/operations?#{[range: range]}"
  defp ops_path(range, region), do: ~p"/operations?#{[range: range, region: region]}"

  # A share of the plot's height, as CSS, so the plot follows the card's height.
  defp pct_top(v), do: "calc(var(--plot-h, 420px) * #{Float.round(1 - v / @max, 4)})"
  defp pct_h(high, low), do: "calc(var(--plot-h, 420px) * #{Float.round((high - low) / @max, 4)})"
  defp pct_height(v), do: "calc(var(--plot-h, 420px) * #{Float.round(v / @max, 4)})"

  defp tiles(weeks) do
    answered = Enum.sum_by(weeks, & &1.answered)
    within = Enum.sum_by(weeks, & &1.answered_within)
    windows = Enum.sum_by(weeks, & &1.windows)
    installed = Enum.sum_by(weeks, & &1.installed_within)
    starts = Enum.sum_by(weeks, & &1.starts)
    ready = Enum.sum_by(weeks, & &1.kit_ready)
    visits = Enum.sum_by(weeks, & &1.site_not_ready)
    lost = Enum.sum_by(weeks, & &1.crew_days_lost)
    late = answered - within

    [
      line_tile(
        1,
        "Answered within 4 working hours",
        Record.share(within, answered),
        "#{within} of #{answered}",
        "No answers in this range",
        if(late > 0, do: "#{late} late"),
        Enum.map(weeks, &Record.share(&1.answered_within, &1.answered)),
        "Weekly share of windows answered within 4 working hours"
      ),
      line_tile(
        2,
        "Installed in the window",
        Record.share(installed, windows),
        "#{installed} of #{windows} windows",
        "No windows ended in this range",
        nil,
        Enum.map(weeks, &Record.share(&1.installed_within, &1.windows)),
        "Weekly share installed within the window"
      ),
      line_tile(
        3,
        "Kit ready by the start",
        Record.share(ready, starts),
        "#{ready} of #{starts} starts",
        "No starts in this range",
        nil,
        Enum.map(weeks, &Record.share(&1.kit_ready, &1.starts)),
        "Weekly share of starts with the kit ready"
      ),
      %{
        i: 4,
        label: "Site not ready",
        value: Format.plural(visits, "visit", "visits"),
        sub: "#{Format.plural(lost, "crew-day", "crew-days")} lost",
        late: nil,
        spark: "Crew-days lost to a site not ready, by week",
        cols: cols(Enum.map(weeks, & &1.crew_days_lost)),
        points: nil,
        last_x: 0,
        last_y: 0
      }
    ]
  end

  defp line_tile(i, label, share, sub, none, late, shares, spark) do
    {points, last_x, last_y} = spark(shares)

    %{
      i: i,
      label: label,
      value: if(share, do: Format.percent(share), else: "–"),
      sub: if(share, do: sub, else: none),
      late: late,
      spark: spark,
      cols: nil,
      points: points,
      last_x: last_x,
      last_y: last_y
    }
  end

  # The weekly shares from the first week that has one, a week without one held at the share
  # before it; no line where no week has one, since a share of nothing is no figure.
  defp spark(shares) do
    n = max(length(shares) - 1, 1)

    {held, _last} =
      shares
      |> Enum.with_index()
      |> Enum.drop_while(fn {share, _i} -> is_nil(share) end)
      |> Enum.map_reduce(nil, fn {share, i}, previous ->
        {{share || previous, i}, share || previous}
      end)

    pts =
      Enum.map(held, fn {v, i} ->
        {Float.round(i * (96 / n), 1), Float.round(30 - (min(max(v, 60), 100) - 60) / 40 * 26, 1)}
      end)

    {last_x, last_y} = List.last(pts) || {0, 30}
    {Enum.map_join(pts, " ", fn {x, y} -> "#{x},#{y}" end), last_x, last_y}
  end

  defp cols(values) do
    width = 96 / max(length(values), 1)

    for {v, i} <- Enum.with_index(values), v > 0 do
      x = Float.round(i * width + 1, 1)
      w = Float.round(width - 2, 1)
      h = v * 13
      y = 33 - h

      %{
        d:
          "M#{x},33 V#{y + 2} Q#{x},#{y} #{x + 2},#{y} H#{x + w - 2} Q#{x + w},#{y} #{x + w},#{y + 2} V33 Z",
        i: i + 4
      }
    end
  end

  # The utilisation chart: a slot a week, the past in the lighter tone, now and ahead in the
  # darker, what is waiting hatched on top; the zones named above.
  defp chart(view) do
    weeks = view.utilisation
    n = max(length(weeks), 1)
    slot = @plot_w / n
    now = Enum.find_index(weeks, &(&1.week_of == view.this_week)) || view.back

    marks = weeks |> Enum.with_index() |> Enum.map(&marks(&1, now, slot))
    cols = Enum.flat_map(marks, & &1.col)
    softs = Enum.flat_map(marks, & &1.soft)
    vals = Enum.flat_map(marks, & &1.val)

    %{
      plot_w: @plot_w,
      slot_w: Float.round(slot, 1),
      sep1: round(now * slot),
      sep2: round((now + 1) * slot),
      cols: cols,
      softs: softs,
      vals: vals,
      zones: [
        %{x: 2, text: "Last #{view.back} weeks", tip: ""},
        %{x: round(now * slot) + 4, text: "Now", tip: ""},
        %{x: round((now + 1) * slot) + 4, text: "Firm", tip: ""},
        %{x: round((now + 3) * slot) + 4, text: "Forecast", tip: ""}
      ],
      xl: x_labels(weeks, slot, now)
    }
  end

  # One week's column, its hatched top and its value label.
  defp marks({w, i}, now, slot) do
    booked = round((w.booked_share || 0) * 100)
    soft = round((w.soft_share || 0) * 100)
    x = Float.round(i * slot + (slot - @bw) / 2, 1)
    tone = if i < now, do: "var(--load-2)", else: "var(--load-3)"
    name = "w/c #{Format.day_month(w.week_of)}"
    waiting = if soft > 0, do: ", #{soft}% waiting", else: ""
    radius = if soft > 0, do: "0", else: "4px 4px 0 0"
    gap = if booked > 0, do: 2, else: 0

    %{
      col:
        for _col <- [booked], booked > 0 do
          %{
            tip: "#{name}: #{booked}% booked#{waiting}",
            style:
              "left: #{x}px; width: #{@bw}px; height: #{pct_height(booked)}; background: #{tone}; border-radius: #{radius}; --i: #{i};"
          }
        end,
      soft:
        for _col <- [soft], soft > 0 do
          %{
            tip: "#{name}: #{booked}% booked, #{soft}% waiting or not dated",
            style:
              "left: #{x}px; width: #{@bw}px; bottom: calc(#{pct_height(booked)} + #{gap}px); height: #{pct_height(soft)}; border-radius: 4px 4px 0 0; box-shadow: inset 0 0 0 1px var(--border-soft); --i: #{i + 2};"
          }
        end,
      val: value_label(w, i, now, booked, soft, slot)
    }
  end

  defp value_label(w, i, now, booked, soft, slot) when i >= now - 1 do
    text =
      cond do
        w.roster_hours == 0 and i > now -> "off"
        soft > 0 -> "#{booked}+#{soft}"
        true -> "#{booked}"
      end

    strong = i == now or (i in (now + 1)..(now + 2) and booked < 60)
    cx = i * slot + slot / 2

    [
      %{
        text: text,
        style:
          "left: #{round(cx - 30)}px; width: 60px; text-align: center; top: calc(#{pct_top(booked + soft)} - 15px); color: #{if strong, do: "var(--text-primary)", else: "var(--text-secondary)"}; --i: 14;"
      }
    ]
  end

  defp value_label(_w, _i, _now, _booked, _soft, _slot), do: []

  defp x_labels(weeks, slot, now) do
    weeks
    |> Enum.with_index()
    |> Enum.map(fn {w, i} ->
      previous = if i > 0, do: Enum.at(weeks, i - 1).week_of
      new_month = previous == nil or previous.month != w.week_of.month

      %{
        x: Float.round(i * slot, 1),
        d: w.week_of.day,
        m: if(new_month, do: Format.month(w.week_of), else: ""),
        colour: if(i == now, do: "var(--text-primary)", else: "var(--text-tertiary)")
      }
    end)
  end

  # The firm week that runs lowest, under 60%, and why: who has nothing booked, who cannot be.
  defp low_week(view) do
    view.utilisation
    |> Enum.filter(&(Date.compare(&1.week_of, view.this_week) == :gt))
    |> Enum.take(2)
    |> Enum.min_by(&(&1.booked_share || 1), fn -> nil end)
    |> low_week_text(view.load)
  end

  defp low_week_text(%{booked_share: share} = week, load) when is_number(share) and share < 0.6 do
    idle = whole_week(load, week.week_of, :free)
    barred = whole_week(load, week.week_of, :unbookable)

    reasons =
      [
        idle_reason(idle),
        barred != [] && "#{Format.and_list(barred)} cannot be booked"
      ]
      |> Enum.filter(& &1)
      |> Enum.join(" and ")

    ending = if reasons == "", do: ".", else: ": #{reasons}."
    "w/c #{Format.day_month(week.week_of)}, #{round(share * 100)}%#{ending}"
  end

  defp low_week_text(_week, _load), do: "Every firm week is booked over 60%."

  # One installer alone with nothing booked has nobody to pair with.
  defp idle_reason([]), do: nil
  defp idle_reason([one]), do: "#{one} has no fire door partner"
  defp idle_reason(idle), do: "#{Format.and_list(idle)} have nothing booked"

  # The installers whose every weekday of the week of `monday` is in `state`, by first name.
  defp whole_week(load, monday, state) do
    for row <- load,
        days = Enum.filter(row.days, &(Date.diff(&1.day, monday) in 0..4)),
        days != [],
        Enum.all?(days, &(&1.state == state)),
        do: Format.first_name(row.name)
  end

  defp decisions(view) do
    renew = renewal_decision(view)
    offer = offer_decision(view)
    Enum.filter([renew, offer], & &1)
  end

  defp renewal_decision(view) do
    with %{} = week <- Enum.find(view.capacity, &(&1.capacity_if_renewed > &1.capacity)),
         {installer, q} <- expiring(view) do
      %{
        title: "Renew #{installer.name}’s #{Orders.trade([q.code])} certificate",
        detail:
          "Expires #{Format.day(q.valid_until)}. Renewed: #{week.capacity_if_renewed} #{Orders.trade([q.code])} crew-days a week, not #{week.capacity}.",
        action: "Record renewal",
        to: ~p"/load/capacity",
        class: "btn btn-primary btn-sm"
      }
    else
      _none -> nil
    end
  end

  defp expiring(view) do
    view.roster
    |> Enum.flat_map(fn i ->
      for q <- i.qualifications,
          q.code == :fire_door_installer,
          Date.diff(q.valid_until, view.today) in 0..56,
          do: {i, q}
    end)
    |> Enum.min_by(fn {_i, q} -> q.valid_until end, Date, fn -> nil end)
  end

  defp offer_decision(view) do
    case Enum.find(view.capacity, &(&1.held == 0 and &1.soft == 0 and &1.capacity > 0)) do
      nil ->
        nil

      week ->
        %{
          title: "Offer w/c #{Format.day_month(week.week_of)} to Sales",
          detail: "Nothing booked yet: #{week.capacity} fire door crew-days free.",
          action: "See the load",
          to: ~p"/load/capacity",
          class: "btn btn-secondary btn-sm"
        }
    end
  end

  defp risk_kinds([]), do: "Nothing late, tight or uncrewed in the next four weeks."

  defp risk_kinds(risks) do
    risks
    |> Enum.map(fn r ->
      case r.title do
        "Kit late" -> "a late kit"
        "Kit tight" -> "a tight kit"
        "Window too tight" -> "a tight window"
        "No crew" -> "no crew"
        _certificate -> "a certificate"
      end
    end)
    |> Format.and_list()
    |> String.capitalize()
    |> Kernel.<>(".")
  end

  defp stages(view) do
    open = Enum.filter(view.board, &(&1.stage != :installed))
    by = Enum.group_by(open, & &1.stage)
    count = &length(Map.get(by, &1, []))

    kitting = Map.get(by, :kitting, [])
    scheduled = Map.get(by, :scheduled, [])
    late = Enum.count(scheduled, &late?/1)
    tight = Enum.count(scheduled, &tight?/1)
    received = Map.get(by, :received, [])
    to_answer = Enum.count(received, &(&1.status == :received))
    proposed = Enum.count(received, &(&1.status == :window_proposed))

    [
      {:received, "Received",
       note([to_answer > 0 && "#{to_answer} to answer", proposed > 0 && "#{proposed} proposed"])},
      {:window_confirmed, "Window confirmed", refs(Map.get(by, :window_confirmed, []))},
      {:kitting, "Kitting", no_crew(kitting)},
      {:kitted, "Kitted", refs(Map.get(by, :kitted, []))},
      {:scheduled, "Scheduled",
       note([late > 0 && "#{late} kit late", tight > 0 && "#{tight} tight"])},
      {:on_site, "On site", refs(Map.get(by, :on_site, []))}
    ]
    |> Enum.with_index()
    |> Enum.map(fn {{stage, name, note}, i} ->
      n = count.(stage)

      %{
        name: name,
        n: n,
        note: note,
        i: i + 6,
        unit: unit(by),
        tip:
          "#{name}: #{Format.plural(n, "order", "orders")}#{if stage == :scheduled, do: ", kitted and crewed", else: ""}"
      }
    end)
  end

  # 20 px an order, narrower when the busiest stage would run past 180 px.
  defp unit(by) do
    most = by |> Map.values() |> Enum.map(&length/1) |> Enum.max(fn -> 0 end)
    if most * 20 > 180, do: 180 / most, else: 20
  end

  # The orders kitting with a confirmed window and no crew yet.
  defp no_crew(orders) do
    case Enum.filter(orders, &(&1.confirmed_from && not &1.crew_assigned)) do
      [] -> ""
      waiting -> "#{Enum.map_join(waiting, ", ", & &1.order_reference)} · no crew"
    end
  end

  defp note(parts), do: parts |> Enum.filter(& &1) |> Enum.join(" · ")

  defp refs(orders) when length(orders) in 1..2,
    do: Enum.map_join(orders, ", ", & &1.order_reference)

  defp refs(_orders), do: ""

  defp late?(%{
         kit_ready_by: %Date{} = ready,
         confirmed_from: %Date{} = start,
         kit_status: status
       })
       when status != :ready,
       do: Kits.spare_days(ready, start) < 0

  defp late?(_order), do: false

  defp tight?(%{
         kit_ready_by: %Date{} = ready,
         confirmed_from: %Date{} = start,
         kit_status: status
       })
       when status != :ready,
       do: Kits.spare_days(ready, start) in 0..1

  defp tight?(_order), do: false
end
