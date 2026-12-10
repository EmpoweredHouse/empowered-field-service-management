defmodule FieldServiceWeb.LoadComponents do
  @moduledoc """
  Crew load by installer as the design draws it: a row per installer, a cell per weekday shaded
  by the hours booked of 8 (a held day outlined, an unavailable day hatched, a day nobody can book
  them hatched coral, a bank holiday narrow), the firm two weeks marked, each one's firm share;
  the weeks moved two at a step by `?from=`, the firm two weeks staying today's;
  under them the fire door pairs nobody has booked and the work nobody is on yet. A cell opens its
  day in a popover beside it.
  """
  use FieldServiceWeb, :html

  alias FieldServiceWeb.{FieldComponents, Format, Orders, Sites}

  @name 136
  @day 20
  @holiday 9
  @gap 6
  @pct 60
  @col_gap 2
  @pad_x 16
  @row 56
  @rows_top 14 + 30 + 4 + 26
  @step 14

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :selected, :any, default: nil

  def by_installer(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <FieldComponents.failed>The crews' load could not be read just now.</FieldComponents.failed>
    </div>
    """
  end

  def by_installer(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def by_installer(%{view: %{rows: []}} = assigns) do
    ~H"""
    <div class="content">
      <.load_head
        view={:by_installer}
        title="Who is booked, and who is free"
        sub="Hours booked per installer per working day, of 8. The next two weeks are firm."
        weeks={weeks_nav(@view)}
      />
      <p class="cap" id="no-installers">No installers yet: register them first.</p>
    </div>
    """
  end

  def by_installer(assigns) do
    days = assigns.view.rows |> hd() |> Map.get(:days) |> Enum.map(& &1.day)
    tracks = tracks(days)

    assigns =
      assign(assigns,
        days: days,
        cols: Enum.map_join(tracks, " ", &"#{&1}px"),
        pct_col: "#{length(tracks)} / #{length(tracks) + 1}",
        tracks: tracks,
        weeks: Enum.chunk_every(days, 5)
      )

    ~H"""
    <div class="content" style="gap: 16px; padding-top: 22px;">
      <.load_head
        view={:by_installer}
        title="Who is booked, and who is free"
        sub="Hours booked per installer per working day, of 8. The next two weeks are firm."
        weeks={weeks_nav(@view)}
      />

      <section
        class="card in"
        style="--i: 1; position: relative; padding: 14px 16px 12px; flex: 1; min-height: 0; display: flex; flex-direction: column;"
        aria-label="Hours booked per installer per day"
        phx-window-keydown="close"
        phx-key="Escape"
        id="heatmap"
      >
        <div
          class="hm-grid"
          style={"grid-template-columns: #{@cols}; height: 30px; align-items: end;"}
        >
          <div class="eyebrow" style="grid-column: 1 / 2; padding-bottom: 6px;">Installer</div>
          <div
            :for={{[monday | _], k} <- Enum.with_index(@weeks)}
            style={"grid-column: #{2 + k * 6} / #{7 + k * 6}; display: flex; flex-direction: column; gap: 5px; min-width: 0;"}
            title={week_title(monday, @view)}
          >
            <span
              class="num"
              style={"font-size: 10px; white-space: nowrap; color: #{if firm_week?(monday, @view), do: "var(--text-primary)", else: "var(--text-secondary)"};"}
            >w/c {Format.day_month(monday)}</span>
            <div style={"height: #{if firm_week?(monday, @view), do: 2, else: 1}px; background: #{if firm_week?(monday, @view), do: "var(--text-primary)", else: "var(--border-strong)"}; border-radius: 1px;"}>
            </div>
          </div>
          <div
            class="eyebrow"
            style={"grid-column: #{@pct_col}; text-align: right; padding-bottom: 6px;"}
            title="Share of the next two weeks' working hours that is booked. Lime: in the 75–85% band. Grey: under 60%."
          >
            Firm %
          </div>
        </div>
        <div class="hm-grid" style={"grid-template-columns: #{@cols}; height: 26px; margin-top: 4px;"}>
          <div></div>
          <div
            :for={{day, i} <- Enum.with_index(@days)}
            class="hm-tick"
            style={"grid-column: #{col(i)} / #{col(i) + 1};"}
          >
            <div>{if holiday?(day), do: "", else: Format.weekday_letter(day)}</div>
            <div style="color: var(--text-secondary);">{if holiday?(day), do: "", else: day.day}</div>
          </div>
          <div></div>
        </div>

        <div
          :for={{row, r} <- Enum.with_index(@view.rows)}
          class="hm-grid hm-row"
          style={"grid-template-columns: #{@cols};"}
          id={"load-#{row.installer_id}"}
        >
          <div style="display: flex; flex-direction: column; gap: 2px; min-width: 0; overflow: hidden;">
            <span class="hm-name">{row.name}</span>
            <span
              class="eyebrow"
              style={"line-height: 1.2; white-space: nowrap; color: #{if ending(row, @view), do: "var(--error-ink)", else: "var(--text-tertiary)"};"}
            >{meta(row, @view)}</span>
          </div>
          <%= for {day, i} <- Enum.with_index(row.days) do %>
            <button
              type="button"
              class={cell_class(day, @selected == {row.installer_id, Date.to_iso8601(day.day)})}
              style={"grid-column: #{col(i)} / #{col(i) + 1}; --c: #{i}; --r: #{r};"}
              title={cell_tip(row, day)}
              aria-label={cell_tip(row, day)}
              aria-expanded={to_string(@selected == {row.installer_id, Date.to_iso8601(day.day)})}
              phx-click={if day.state != :bank_holiday, do: "select"}
              phx-value-installer={row.installer_id}
              phx-value-day={Date.to_iso8601(day.day)}
              id={"cell-#{row.installer_id}-#{day.day}"}
            ></button>
            <div
              :if={rem(i, 5) == 4 and i < length(row.days) - 1}
              class={gap_class(row, @view, div(i, 5))}
              style={"grid-column: #{col(i) + 1} / #{col(i) + 2};"}
            >
            </div>
          <% end %>
          <div class="hm-pct" style={"grid-column: #{@pct_col};"}>
            <span class="dot" style={"background: #{firm_dot(firm(row, @view))};"}></span>{Format.percent(
              firm(row, @view)
            )}
          </div>
        </div>

        <div
          class="hm-grid hm-demand"
          style={"grid-template-columns: #{@cols}; border-top: 1px solid var(--border-soft); margin-top: 2px;"}
          id="pairs-row"
        >
          <div
            class="hm-dlabel"
            title="Fire door pairs with no booking that day. Capacity also takes off orders waiting for a crew and won work not yet dated, so its free count is lower."
          >
            FD pairs not booked
          </div>
          <div
            :for={{day, i} <- Enum.with_index(@days)}
            class="num"
            style={"grid-column: #{col(i)} / #{col(i) + 1}; text-align: center; font-size: 10px; color: #{if Map.get(@view.pairs, day) == 0, do: "var(--text-muted)", else: "var(--text-primary)"};"}
          >
            {if holiday?(day), do: "", else: Map.get(@view.pairs, day, "")}
          </div>
        </div>
        <div class="hm-grid hm-demand" style={"grid-template-columns: #{@cols};"} id="no-crew-row">
          <div class="hm-dlabel" style="grid-row: 1;">Confirmed, no crew</div>
          <div
            :for={order <- @view.no_crew}
            :if={span(@days, order.confirmed_from, order.confirmed_to)}
            class="hm-span hm-span-risk grow-x"
            style={"grid-column: #{span(@days, order.confirmed_from, order.confirmed_to)}; grid-row: 1; --i: 12;"}
            title={"#{order.order_reference} #{Sites.short(order.site_address)}: window #{Format.short_range(order.confirmed_from, order.confirmed_to)}, #{Orders.crew_hours(order.install_minutes)} crew hours, no crew booked"}
          >
            {short_ref(order)}
          </div>
        </div>
        <div class="hm-grid hm-demand" style={"grid-template-columns: #{@cols};"} id="undated-row">
          <div class="hm-dlabel" style="grid-row: 1;">Accepted, not dated</div>
          <div
            :for={order <- @view.undated}
            :if={span(@days, elem(order.window, 0), elem(order.window, 1))}
            class="hm-span hm-span-soft grow-x"
            style={"grid-column: #{span(@days, elem(order.window, 0), elem(order.window, 1))}; grid-row: 1; --i: 15;"}
            title={undated_tip(order)}
          >
            {short_ref(order)} · {Orders.crew_hours(order.install_minutes)} h
          </div>
        </div>

        <div
          style="display: flex; align-items: center; gap: 14px; margin-top: auto; padding-top: 10px; border-top: 1px solid var(--border-faint);"
          class="t2"
        >
          <span class="eyebrow">Hours of 8</span>
          <span class="hm-leg"><span class="hm-sw hm-l1"></span>≤ 3</span>
          <span class="hm-leg"><span class="hm-sw hm-l2"></span>3½–6</span>
          <span class="hm-leg"><span class="hm-sw hm-l3"></span>6½–8</span>
          <span class="hm-leg"><span class="hm-sw hm-l4"></span>over 8</span>
          <span style="width: 1px; height: 14px; background: var(--border-soft);"></span>
          <span
            class="hm-leg"
            title="Inside a confirmed window, but the work is done by the day before: slack the crew keeps in case of a slip."
          >
            <span class="hm-sw hm-held"></span>held, no work
          </span>
          <span class="hm-leg"><span class="hm-sw hm-u"></span>unavailable</span>
          <span class="hm-leg"><span class="hm-sw hm-x"></span>cannot be booked</span>
          <span class="hm-leg"><span class="hm-sw hm-b"></span>bank holiday</span>
          <span
            class="hm-leg t3"
            style="margin-left: auto;"
            title="Firm %: lime in the 75–85% band, grey under 60%."
          ><span class="dot"></span>75–85%</span>
          <.link patch={~p"/load/capacity"} class="home-link">Renewals</.link>
        </div>

        <.day_pop :if={@selected} selected={@selected} view={@view} tracks={@tracks} />
      </section>
    </div>
    """
  end

  attr :view, :atom, required: true
  attr :title, :string, required: true
  attr :sub, :string, required: true

  attr :weeks, :map,
    default: nil,
    doc: "the weeks' way back and on, for `FieldComponents.weeks/1`"

  @doc "The crew load's head: its title and the segment between its three views."
  def load_head(assigns) do
    ~H"""
    <div class="head in" style="--i: 0;">
      <div style="display: flex; flex-direction: column; gap: 6px;">
        <h1 class="title">{@title}</h1>
        <p class="sub">{@sub}</p>
      </div>
      <div class="head-right" style="gap: 16px;">
        <FieldComponents.weeks :if={@weeks} {@weeks} />
        <nav class="seg" aria-label="Crew load views">
          <.link patch={~p"/load"} class={@view == :by_installer && "on"}>By installer</.link>
          <.link patch={~p"/load/capacity"} class={@view == :capacity && "on"}>Capacity</.link>
          <.link patch={~p"/load/region"} class={@view == :region && "on"}>Region and risk</.link>
        </nav>
      </div>
    </div>
    """
  end

  attr :selected, :any, required: true
  attr :view, :map, required: true
  attr :tracks, :list, required: true

  defp day_pop(assigns) do
    {id, iso} = assigns.selected
    r = Enum.find_index(assigns.view.rows, &(&1.installer_id == id))
    row = Enum.at(assigns.view.rows, r)
    i = Enum.find_index(row.days, &(Date.to_iso8601(&1.day) == iso))
    day = Enum.at(row.days, i)
    x = col_x(assigns.tracks, col(i))
    right? = x + @day + 300 + 12 < 1100
    top = @rows_top + r * @row

    assigns =
      assign(assigns,
        row: row,
        day: day,
        kind: kind(day),
        x: if(right?, do: x + @day + 10, else: x - 310),
        y: if(r < 5, do: top - 4, else: top + @row - 172)
      )

    ~H"""
    <div
      class="pop pop-in"
      role="dialog"
      aria-live="polite"
      aria-label={"#{@row.name}, #{Format.day(@day.day)}"}
      style={"left: #{@x}px; top: #{@y}px; width: 300px;"}
      id="day-pop"
    >
      <div style="display: flex; align-items: center; gap: 8px;">
        <span class="eyebrow">{Format.day(@day.day)}</span>
        <span :if={@kind in ["Overtime", "Cannot be booked"]} class="badge badge-error">{@kind}</span>
        <span
          :if={@kind not in ["Overtime", "Cannot be booked"]}
          class="eyebrow"
          style="color: var(--text-secondary);"
        >· {@kind}</span>
        <button type="button" class="hm-x-btn" phx-click="close" aria-label="Close the day">
          <svg
            width="14"
            height="14"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            stroke-width="1.8"
            aria-hidden="true"
          ><path d="M18 6 6 18"></path><path d="m6 6 12 12"></path></svg>
        </button>
      </div>
      <div style="display: flex; align-items: baseline; gap: 8px; margin-top: 4px;">
        <h2 class="h4">{@row.name}</h2><span class="num t2">{pop_hours(@day)}</span>
      </div>
      <div class="t2" style="margin-top: 2px;">{pop_job(@row, @day, @view)}</div>
      <p :if={pop_note(@row, @day, @view) != ""} class="t2" style="margin-top: 8px; line-height: 1.5;">
        {pop_note(@row, @day, @view)}
      </p>
    </div>
    """
  end

  # The grid's tracks: the name, then each week's five days (a bank holiday narrow) and a gap,
  # then the firm share.
  defp tracks(days) do
    weeks = Enum.chunk_every(days, 5)
    last = length(weeks) - 1

    widths =
      weeks
      |> Enum.with_index()
      |> Enum.flat_map(fn {week, k} ->
        Enum.map(week, &if(holiday?(&1), do: @holiday, else: @day)) ++
          if(k < last, do: [@gap], else: [])
      end)

    [@name] ++ widths ++ [@pct]
  end

  defp col(i), do: 2 + div(i, 5) * 6 + rem(i, 5)

  defp col_x(tracks, c),
    do: @pad_x + (tracks |> Enum.take(c - 1) |> Enum.sum()) + (c - 1) * @col_gap

  defp holiday?(day), do: FieldService.WorkingDays.bank_holiday?(day)

  defp span(days, from, to) do
    first = Enum.find_index(days, &(Date.compare(&1, from) != :lt))

    last =
      days
      |> Enum.with_index()
      |> Enum.filter(fn {d, _i} -> Date.compare(d, to) != :gt end)
      |> List.last()

    case {first, last} do
      {nil, _} -> nil
      {_, nil} -> nil
      {a, {_d, b}} when b >= a -> "#{col(a)} / #{col(b) + 1}"
      _other -> nil
    end
  end

  defp short_ref(order), do: String.replace_prefix(order.order_reference || "", "KO-", "")

  defp undated_tip(%{window: {from, to, kind}} = order) do
    what = %{proposed: "proposed", estimate: "earliest window", requested: "asked for"}[kind]

    "#{order.order_reference} #{Sites.short(order.site_address)}: #{Orders.trade(order.required_qualifications)}, #{Orders.crew_hours(order.install_minutes)} crew hours, #{what} #{Format.short_range(from, to)}"
  end

  defp cell_class(day, selected?) do
    state =
      case day.state do
        :bank_holiday -> "hm-b"
        :unavailable -> "hm-u"
        :unbookable -> "hm-x"
        :held -> "hm-held"
        :free -> "hm-free"
        :booked -> level(day.hours)
      end

    ["hm-cell cell-in", state, selected? && "hm-sel"]
  end

  defp level(hours) when hours <= 3, do: "hm-l1"
  defp level(hours) when hours <= 6, do: "hm-l2"
  defp level(hours) when hours <= 8, do: "hm-l3"
  defp level(_hours), do: "hm-l4"

  defp cell_tip(row, day) do
    what =
      case day.state do
        :bank_holiday -> "bank holiday"
        :unavailable -> "unavailable"
        :unbookable -> "cannot be booked"
        :held -> "held by #{day.order_reference}, no work planned"
        :free -> "free"
        :booked -> "#{Format.hours(day.hours)} h · #{day.order_reference}"
      end

    "#{row.name} · #{Format.day(day.day)} · #{what}"
  end

  defp kind(%{state: :bank_holiday}), do: "Bank holiday"
  defp kind(%{state: :unavailable}), do: "Unavailable"
  defp kind(%{state: :unbookable}), do: "Cannot be booked"
  defp kind(%{state: :held}), do: "Held"
  defp kind(%{state: :free}), do: "Free"
  defp kind(%{state: :booked, hours: hours}) when hours > 8, do: "Overtime"
  defp kind(_day), do: "Booked"

  defp pop_hours(%{state: state}) when state in [:bank_holiday, :unavailable], do: ""
  defp pop_hours(%{state: :unbookable}), do: "0 h"
  defp pop_hours(day), do: "#{Format.hours(day.hours)} h of 8"

  defp pop_job(row, %{order_id: order_id} = _day, view) when is_binary(order_id) do
    order = Map.get(view.board, order_id)

    partner =
      order &&
        order.crew |> Enum.reject(&(&1.installer_id == row.installer_id)) |> Enum.map(& &1.name)

    with_partner = if partner in [nil, []], do: "", else: " · with #{Format.and_list(partner)}"
    site = if order, do: " · #{Sites.long(order)}", else: ""
    "#{Map.get(order || %{}, :order_reference, "")}#{site}#{with_partner}"
  end

  defp pop_job(row, _day, view), do: meta(row, view)

  defp pop_note(_row, %{state: :bank_holiday}, _view),
    do: "No crew works on a bank holiday in England."

  defp pop_note(_row, %{state: :unavailable}, _view),
    do: "Workforce records the days, never the reason."

  defp pop_note(row, %{state: :unbookable}, _view) do
    case Enum.max_by(row.qualifications, & &1.valid_until, Date, fn -> nil end) do
      nil ->
        "Holds no qualification: record one and these days are free."

      q ->
        "#{Format.first_name(row.name)}'s #{Orders.trade([q.code])} certificate ended on #{Format.day_month(q.valid_until)}. Record the renewal and these days are free again."
    end
  end

  defp pop_note(_row, %{state: :held}, _view),
    do:
      "Inside the window but the work is done by the day before: slack the crew keeps in case of a slip."

  defp pop_note(row, %{state: :booked, hours: hours} = day, view) when hours > 8 do
    case Map.get(view.board, day.order_id) do
      nil ->
        ""

      order ->
        days =
          length(FieldService.WorkingDays.between(order.confirmed_from, order.confirmed_to))

        "#{Orders.crew_hours(order.install_minutes)} crew hours squeezed into a #{days}-day window, so #{Format.hours(hours)}-hour days for #{Format.first_name(row.name)}.#{extra_day(order, days, view)}"
    end
  end

  defp pop_note(_row, %{state: :booked} = day, view) do
    order = Map.get(view.board, day.order_id)

    if order && order.kit_ready_by && order.kit_status != :ready &&
         Date.compare(order.kit_ready_by, order.confirmed_from) == :gt,
       do:
         "The kit is ready #{Format.day(order.kit_ready_by)}, after the window opens. Chase the supplier or move the start.",
       else: ""
  end

  defp pop_note(_row, _day, _view), do: ""

  # The working day after the window, when the whole crew is free on it: the day to ask for.
  defp extra_day(order, days, view) do
    next = FieldService.WorkingDays.next(Date.add(order.confirmed_to, 1))
    crew = Enum.map(order.crew, & &1.installer_id)
    rows = Enum.filter(view.rows, &(&1.installer_id in crew))

    free? =
      rows != [] and
        Enum.all?(rows, fn row -> Enum.any?(row.days, &(&1.day == next and &1.state == :free)) end)

    if free?,
      do:
        " #{Format.day(next)} is free for #{rows |> Enum.map(&Format.first_name(&1.name)) |> Format.and_list()}: ask #{Format.company(order.customer_name)} for a #{ordinal(days + 1)} day.",
      else: ""
  end

  defp ordinal(n) when rem(n, 100) in 11..13, do: "#{n}th"
  defp ordinal(n) when rem(n, 10) == 1, do: "#{n}st"
  defp ordinal(n) when rem(n, 10) == 2, do: "#{n}nd"
  defp ordinal(n) when rem(n, 10) == 3, do: "#{n}rd"
  defp ordinal(n), do: "#{n}th"

  defp meta(row, view) do
    case ending(row, view) do
      nil -> Enum.map_join(row.qualifications, " ", &Orders.qualification_code(&1.code))
      q -> "#{Orders.qualification_code(q.code)} ends #{Format.day_month(q.valid_until)}"
    end
  end

  # A qualification that ends within the eight weeks: the one the row warns of.
  defp ending(row, view) do
    Enum.find(
      row.qualifications,
      &(Date.compare(&1.valid_until, view.from) != :lt and
          Date.compare(&1.valid_until, view.to) != :gt)
    )
  end

  defp gap_class(row, view, week) do
    ending = ending(row, view)
    week_end = Date.add(view.from, week * 7 + 4)

    cond do
      ending && Date.diff(week_end, ending.valid_until) in 0..4 -> "hm-gap-exp"
      Date.add(view.from, week * 7) == Date.add(view.firm_from, 7) -> "hm-gap-firm"
      true -> "hm-gap"
    end
  end

  defp firm_week?(monday, view), do: Date.diff(monday, view.firm_from) in [0, 7]

  defp week_title(monday, view) do
    cond do
      firm_week?(monday, view) -> "Firm: confirmed windows and their crews"
      Date.compare(monday, view.firm_from) == :lt -> "Booked: this week and the weeks before"
      true -> "Forecast: booked so far, more will come"
    end
  end

  # The weeks two at a step from the Monday shown, and back to the first Monday.
  defp weeks_nav(view) do
    moved =
      &if(&1 == view.firm_from, do: ~p"/load", else: ~p"/load?#{[from: to_string(&1)]}")

    %{
      back: moved.(Date.add(view.from, -@step)),
      today: ~p"/load",
      forward: moved.(Date.add(view.from, @step)),
      at_today: view.from == view.firm_from
    }
  end

  # The share of the firm two weeks' hours booked: of 8 a working day not off.
  defp firm(row, view) do
    firm = Map.get(view.firm, row.installer_id, [])
    available = Enum.count(firm, &(&1.state not in [:bank_holiday, :unavailable]))
    booked = firm |> Enum.map(& &1.hours) |> Enum.sum()
    if available == 0, do: nil, else: booked * 100 / (available * 8)
  end

  defp firm_dot(nil), do: "var(--text-muted)"
  defp firm_dot(share) when share >= 75 and share <= 85, do: "var(--accent-mark)"
  defp firm_dot(share) when share < 60, do: "var(--text-muted)"
  defp firm_dot(_share), do: "var(--load-2)"
end
