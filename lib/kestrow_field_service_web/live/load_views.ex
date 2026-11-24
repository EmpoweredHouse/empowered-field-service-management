defmodule KestrowFieldServiceWeb.LoadViews do
  @moduledoc """
  Crew load's capacity and region views as the design draws them. Capacity: eight weeks of
  crew-days by kind of job, confirmed and soft inside capacity, the line capacity would reach
  with the renewals, and beside it the week's decision, the renewals and who holds what. Region
  and risk: the next ten working days on a schematic map of homes and sites, the drives and
  nights, the check-calls before each start, and the work at risk, soonest first.
  """
  use KestrowFieldServiceWeb, :html

  alias KestrowFieldService.{Kits, WorkingDays}
  alias KestrowFieldService.Geography
  alias KestrowFieldServiceWeb.{Format, Icons, Kfs, LoadComponents, Orders, Sites}

  @max 17

  @doc "The capacity view's time: the Monday it is for, and today."
  @spec capacity_when(map()) :: String.t()
  def capacity_when(view),
    do: "#{Format.day(view.from)} view · today #{Format.day_year(view.today)}"

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :set, :atom, required: true
  attr :renewing, :string, default: nil
  attr :refusal, :string, default: nil

  def capacity(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <Kfs.failed>The capacity could not be read just now.</Kfs.failed>
    </div>
    """
  end

  def capacity(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def capacity(assigns) do
    view = assigns.view
    weeks = Enum.with_index(view.weeks)
    fire = fire_door(view)
    fire_drop = drop(fire)
    drop = if view.set == :fd, do: fire_drop, else: nil

    assigns =
      assign(assigns,
        weeks: weeks,
        drop: drop,
        holders: holders(view),
        decision: decision(fire, fire_drop),
        renewals: renewals(view),
        ticks: for(v <- [0, 5, 10, 15], do: %{v: v, y: pct(v)})
      )

    ~H"""
    <div class="content" style="gap: 16px; padding-top: 22px;">
      <LoadComponents.load_head
        view={:capacity}
        title="Capacity against demand, by qualification"
        sub="A crew is a pair, and both must hold what the job needs: capacity is pairs × working days."
      />

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: minmax(0, 1fr) 400px; gap: 16px;">
        <section
          class="card in"
          style="--i: 1; display: flex; flex-direction: column; padding: 14px 20px 14px;"
          aria-label={
            if @set == :fd,
              do: "Fire door capacity against demand",
              else: "Security capacity against demand"
          }
          id="capacity"
        >
          <div style="display: flex; align-items: center; gap: 14px;">
            <div class="seg" role="tablist" aria-label="Kind of job">
              <.link
                patch={~p"/load/capacity"}
                role="tab"
                class={@set == :fd && "on"}
                aria-selected={to_string(@set == :fd)}
                id="set-fd"
              >Fire door</.link>
              <.link
                patch={~p"/load/capacity?set=security"}
                role="tab"
                class={@set == :security && "on"}
                aria-selected={to_string(@set == :security)}
                id="set-security"
              >Security</.link>
            </div>
            <div style="margin-left: auto; display: flex; gap: 14px;" class="t2">
              <span class="cp-leg"><span class="cp-sw" style="background: var(--load-3);"></span>confirmed</span>
              <span class="cp-leg"><span
                class="cp-sw cp-soft"
                style="box-shadow: inset 0 0 0 1px var(--load-2);"
              ></span>soft: won, not dated</span>
              <span class="cp-leg"><span
                class="cp-sw"
                style="box-shadow: inset 0 0 0 1px var(--border-strong);"
              ></span>free</span>
              <span :if={@drop} class="cp-leg"><span style="width: 16px; border-top: 2px dashed var(--accent-mark);"></span>with {Format.first_name(
                @drop.name
              )} renewed</span>
            </div>
          </div>
          <div style="flex: 1; display: flex; flex-direction: column; padding: 40px 0 0 36px; min-height: 0;">
            <div class="cp-plot" style="flex: 1; min-height: 0;">
              <%= for t <- @ticks do %>
                <div class="cp-grid" style={"bottom: #{t.y}%;"}></div>
                <div class="cp-ytick" style={"bottom: #{t.y}%;"}>{t.v}</div>
              <% end %>
              <div
                :if={@drop}
                class="fade"
                style={"position: absolute; left: #{@drop.x}%; top: -26px; bottom: 0; width: 2px; background: var(--error-ink); margin-left: -1px; --i: 6;"}
              >
              </div>
              <div
                :if={@drop}
                class="fade"
                style={"position: absolute; left: #{@drop.x}%; top: -30px; margin-left: 8px; color: var(--error-ink); white-space: nowrap; --i: 6;"}
                id="drop"
              >
                {@drop.label}
              </div>
              <div style="position: absolute; inset: 0; display: flex;">
                <div
                  :for={{w, i} <- @weeks}
                  class="cp-col"
                  title={week_tip(w, @drop, @view)}
                  id={"week-#{w.week_of}"}
                >
                  <div :if={w.capacity > 0} class="cp-box" style={"height: #{pct(w.capacity)}%;"}>
                    <div
                      class="cp-conf grow-y"
                      style={"height: #{share(w.held, w.capacity)}%; --i: #{i};"}
                    >
                    </div>
                    <div
                      class="cp-soft grow-y"
                      style={"height: #{share(w.soft, w.capacity)}%; --i: #{i};"}
                    >
                    </div>
                  </div>
                  <div
                    :if={w.capacity > 0}
                    class="cp-val fade"
                    style={"bottom: calc(#{pct(w.capacity)}% + 6px); --i: 8;"}
                  >
                    {w.held + w.soft} of {w.capacity}
                  </div>
                  <div
                    :if={w.capacity == 0}
                    class="cp-val"
                    style="bottom: 6px; color: var(--text-tertiary);"
                  >
                    {if all_off?(w, @view), do: "all off", else: "no pair"}
                  </div>
                  <div
                    :if={w.capacity_if_renewed > w.capacity}
                    class="cp-renew fade"
                    style={"bottom: #{pct(w.capacity_if_renewed)}%; --i: 10;"}
                  >
                  </div>
                </div>
              </div>
            </div>
            <div style="display: flex; margin-top: 10px;">
              <div :for={{w, i} <- @weeks} style="flex: 1; text-align: center; line-height: 1.4;">
                <div
                  class="num"
                  style={"color: #{if i < 2, do: "var(--text-primary)", else: "var(--text-tertiary)"};"}
                >
                  {Format.day_month(w.week_of)}
                </div>
                <div :if={@set == :fd} class="num t3" style="font-size: 11px;">
                  N {pairs_in(w, :north)} · M {pairs_in(w, :midlands)}
                </div>
              </div>
            </div>
          </div>
          <div
            style="display: flex; gap: 12px; align-items: center; margin-top: 12px; padding-top: 12px; border-top: 1px solid var(--border-faint);"
            class="t2"
          >
            <span>{foot(@view)}</span>
            <.link
              navigate={~p"/operations"}
              class="home-link"
              style="margin-left: auto;"
              title="Utilisation by week, 12 back and 6 ahead, lives on Operations"
            >Utilisation</.link>
          </div>
        </section>

        <div style="display: flex; flex-direction: column; gap: 16px; min-height: 0;">
          <section
            :if={@decision}
            class="card in"
            style="--i: 2; padding: 16px 18px; display: flex; flex-direction: column; gap: 8px; border-color: var(--accent-border);"
            id="decision"
          >
            <div class="eyebrow">The decision this week</div>
            <h2 class="h4">
              Renew {Format.first_name(@decision.name)}'s {Orders.trade([@decision.code])} certificate
            </h2>
            <p class="t2" style="line-height: 1.5;">
              It gives back the {ordinal(@decision.pairs)} {Orders.trade([@decision.code])} pair, <span class="strong">+{@decision.gain} crew-days a week</span>{@decision.slipped}.
            </p>
            <div
              :if={@renewing != @decision.installer_id}
              style="display: flex; gap: 8px; margin-top: 4px;"
            >
              <button
                type="button"
                class="btn btn-primary btn-sm"
                phx-click="renew"
                phx-value-installer={@decision.installer_id}
                id="record-renewal"
              >Record the renewal</button>
              <.link
                :if={@decision.order}
                navigate={~p"/orders/#{@decision.order}/crew"}
                class="btn btn-ghost btn-sm"
              >See {Format.first_name(@decision.name)} on {@decision.order}</.link>
            </div>
            <.renewal_form
              :if={@renewing == @decision.installer_id}
              installer={@decision.installer_id}
              code={@decision.code}
              refusal={@refusal}
              until={Date.add(@decision.valid_until, 365)}
            />
          </section>

          <section
            class="card in"
            style="--i: 3; padding: 14px 18px 8px;"
            aria-label="Renewals in the next 120 days"
            id="renewals"
          >
            <div style="display: flex; align-items: baseline; gap: 8px; padding-bottom: 4px;">
              <h2 class="h4">Renewals</h2><span class="cap" style="margin-left: auto;">next 120 days</span>
            </div>
            <div :for={r <- @renewals} class="rn-row">
              <span class="strong">{r.name}</span><span class="t3">{r.what}</span>
              <span :if={r.soon} class="badge badge-error" style="margin-left: auto;">{Format.day_month(
                r.valid_until
              )} · {Format.plural(r.days, "day", "days")}</span>
              <span :if={!r.soon} class="num t2" style="margin-left: auto;">{Format.day_month(
                r.valid_until
              )}</span>
            </div>
            <p :if={@renewals == []} class="cap" style="padding: 7px 0;">
              No certificate ends in the next 120 days.
            </p>
          </section>

          <section
            class="card in"
            style="--i: 4; padding: 14px 18px 12px; flex: 1; min-height: 0; display: flex; flex-direction: column;"
            aria-label="Who holds what"
            id="holders"
          >
            <div style="display: flex; align-items: baseline; gap: 8px; padding-bottom: 2px;">
              <h2 class="h4">Who holds what</h2><span class="cap" style="margin-left: auto;">valid until</span>
            </div>
            <table class="sk">
              <thead>
                <tr>
                  <th>Installer</th><th :for={code <- @view.codes} class="r">
                    {Orders.qualification_code(code)}
                  </th>
                </tr>
              </thead>
              <tbody>
                <tr :for={h <- @holders}>
                  <td><span class="strong">{h.name}</span> <span class="t3">· {h.base}</span></td>
                  <td :for={v <- h.values} class="r num" style={"color: #{v.colour};"}>{v.text}</td>
                </tr>
                <tr class="last">
                  <td class="t3">Pairs who can</td><td
                    :for={p <- pairs_who_can(@view, @drop)}
                    class="r num strong"
                  >
                    {p}
                  </td>
                </tr>
              </tbody>
            </table>
            <p :if={@set == :security} class="cap" style="margin-top: auto; padding-top: 8px;">
              {both_note(@view)}
            </p>
          </section>
        </div>
      </div>
    </div>
    """
  end

  attr :installer, :string, required: true
  attr :code, :atom, required: true
  attr :until, :any, required: true
  attr :refusal, :string, default: nil

  defp renewal_form(assigns) do
    ~H"""
    <.form
      for={%{}}
      as={:renewal}
      phx-submit="record"
      id="renewal"
      class="fade"
      style="display: flex; flex-direction: column; gap: 8px; margin-top: 4px;"
    >
      <input type="hidden" name="installer" value={@installer} />
      <input type="hidden" name="renewal[code]" value={@code} />
      <label class="field">
        Valid until<span class="input date-input" style="width: 100%;"><Icons.icon
          name={:calendar}
          size={14}
        /><span>{Format.day_year(@until)}</span><input
          type="date"
          name="renewal[valid_until]"
          value={Date.to_iso8601(@until)}
          aria-label="Valid until"
          onchange="this.previousElementSibling.textContent = this.value"
        /></span>
      </label>
      <p :if={@refusal} class="err">{@refusal}</p>
      <div style="display: flex; gap: 8px;">
        <button type="submit" class="btn btn-primary btn-sm">Record the renewal</button>
        <button type="button" class="btn btn-ghost btn-sm" phx-click="cancel_renewal">Cancel</button>
      </div>
    </.form>
    """
  end

  defp pct(value), do: Float.round(value / @max * 100, 1)
  defp share(_part, 0), do: 0
  defp share(part, whole), do: Float.round(part / whole * 100, 1)

  defp pairs_in(week, region) do
    days = max(week.working_days, 1)
    week.capacity_by_region |> Map.get(region, 0) |> div(days)
  end

  defp week_tip({w, _i}, drop, view), do: week_tip(w, drop, view)

  defp week_tip(w, drop, view) do
    renewed =
      if drop && w.capacity_if_renewed > w.capacity,
        do: "; #{w.capacity_if_renewed} with #{Format.first_name(drop.name)} renewed",
        else: ""

    alone =
      case alone(view, w.week_of) do
        nil -> ""
        crew_days -> "; security alone #{crew_days}"
      end

    off =
      case off_names(w, view) do
        [] -> ""
        names -> ". #{off_sentence(names)} from #{Format.day_month(off_from(w, view))}"
      end

    "w/c #{Format.day_month(w.week_of)}: capacity #{w.capacity} crew-days, confirmed #{w.held}, soft #{w.soft}, free #{max(0, w.capacity - w.held - w.soft)}#{renewed}#{alone}#{off}"
  end

  # The same weeks for fire door work, whichever tab is open: the week's decision is fire door's.
  defp fire_door(view) do
    codes = [:fire_door_installer]
    weeks = Enum.filter(view.all_weeks, &(&1.qualifications == codes))
    %{view | codes: codes, set: :fd, weeks: weeks}
  end

  # Crew-days for security doorsets without electric locks, on the Security tab.
  defp alone(%{set: :security} = view, week_of) do
    Enum.find_value(view.all_weeks, fn w ->
      if w.week_of == week_of and w.qualifications == [:security_door_installer], do: w.capacity
    end)
  end

  defp alone(_view, _week_of), do: nil

  # The holders of what the set needs who are off on a working day of the week, when the week
  # has no pair.
  # In a week with no pair, who breaks it: the holders off on its first working day. A week
  # everyone is off needs no name.
  defp off_names(%{capacity: 0, working_days: days} = w, view) when days > 0 do
    if all_off?(w, view),
      do: [],
      else: for(installer <- breakers(w, view), do: Format.first_name(installer.name))
  end

  defp off_names(_week, _view), do: []

  defp off_from(w, view) do
    first = KestrowFieldService.WorkingDays.next(w.week_of)

    w
    |> breakers(view)
    |> Enum.flat_map(& &1.unavailable)
    |> Enum.filter(&covers?(&1, first))
    |> Enum.map(& &1.from)
    |> Enum.min(Date, fn -> first end)
  end

  defp breakers(w, view) do
    first = KestrowFieldService.WorkingDays.next(w.week_of)
    Enum.filter(holders_of(view), fn i -> Enum.any?(i.unavailable, &covers?(&1, first)) end)
  end

  defp covers?(days, day),
    do: Date.compare(days.from, day) != :gt and Date.compare(days.to, day) != :lt

  defp holders_of(view),
    do:
      Enum.filter(view.roster, fn i ->
        Enum.all?(view.codes, fn c -> Enum.any?(i.qualifications, &(&1.code == c)) end)
      end)

  # Every holder off for every working day of the week, or no working day at all.
  defp all_off?(%{working_days: 0}, _view), do: true

  defp all_off?(w, view) do
    days = KestrowFieldService.WorkingDays.between(w.week_of, Date.add(w.week_of, 4))

    Enum.all?(holders_of(view), fn installer ->
      Enum.all?(days, fn day ->
        Enum.any?(
          installer.unavailable,
          &(Date.compare(&1.from, day) != :gt and Date.compare(&1.to, day) != :lt)
        )
      end)
    end)
  end

  # The certificate whose end drops capacity in the eight weeks: who, when, where on the chart.
  defp drop(view) do
    weeks = view.weeks
    to = Date.add(view.from, length(weeks) * 7 - 1)

    view.roster
    |> Enum.flat_map(fn installer ->
      for q <- installer.qualifications, q.code in view.codes, do: {installer, q}
    end)
    |> Enum.filter(fn {_i, q} ->
      Date.compare(q.valid_until, view.from) != :lt and Date.compare(q.valid_until, to) == :lt
    end)
    |> Enum.min_by(fn {_i, q} -> q.valid_until end, Date, fn -> nil end)
    |> drop_at(view)
  end

  defp drop_at(nil, _view), do: nil

  defp drop_at({installer, q}, view) do
    after_day = Date.add(q.valid_until, 1)
    days = Date.diff(after_day, view.from)
    week = div(days, 7)
    weekday = min(rem(days, 7), 5)
    x = Float.round((week + weekday / 5) / length(view.weeks) * 100, 1)
    before = Enum.at(view.weeks, week)
    later = Enum.at(view.weeks, week + 1)
    pairs = fn w -> if w && w.working_days > 0, do: div(w.capacity, w.working_days), else: 0 end
    {a, b} = {pairs.(before) + if(weekday == 5, do: 0, else: 0), pairs.(later)}

    a =
      if a == b and before,
        do: div(before.capacity_if_renewed, max(before.working_days, 1)),
        else: a

    %{
      installer_id: installer.installer_id,
      name: installer.name,
      code: q.code,
      valid_until: q.valid_until,
      x: x,
      before: a,
      after: b,
      label:
        "#{Format.day_month(after_day)}: #{Format.first_name(installer.name)}'s certificate ends, #{a} pairs become #{b}"
    }
  end

  defp decision(_view, nil), do: nil

  defp decision(view, drop) do
    gain =
      view.weeks
      |> Enum.map(&(&1.capacity_if_renewed - &1.capacity))
      |> Enum.max(fn -> 0 end)

    slipped =
      Enum.find(
        view.board,
        &(&1.status == :window_proposed and
            Enum.sort(&1.required_qualifications) == Enum.sort(view.codes))
      )

    later =
      view.board
      |> Enum.filter(&later?(&1, drop))
      |> Enum.min_by(& &1.confirmed_from, Date, fn -> nil end)

    %{
      installer_id: drop.installer_id,
      name: drop.name,
      code: drop.code,
      valid_until: drop.valid_until,
      gain: gain,
      slipped:
        if(slipped,
          do:
            "; without it #{slipped.order_reference} already slipped to #{Format.short_range(slipped.proposed_from, slipped.proposed_to)}",
          else: ""
        ),
      order: later && later.order_reference,
      pairs: drop.before
    }
  end

  defp ordinal(1), do: "first"
  defp ordinal(2), do: "second"
  defp ordinal(3), do: "third"
  defp ordinal(4), do: "fourth"
  defp ordinal(n), do: "#{n}th"

  defp later?(%{confirmed_from: %Date{} = from} = order, drop),
    do: Date.compare(from, drop.valid_until) == :gt and drop.code in order.required_qualifications

  defp later?(_order, _drop), do: false

  defp renewals(view) do
    rows =
      for row <- view.expiring,
          q <- row.qualifications,
          days = Date.diff(q.valid_until, view.today),
          days in 0..120 do
        %{
          name: row.name,
          valid_until: q.valid_until,
          days: days,
          soon: days <= 30,
          what: renewal_what(row, q, view)
        }
      end

    Enum.sort_by(rows, & &1.valid_until, Date)
  end

  defp renewal_what(row, q, view) do
    code = Orders.qualification_code(q.code)

    holders =
      Enum.count(view.roster, fn i -> Enum.any?(i.qualifications, &(&1.code == q.code)) end)

    cond do
      length(row.qualifications) == 1 -> "#{code}, the only one held"
      holders <= 2 -> "#{code}, 1 of #{holders} who hold it"
      true -> code
    end
  end

  defp holders(view) do
    for installer <- Enum.sort_by(view.roster, &{&1.region != :north, &1.name}),
        Enum.any?(installer.qualifications, &(&1.code in view.codes)) do
      %{
        name: installer.name,
        base: Geography.home(installer.name) || Orders.region(installer.region),
        values:
          for code <- view.codes do
            case Enum.find(installer.qualifications, &(&1.code == code)) do
              nil -> %{text: "–", colour: "var(--text-muted)"}
              q -> holder_value(q, view)
            end
          end
      }
    end
  end

  defp holder_value(q, view) do
    if Date.diff(q.valid_until, view.today) <= 56,
      do: %{
        text: Format.day_year(q.valid_until) |> String.split(" ", parts: 2) |> List.last(),
        colour: "var(--error-ink)"
      },
      else: %{
        text: "#{Format.month(q.valid_until)} #{q.valid_until.year}",
        colour: "var(--text-secondary)"
      }
  end

  defp pairs_who_can(view, drop) do
    for code <- view.codes do
      holders =
        Enum.count(view.roster, fn i ->
          Enum.any?(
            i.qualifications,
            &(&1.code == code and Date.compare(&1.valid_until, view.today) != :lt)
          )
        end)

      now = div(holders, 2)

      if drop != nil and drop.code == code and div(holders - 1, 2) < now,
        do: "#{now} → #{div(holders - 1, 2)}",
        else: Integer.to_string(now)
    end
  end

  defp both_note(view) do
    both =
      for i <- view.roster,
          Enum.all?(view.codes, fn c -> Enum.any?(i.qualifications, &(&1.code == c)) end),
          do: Format.first_name(i.name)

    "Electric locks need SD and EL: only #{Format.and_list(both)} hold both."
  end

  defp foot(%{set: :fd} = view) do
    [a, b | _] = view.weeks ++ [nil, nil]

    firm =
      [a, b] |> Enum.reject(&is_nil/1) |> Enum.map_join(" and ", &Format.day_month(&1.week_of))

    "Firm: w/c #{firm}. N · M: fire door pairs in the North and the Midlands."
  end

  defp foot(view) do
    jobs = Enum.filter(view.board, &(:security_door_installer in &1.required_qualifications))
    first = security_jobs(jobs)

    case Enum.find(view.weeks, &no_pair?(&1, view)) do
      nil ->
        first

      week ->
        "#{first} No pair in w/c #{Format.day_month(week.week_of)}: #{off_sentence(off_names(week, view))}."
    end
  end

  defp security_jobs([]), do: "Security jobs need a pair who both hold what each needs."

  defp security_jobs(jobs) do
    direct? = Enum.all?(jobs, &is_nil(&1.quote_reference))
    locks? = Enum.all?(jobs, &(:electrician in &1.required_qualifications))

    case {direct?, locks?} do
      {true, true} -> "Every security job is a direct order with electric locks."
      {true, false} -> "Every security job is a direct order."
      _other -> "Security jobs need a pair who both hold what each needs."
    end
  end

  defp no_pair?(week, view),
    do: week.capacity == 0 and week.working_days > 0 and not all_off?(week, view)

  defp off_sentence([one]), do: "#{one} is off"
  defp off_sentence(names), do: "#{Format.and_list(names)} are off"

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :called, :any, required: true

  def region(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <Kfs.failed>The region view could not be read just now.</Kfs.failed>
    </div>
    """
  end

  def region(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def region(assigns) do
    view = assigns.view
    days = WorkingDays.between(view.today, WorkingDays.add(WorkingDays.next(view.today), 9))
    last = List.last(days)
    trips = trips(view, last)

    assigns =
      assign(assigns,
        last: last,
        trips: trips,
        sites: sites(trips),
        bases: bases(view),
        work: work(view),
        calls: calls(view, last),
        risks: risks(view)
      )

    ~H"""
    <div class="content" style="gap: 16px; padding-top: 22px;">
      <LoadComponents.load_head
        view={:region}
        title="Where the crews go, and what could go wrong"
        sub="The next 10 working days: where crews drive, and what to act on before it bites."
      />

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 352px minmax(0, 1fr) 340px; gap: 16px;">
        <section
          class="card in"
          style="--i: 1; padding: 14px 16px; display: flex; flex-direction: column; gap: 10px; min-height: 0;"
          aria-label="Home bases and job sites"
          id="map"
        >
          <div style="display: flex; align-items: baseline; gap: 8px;">
            <h2
              class="h4"
              title="Home towns are demo data: workforce keeps a region per installer, no town."
            >
              Home bases and job sites
            </h2><span class="cap" style="margin-left: auto;">{Format.day_month(@view.today)} – {Format.day_month(
              @last
            )}</span>
          </div>
          <svg
            width="320"
            height="402"
            viewBox="0 0 360 452"
            role="img"
            aria-label={"Schematic map of the North and the Midlands: #{length(@bases)} home bases and #{length(@sites)} job sites in the next 10 working days."}
          >
            <path
              d="M0 250 C 70 240, 120 262, 190 250 S 300 236, 360 244"
              fill="none"
              stroke="var(--border-strong)"
              stroke-width="1"
              stroke-dasharray="3 4"
            >
            </path>
            <text x="8" y="238" class="rg-city" style="font-size: 10px; letter-spacing: 0.08em;">
              NORTH
            </text>
            <text x="8" y="268" class="rg-city" style="font-size: 10px; letter-spacing: 0.08em;">
              MIDLANDS
            </text>
            <%= for {trip, i} <- Enum.with_index(Enum.filter(@trips, &(&1.home != &1.town and not &1.stay))) do %>
              <path
                class="rg-trip draw"
                style={"--len: #{trip.len}; --i: #{rem(i, 4) + 1};"}
                d={"M#{trip.from_x} #{trip.from_y} L#{trip.to_x} #{trip.to_y}"}
              >
              </path>
            <% end %>
            <%= for {trip, i} <- Enum.with_index(Enum.filter(@trips, & &1.stay)) do %>
              <path class="rg-stay draw" style={"--len: 340; --i: #{6 + i};"} d={curve(trip)}></path>
            <% end %>
            <%= for site <- @sites do %>
              <circle
                class={if site.now, do: "rg-site-now", else: "rg-site"}
                cx={site.x}
                cy={site.y}
                r={if site.now, do: 6, else: 5}
              >
              </circle>
              <text x={label_x(site.x)} y={site.y - 2} class="rg-ord" text-anchor={anchor(site.x)}>
                {site.label}
              </text>
              <text x={label_x(site.x)} y={site.y + 8} class="rg-city" text-anchor={anchor(site.x)}>
                {site.town}{if site.now, do: " · on site", else: ""}
              </text>
            <% end %>
            <%= for base <- @bases do %>
              <rect class="rg-base" x={base.x} y={base.y} width="16" height="14" rx="3"></rect>
              <text x={base.x + 2.5} y={base.y + 10} class="rg-ini">{base.initials}</text>
            <% end %>
            <text
              :for={town <- home_towns(@bases)}
              x={town.x}
              y={town.y}
              class="rg-city"
              text-anchor={town.anchor}
            >
              {town.name}
            </text>
          </svg>
          <div style="display: flex; flex-wrap: wrap; gap: 6px 14px;" class="t2">
            <span style="display: inline-flex; align-items: center; gap: 6px;"><span style="width: 12px; height: 10px; border-radius: 2px; background: var(--text-primary);"></span>home base</span>
            <span style="display: inline-flex; align-items: center; gap: 6px;"><span style="width: 10px; height: 10px; border-radius: 50%; border: 1.5px solid var(--text-primary);"></span>job site</span>
            <span style="display: inline-flex; align-items: center; gap: 6px;"><span style="width: 16px; height: 1px; background: var(--text-secondary);"></span>day trip</span>
            <span style="display: inline-flex; align-items: center; gap: 6px;"><span style="width: 16px; height: 2.5px; background: var(--accent-mark);"></span>stays over: over 1 h 30 each way</span>
          </div>
          <div style="margin-top: auto; padding-top: 10px; border-top: 1px solid var(--border-faint); display: flex; flex-direction: column; gap: 8px;">
            <div style="display: grid; grid-template-columns: 120px minmax(0, 1fr); gap: 6px 10px; align-items: center;">
              <span class="t3">Work, next 8 weeks</span>
              <.split north={@work.north_days} midlands={@work.midlands_days} i={5} />
              <span class="t3">Can be booked</span>
              <.split north={@work.north_people} midlands={@work.midlands_people} i={7} />
            </div>
            <p class="t2" style="line-height: 1.45;">{work_sentence(@work)}</p>
          </div>
        </section>

        <div style="display: flex; flex-direction: column; gap: 14px; min-height: 0; min-width: 0;">
          <section
            class="card in"
            style="--i: 2; padding: 12px 10px 10px; display: flex; flex-direction: column;"
            aria-label="Travel in the next 10 working days"
            id="travel"
          >
            <div style="display: flex; align-items: baseline; padding: 0 8px 6px;">
              <h2 class="h4" title="Drive times are demo data, by town.">Travel</h2><span
                class="cap"
                style="margin-left: auto;"
              >drive each way, from home</span>
            </div>
            <table class="tv" style="width: 100%; border-collapse: collapse;">
              <thead>
                <tr>
                  <th>Order</th><th>Days</th><th>Crew</th><th class="r">Drive</th><th class="r">
                    Nights
                  </th>
                </tr>
              </thead>
              <tbody>
                <tr :for={row <- travel(@trips)}>
                  <td class="num strong">{row.ref}</td>
                  <td>{row.days}</td>
                  <td>{row.crew}</td>
                  <td class="r num">
                    <%= for {d, i} <- Enum.with_index(row.drives) do %>
                      <span :if={i > 0}> · </span><span class={d.long && "strong"}>{d.text}</span>
                    <% end %>
                  </td>
                  <td class={["r num", row.nights > 0 && "strong"]}>{row.nights}</td>
                </tr>
              </tbody>
            </table>
            <div
              :if={travel_sentence(@trips) != ""}
              style="display: flex; gap: 10px; align-items: flex-start; padding: 10px 8px 2px; line-height: 1.45;"
              class="t2"
            >
              <span class="dot" style="margin-top: 5px;"></span><span>{travel_sentence(@trips)}</span>
            </div>
          </section>

          <section
            class="card in"
            style="--i: 3; padding: 14px 16px 10px; flex: 1; min-height: 0; display: flex; flex-direction: column; gap: 6px;"
            aria-label="Site check-calls"
            id="check-calls"
          >
            <div
              style="display: flex; align-items: baseline; gap: 8px;"
              title="A site not ready costs a crew its day. Call each site 2 working days before its start."
            >
              <h2 class="h4">Site check-calls</h2><span class="cap">2 working days before each start</span><span
                class="cap"
                style="margin-left: auto;"
              >proposed</span>
            </div>
            <div style="display: flex; flex-direction: column;">
              <div
                :for={c <- @calls}
                style="display: flex; align-items: center; gap: 10px; padding: 6px 0; border-top: 1px solid var(--border-faint);"
              >
                <button
                  type="button"
                  class={["chk", MapSet.member?(@called, c.ref) && "chk-on"]}
                  phx-click="called"
                  phx-value-order={c.ref}
                  aria-label={"#{if MapSet.member?(@called, c.ref), do: "Called", else: "Mark called"}: #{c.ref}"}
                  id={"call-#{c.ref}"}
                >
                  <svg
                    :if={MapSet.member?(@called, c.ref)}
                    width="10"
                    height="10"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="#0B0B0C"
                    stroke-width="3"
                    stroke-linejoin="miter"
                    aria-hidden="true"
                  ><path class="check-draw" d="M20 6 9 17l-5-5"></path></svg>
                </button>
                <span class="num strong">{c.ref}</span>
                <span
                  class="t2"
                  style="flex: 1; min-width: 0; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;"
                >{c.site}</span>
                <span class="num t3">{Format.day(c.by)}</span>
              </div>
            </div>
          </section>
        </div>

        <section
          class="card in"
          style="--i: 4; padding: 14px 16px 8px; display: flex; flex-direction: column; min-height: 0;"
          aria-label="Work at risk"
          id="risk"
        >
          <div style="display: flex; align-items: baseline; gap: 8px;">
            <h2 class="h4">Work at risk</h2><span
              :if={@risks != []}
              class="badge badge-error"
              style="margin-left: 4px;"
            >{length(@risks)}</span>
            <span class="cap" style="margin-left: auto;">soonest first</span>
          </div>
          <div style="display: flex; flex-direction: column; margin-top: 4px; min-height: 0; overflow-y: auto;">
            <div :for={risk <- @risks} class="rk-item" id={"risk-#{risk.ref}"}>
              <span class={["rk-ico", risk.error && "rk-ico-err"]}><Icons.icon
                name={risk.icon}
                size={12}
                stroke="2"
              /></span>
              <div style="display: flex; flex-direction: column; gap: 3px; min-width: 0;">
                <div style="display: flex; align-items: baseline; gap: 6px;">
                  <span class="num strong">{risk.ref}</span><span
                    class="strong"
                    style="white-space: nowrap;"
                  >{risk.title}</span>
                  <span class="num t3" style="margin-left: auto; white-space: nowrap;">{risk.when}</span>
                </div>
                <p class="t2" style="line-height: 1.45;">{risk.text}</p>
                <div :if={risk.actions != []} style="display: flex; gap: 6px; margin-top: 3px;">
                  <.link
                    :for={{label, to, class} <- risk.actions}
                    navigate={to}
                    class={"btn #{class} btn-sm"}
                  >{label}</.link>
                </div>
              </div>
            </div>
            <p :if={@risks == []} class="cap" style="padding: 11px 0;">
              Nothing at risk in the next four weeks.
            </p>
          </div>
        </section>
      </div>
    </div>
    """
  end

  attr :north, :integer, required: true
  attr :midlands, :integer, required: true
  attr :i, :integer, required: true

  defp split(assigns) do
    ~H"""
    <div style="display: flex; height: 16px; gap: 2px;">
      <div
        class="grow-x"
        style={"flex: #{max(@north, 1)}; background: var(--load-3); border-radius: 3px 0 0 3px; display: flex; align-items: center; padding: 0 6px; --i: #{@i};"}
      >
        <span class="num" style="font-size: 10px; color: var(--surface-1); white-space: nowrap;">North {@north}</span>
      </div>
      <div
        class="grow-x"
        style={"flex: #{max(@midlands, 1)}; background: var(--load-1); border-radius: 0 3px 3px 0; display: flex; align-items: center; padding: 0 6px; --i: #{@i + 1};"}
      >
        <span class="num" style="font-size: 10px; color: var(--text-primary); white-space: nowrap;">Midl. {@midlands}</span>
      </div>
    </div>
    """
  end

  # Each crew member's drive to each order whose window falls in the ten working days.
  defp trips(view, last) do
    for order <- view.board,
        order.confirmed_from,
        Date.compare(order.confirmed_from, last) != :gt,
        Date.compare(order.confirmed_to, view.today) != :lt,
        order.stage != :installed,
        member <- order.crew do
      town = Sites.town(order.site_address)
      home = Geography.home(member.name)
      drive = Geography.drive(home, town)
      {fx, fy} = Geography.point(home) || {0, 0}
      {tx, ty} = Geography.point(town) || {0, 0}
      stay = drive != nil and drive > 90
      days = WorkingDays.between(order.confirmed_from, order.confirmed_to)

      %{
        order: order,
        ref: order.order_reference,
        member: member,
        home: home,
        town: town,
        drive: drive,
        stay: stay,
        nights: if(stay, do: nights(days), else: 0),
        from_x: fx,
        from_y: fy,
        to_x: tx,
        to_y: ty,
        len: round(:math.sqrt((tx - fx) ** 2 + (ty - fy) ** 2)) + 10
      }
    end
  end

  defp nights(days),
    do:
      days
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.count(fn [a, b] -> Date.diff(b, a) == 1 end)

  defp curve(trip) do
    mx = (trip.from_x + trip.to_x) / 2 + (trip.to_y - trip.from_y) * 0.2
    my = (trip.from_y + trip.to_y) / 2 - (trip.to_x - trip.from_x) * 0.2

    "M#{trip.from_x} #{trip.from_y} Q #{Float.round(mx, 1)} #{Float.round(my, 1)}, #{trip.to_x} #{trip.to_y}"
  end

  defp sites(trips) do
    trips
    |> Enum.uniq_by(& &1.ref)
    |> Enum.filter(&Geography.point(&1.town))
    |> Enum.group_by(& &1.town)
    |> Enum.flat_map(fn {town, at_town} ->
      at_town
      |> Enum.with_index()
      |> Enum.map(fn {trip, i} ->
        {x, y} = Geography.point(town)

        %{
          x: x + i * 7,
          y: y + i * 14,
          label: String.replace_prefix(trip.ref, "KO-", ""),
          town: if(i == 0 and not home_town?(town), do: town, else: ""),
          now: trip.order.status == :on_site
        }
      end)
    end)
  end

  defp bases(view) do
    view.installers
    |> Enum.map(&{&1, Geography.home(&1.name)})
    |> Enum.filter(fn {_i, home} -> Geography.point(home) end)
    |> Enum.group_by(fn {_i, home} -> home end)
    |> Enum.flat_map(fn {home, people} ->
      {x, y} = Geography.point(home)

      people
      |> Enum.with_index()
      |> Enum.map(fn {{installer, _home}, i} ->
        %{x: x - 8 + i * 18, y: y - 14, initials: initials(installer.name), town: home}
      end)
    end)
  end

  # A label right of its point, or left of it near the map's right edge.
  defp label_x(x) when x > 270, do: x - 10
  defp label_x(x), do: x + 10
  defp anchor(x) when x > 270, do: "end"
  defp anchor(_x), do: "start"

  defp home_town?(town), do: town in Map.values(Geography.homes())

  # Each home town's name, once, beside its row of bases.
  defp home_towns(bases) do
    for {town, row} <- Enum.group_by(bases, & &1.town) do
      last = Enum.max_by(row, & &1.x)
      first = Enum.min_by(row, & &1.x)

      if last.x + 16 + 4 + 56 > 360,
        do: %{name: town, x: first.x - 4, y: first.y + 10, anchor: "end"},
        else: %{name: town, x: last.x + 20, y: last.y + 10, anchor: "start"}
    end
  end

  defp travel(trips) do
    trips
    |> Enum.group_by(& &1.ref)
    |> Enum.map(fn {ref, crew} ->
      order = hd(crew).order

      %{
        ref: String.replace_prefix(ref, "KO-", ""),
        from: order.confirmed_from,
        days: Format.short_range(order.confirmed_from, order.confirmed_to),
        crew: Enum.map_join(crew, " · ", &Format.first_name(&1.member.name)),
        drives: Enum.map(crew, &%{text: drive_text(&1.drive), long: &1.stay}),
        nights: crew |> Enum.map(& &1.nights) |> Enum.max(fn -> 0 end)
      }
    end)
    |> Enum.sort_by(&{&1.from, &1.ref}, fn {a, r1}, {b, r2} ->
      Date.compare(a, b) == :lt or (a == b and r1 <= r2)
    end)
  end

  defp drive_text(nil), do: "–"
  defp drive_text(minutes) when minutes < 60, do: "#{minutes}m"

  defp drive_text(minutes),
    do: "#{div(minutes, 60)}h#{String.pad_leading(Integer.to_string(rem(minutes, 60)), 2, "0")}"

  defp travel_sentence(trips) do
    away =
      trips
      |> Enum.group_by(& &1.member.name)
      |> Enum.map(fn {name, list} -> {name, Enum.sum_by(list, & &1.nights), list} end)
      |> Enum.max_by(fn {_name, nights, _list} -> nights end, fn -> {nil, 0, []} end)

    long =
      Enum.find(trips, fn trip ->
        days = length(WorkingDays.between(trip.order.confirmed_from, trip.order.confirmed_to))
        crew = max(length(trip.order.crew), 1)

        trip.drive &&
          trip.order.install_minutes / crew / 60 / max(days, 1) + trip.drive * 2 / 60 > 10
      end)

    [
      case away do
        {name, nights, list} when nights > 0 ->
          last = list |> Enum.map(& &1.order.confirmed_to) |> Enum.max(Date)

          "#{Format.first_name(name)} is away #{Format.plural(nights, "night", "nights")} before #{Format.day_month(last)}"

        _none ->
          nil
      end,
      if(long,
        do:
          "on #{String.replace_prefix(long.ref, "KO-", "")} #{Format.first_name(long.member.name)}'s days run past 10 hours with the drive"
      )
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("; ")
    |> then(&if(&1 == "", do: "", else: &1 <> "."))
  end

  # The next eight weeks' crew-days of confirmed windows by region, and the installers by region
  # who hold a valid qualification today.
  defp work(view) do
    until = Date.add(view.today, 56)

    days =
      for order <- view.board,
          order.confirmed_from,
          Date.compare(order.confirmed_from, until) != :gt,
          Date.compare(order.confirmed_to, view.today) != :lt,
          reduce: %{} do
        acc ->
          Map.update(
            acc,
            order.region,
            length(WorkingDays.between(order.confirmed_from, order.confirmed_to)),
            &(&1 + length(WorkingDays.between(order.confirmed_from, order.confirmed_to)))
          )
      end

    bookable =
      view.installers
      |> Enum.filter(fn i ->
        Enum.any?(i.qualifications, &(Date.diff(&1.valid_until, view.today) > 14))
      end)
      |> Enum.frequencies_by(& &1.region)

    %{
      north_days: Map.get(days, :north, 0),
      midlands_days: Map.get(days, :midlands, 0),
      north_people: Map.get(bookable, :north, 0),
      midlands_people: Map.get(bookable, :midlands, 0)
    }
  end

  defp work_sentence(%{north_days: n, midlands_days: m, north_people: np, midlands_people: mp})
       when n + m > 0 do
    share =
      case round(n / (n + m) * 3) do
        3 -> "Nearly all"
        2 -> "Two in three"
        1 -> "One in three"
        _none -> "Few"
      end

    "#{share} crew-days are in the North, where #{np} of the #{np + mp} bookable installers live."
  end

  defp work_sentence(_work), do: "No confirmed work in the next eight weeks."

  defp calls(view, last) do
    for order <- view.board,
        order.confirmed_from,
        Date.compare(order.confirmed_from, view.today) == :gt,
        by = WorkingDays.previous(WorkingDays.previous(order.confirmed_from)),
        Date.compare(by, view.today) != :lt,
        Date.compare(order.confirmed_from, WorkingDays.add(last, 2)) != :gt do
      %{
        ref: order.order_reference,
        site: Sites.short(order.site_address) |> long_site(order),
        by: by,
        from: order.confirmed_from
      }
    end
    |> Enum.sort_by(&{&1.by, &1.ref}, fn {a, r1}, {b, r2} ->
      Date.compare(a, b) == :lt or (a == b and r1 <= r2)
    end)
    |> Enum.take(6)
  end

  defp long_site(_short, order),
    do: order.site_address |> String.replace(~r/\s+[A-Z]{1,2}\d[A-Z\d]?$/, "")

  @doc """
  What could go wrong in the next four weeks, errors first, each by the day it bites: a kit late,
  a certificate that ends with the window, a kit tight, a window too tight, no crew. `view` holds
  the `board`, the `roster` by installer id and `today`. Region and risk lists them; Operations
  counts them.
  """
  @spec risks(map()) :: [map()]
  def risks(view) do
    until = Date.add(view.today, 28)

    view.board
    |> Enum.filter(&upcoming?(&1, view.today, until))
    |> Enum.flat_map(&risks_of(&1, view))
    |> Enum.sort_by(&{not &1.error, &1.on}, fn {e1, d1}, {e2, d2} ->
      e1 < e2 or (e1 == e2 and Date.compare(d1, d2) != :gt)
    end)
  end

  defp upcoming?(%{confirmed_from: %Date{} = from, stage: stage}, today, until),
    do:
      stage not in [:on_site, :installed] and Date.compare(from, until) != :gt and
        Date.compare(from, today) != :lt

  defp upcoming?(_order, _today, _until), do: false

  defp risks_of(order, view) do
    spare =
      if order.kit_ready_by && order.kit_status != :ready,
        do: Kits.spare_days(order.kit_ready_by, order.confirmed_from)

    ref = order.order_reference
    starts = "starts #{Format.day_month(order.confirmed_from)}"

    [
      spare && spare < 0 &&
        %{
          ref: ref,
          title: "Kit late",
          when: starts,
          on: order.confirmed_from,
          error: true,
          icon: :kit,
          text: late_text(order, spare, view),
          actions: [
            {"Open the kit", ~p"/kitting?#{[kit: ref]}", "btn-secondary"},
            {"Move the start", ~p"/orders/#{ref}/timeline", "btn-ghost"}
          ]
        },
      certificate_risk(order, view),
      spare && spare in 0..1 &&
        %{
          ref: ref,
          title: "Kit tight",
          when: starts,
          on: order.confirmed_from,
          error: false,
          icon: :kit,
          text: tight_text(order, spare, view),
          actions: []
        },
      overtime_risk(order),
      (order.status == :window_confirmed and not order.crew_assigned) &&
        %{
          ref: ref,
          title: "No crew",
          when: starts,
          on: order.confirmed_from,
          error: false,
          icon: :crews,
          text: no_crew_text(order, view),
          actions: [{"Book the crew", ~p"/orders/#{ref}/crew", "btn-secondary"}]
        }
    ]
    |> Enum.filter(&is_map/1)
  end

  # The kit's line due last, which the risk names.
  defp due_line(order, view) do
    view
    |> Map.get(:kit, %{})
    |> Map.get(order.order_id, [])
    |> Enum.reject(&(&1.status in [:in_stock, :received]))
    |> Enum.max_by(& &1.ready_by, Date, fn -> nil end)
  end

  defp late_text(order, spare, view) do
    late = if spare == -1, do: "a day", else: "#{-spare} days"

    case due_line(order, view) do
      nil ->
        "The kit is ready #{Format.day(order.kit_ready_by)}, #{late} after the crew starts in #{Sites.town(order.site_address)}."

      line ->
        "The #{line |> Orders.line_name() |> Orders.in_sentence()} #{if line.quantity == 1, do: "arrives", else: "arrive"} #{Format.day(line.ready_by)}, #{late} after the crew starts in #{Sites.town(order.site_address)}."
    end
  end

  defp tight_text(order, spare, view) do
    to_spare =
      "#{Format.plural(spare, "working day", "working days")} to spare before #{Sites.place(order.site_address)}"

    case due_line(order, view) do
      nil -> "The kit is ready #{Format.day(order.kit_ready_by)}: #{to_spare}."
      line -> "#{Orders.line_name(line)} due #{Format.day(line.ready_by)}: #{to_spare}."
    end
  end

  defp no_crew_text(order, view) do
    case view |> Map.get(:suggested, %{}) |> Map.get(order.order_id, []) do
      [a, b] ->
        "Confirmed at #{Sites.short(order.site_address)}; #{Format.first_name(a.installer_name)} and #{Format.first_name(b.installer_name)} are free and hold what it needs."

      _none ->
        "Confirmed at #{Sites.short(order.site_address)}, and nobody is booked yet."
    end
  end

  defp certificate_risk(order, view) do
    Enum.find_value(order.crew, fn member ->
      with %{qualifications: held} <- Map.get(view.roster, member.installer_id),
           %{} = q <-
             Enum.find(
               held,
               &(&1.code in order.required_qualifications and
                   Date.diff(&1.valid_until, order.confirmed_to) in 0..2)
             ) do
        %{
          ref: order.order_reference,
          title: "#{Format.first_name(member.name)}'s certificate",
          when: "ends #{Format.day_month(q.valid_until)}",
          on: q.valid_until,
          error: true,
          icon: :crews,
          text:
            "The window ends #{Format.day(order.confirmed_to)}, the day #{Format.first_name(member.name)}'s #{Orders.trade([q.code])} certificate does: no day to slip.",
          actions: [{"Record the renewal", ~p"/load/capacity", "btn-secondary"}]
        }
      end
    end)
  end

  defp overtime_risk(%{crew: []}), do: nil

  defp overtime_risk(order) do
    days = WorkingDays.between(order.confirmed_from, order.confirmed_to)
    per_day = order.install_minutes / length(order.crew) / 60 / max(length(days), 1)

    if per_day > 8 do
      next = WorkingDays.next(Date.add(order.confirmed_to, 1))

      %{
        ref: order.order_reference,
        title: "Window too tight",
        when: "starts #{Format.day_month(order.confirmed_from)}",
        on: order.confirmed_from,
        error: false,
        icon: :info,
        text:
          "#{Orders.crew_hours(order.install_minutes)} crew hours in #{length(days)} days at #{Sites.place(order.site_address)}: ask for #{Format.day(next)} as well.",
        actions: []
      }
    end
  end

  defp initials(name) do
    parts = String.split(name, " ", trim: true)
    String.upcase(String.first(List.first(parts)) <> String.first(List.last(parts)))
  end
end
