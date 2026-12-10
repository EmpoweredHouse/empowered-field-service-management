defmodule FieldServiceWeb.CrewComponents do
  @moduledoc """
  Crew assignment as the design draws it: every installer ranked for the job, sliding into rank,
  each who cannot take it opening to say why (an ending certificate as a line of dates), and the
  suggested pairs with the one button that books the pair chosen.
  """
  use FieldServiceWeb, :html

  alias FieldService.Geography
  alias FieldServiceWeb.{FieldComponents, Format, Orders, Sites}

  @pitch 46
  @divider 30

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :pair, :integer, default: 0
  attr :open, :any, default: nil
  attr :booked, :list, default: nil
  attr :refusal, :any, default: nil
  attr :renewing, :string, default: nil

  def page(%{error: :not_found} = assigns) do
    ~H"""
    <div class="content">
      <EhosDesign.Components.outcome kind={:error} title="No such order">
        The board has no order of that number.
      </EhosDesign.Components.outcome>
    </div>
    """
  end

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <FieldComponents.failed>
        The crew suggestions could not be read just now.
      </FieldComponents.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def page(assigns) do
    assigns =
      assign(assigns,
        rows: rows(assigns.view.installers),
        pairs: pairs_shown(assigns.view),
        pair: if(assigns.view.crew == [], do: assigns.pair, else: 0)
      )

    ~H"""
    <div class="content">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">Book a crew for {Sites.place(@view.order.site_address)}</h1>
          <p class="sub">
            {@view.order.customer_name} · {Sites.district(@view.order)}{region(@view.order)} · <span class="strong">{Format.range(@view.window_from, @view.window_to, year: true)}</span>, {confirmed_when(
              @view
            )} · <span class="num">{Orders.crew_hours(@view.order.install_minutes)}</span>
            crew hours
          </p>
        </div>
        <div class="head-right" style="gap: 16px;">
          <.link navigate={~p"/crews"} class="home-link" id="waiting-position">{waiting_position(
            @view
          )}</.link>
          <span :for={code <- @view.order.required_qualifications} class="chip">
            <b>{Orders.qualification_code(code)}</b>{Orders.qualification(code)}
          </span>
        </div>
      </div>

      <div :if={not @view.confirmed?} class="cap in" style="--i: 1;" id="not-confirmed">
        The window is not confirmed yet: a crew is booked for a confirmed window only.
        <.link navigate={~p"/inbox?#{[order: @view.order.order_reference]}"} class="home-link">Answer it in the inbox</.link>
      </div>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 640px minmax(0, 1fr); gap: 24px;">
        <section
          class="card in"
          style="--i: 1; display: flex; flex-direction: column; min-height: 0; overflow: hidden;"
          aria-label="Installers ranked for this job"
        >
          <div class="card-head" style="padding: 11px 16px;">
            <h2 class="h4">Every installer, ranked for this job</h2>
            <span class="cap" style="margin-left: auto;" id="suitable-line">{suitable_line(@view)}</span>
          </div>
          <div
            class="crew-row"
            style="min-height: 30px; font-family: var(--mono); font-size: 11px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-tertiary);"
          >
            <span></span><span>Installer</span><span title={can_tip(@view)}>Can take it</span><span></span>
          </div>
          <div style="position: relative; min-height: 0; overflow-y: auto;">
            <%= for row <- @rows do %>
              <div
                :if={row.divider}
                class="rank eyebrow"
                style="padding: 8px 16px 6px; border-bottom: 1px solid var(--border-faint); background: var(--surface-2); --i: 5; --from: 0px;"
              >
                Can't take this job
              </div>
              <.able :if={row.able} row={row} view={@view} />
              <.unable
                :if={!row.able}
                row={row}
                view={@view}
                open?={@open == row.installer.installer_id}
                renewing?={@renewing == row.installer.installer_id}
              />
            <% end %>
          </div>
        </section>

        <div style="display: flex; flex-direction: column; gap: 16px; min-height: 0;">
          <section class="card in" style="--i: 2;" aria-label="Suggested pairs" id="pairs">
            <div class="card-head" style="padding: 11px 16px;">
              <h2 class="h4">Suggested pairs</h2><span class="cap" style="margin-left: auto;">a crew is 2, both qualified</span>
            </div>
            <div style="padding: 12px; display: flex; flex-direction: column; gap: 8px;">
              <button
                :for={{pair, i} <- Enum.with_index(@pairs)}
                type="button"
                class="crew-pair rank"
                style={"#{pair_style(i == @pair)} --i: #{i + 2}; --from: 12px;"}
                phx-click="pair"
                phx-value-pair={i}
                aria-pressed={to_string(i == @pair)}
                title={pair_meta(pair)}
                id={"pair-#{i}"}
              >
                <span style={radio_style(i == @pair)}></span>
                <span style="display: flex; flex-direction: column; gap: 3px; min-width: 0;">
                  <span style="display: flex; align-items: center; gap: 8px;">
                    <span class="num t3">{i + 1}</span>
                    <span class="h4">{Enum.map_join(pair.installers, " + ", & &1.installer_name)}</span>
                    <span
                      :if={i == 0}
                      class="eyebrow"
                      style="margin-left: auto; color: var(--accent-mark);"
                    >Best fit</span>
                  </span>
                  <span class="t2">{pair_line(pair, @view)}</span>
                </span>
              </button>
              <p :if={@view.pairs == []} class="cap" style="padding: 4px 6px;" id="no-pair">
                Nobody can take {Format.short_range(@view.window_from, @view.window_to)} as it stands.{closest(
                  @view
                )}
              </p>
            </div>
            <div
              :if={@view.crew == [] and @view.pairs != [] and @view.confirmed?}
              style="padding: 14px 16px; border-top: 1px solid var(--border-faint); display: flex; align-items: center; gap: 12px;"
            >
              <button
                type="button"
                class="btn btn-primary"
                phx-click="assign"
                title="Each booking is checked again as it is made: the qualification, its date, and every day of the window free."
                id="assign"
              >
                Assign {pair_first_names(Enum.at(@view.pairs, @pair))}
              </button>
              <span class="cap">Sales sees the crew on the order.</span>
            </div>
            <div
              :if={@view.crew != []}
              style="padding: 14px 16px 16px; border-top: 1px solid var(--border-faint); display: flex; align-items: flex-start; gap: 14px;"
              id="crew-booked"
            >
              <div class={["kit-disc", @booked && "pulse-once"]}>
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
                  <path class={@booked && "check-draw"} d="M20 6 9 17l-5-5"></path>
                </svg>
              </div>
              <div
                class="in"
                style="--i: 1; display: flex; flex-direction: column; gap: 2px; min-width: 0; flex: 1;"
              >
                <span class="h4">Crew booked</span>
                <span class="t2">
                  {Format.and_list(Enum.map(@view.crew, & &1.installer_name))} {if length(@view.crew) ==
                                                                                     1,
                                                                                   do: "is",
                                                                                   else: "are"} on {@view.order.order_reference} for {Format.range(
                    @view.window_from,
                    @view.window_to,
                    year: true
                  )}.
                </span>
                <div style="display: flex; gap: 8px; margin-top: 10px;">
                  <.link navigate={~p"/schedule"} class="btn btn-primary btn-sm">Open the schedule</.link>
                  <button
                    :for={member <- @view.crew}
                    type="button"
                    class="btn btn-ghost btn-sm"
                    phx-click="release"
                    phx-value-installer={member.installer_id}
                    id={"release-#{member.installer_id}"}
                  >
                    Release {Format.first_name(member.installer_name)}
                  </button>
                </div>
              </div>
            </div>
            <p :if={@refusal} class="err" style="padding: 0 16px 14px;" id="refusal">
              {refusal(@refusal, @view)}
            </p>
          </section>
        </div>
      </div>
    </div>
    """
  end

  attr :row, :map, required: true
  attr :view, :map, required: true

  defp able(assigns) do
    ~H"""
    <div
      class="crew-row rank"
      style={"--from: #{@row.from}px; --i: #{@row.i};"}
      id={"installer-#{@row.installer.installer_id}"}
    >
      <span class="num t3">{@row.rank}</span>
      <span style="display: flex; align-items: center; gap: 10px; min-width: 0;">
        <span class="avatar avatar-sm">{initials(@row.installer.installer_name)}</span>
        <span style="display: flex; flex-direction: column; min-width: 0;">
          <span class="h4">{@row.installer.installer_name}</span><span class="cap">{base(
            @row.installer
          )}</span>
        </span>
      </span>
      <span class="state" title={valid_tip(@row.installer, @view)}>
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20 6 9 17l-5-5"></path></svg>{can(
          @row.installer,
          @view
        )}
      </span>
      <span></span>
    </div>
    """
  end

  attr :row, :map, required: true
  attr :view, :map, required: true
  attr :open?, :boolean, default: false
  attr :renewing?, :boolean, default: false

  defp unable(assigns) do
    assigns = assign(assigns, :installer, assigns.row.installer)

    ~H"""
    <button
      type="button"
      class="crew-row rank"
      style={"--from: #{@row.from}px; --i: #{@row.i}; #{if @open?, do: "background: var(--surface-2);"}"}
      phx-click="toggle"
      phx-value-installer={@installer.installer_id}
      aria-expanded={to_string(@open?)}
      id={"installer-#{@installer.installer_id}"}
    >
      <span class="num t3"></span>
      <span style="display: flex; align-items: center; gap: 10px; min-width: 0;">
        <span class="avatar avatar-sm" style="opacity: 0.7;">{initials(@installer.installer_name)}</span>
        <span style="display: flex; flex-direction: column; min-width: 0;">
          <span class="h4" style="color: var(--text-secondary);">{@installer.installer_name}</span><span class="cap">{base(
            @installer
          )}</span>
        </span>
      </span>
      <span class="state state-err" title={off_tip(@installer, @view)}>
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M18 6 6 18M6 6l12 12"></path></svg>{off(
          @installer,
          @view
        )}
      </span>
      <svg
        width="14"
        height="14"
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        stroke-width="1.5"
        stroke-linejoin="miter"
        aria-hidden="true"
        style={"flex: none; color: var(--text-tertiary); transition: transform 300ms cubic-bezier(0.2,0.7,0.2,1); transform: rotate(#{if @open?, do: "180deg", else: "0deg"});"}
      >
        <path d="m6 9 6 6 6-6"></path>
      </svg>
    </button>
    <div class={["expand", @open? && "open"]} id={"why-#{@installer.installer_id}"}>
      <div>
        <div style="padding: 10px 16px 14px 42px; border-bottom: 1px solid var(--border-faint); background: var(--surface-2); display: flex; flex-direction: column; gap: 10px;">
          <p
            style="line-height: 1.5; color: var(--text-primary); max-width: 62ch;"
            title={more(@installer)}
          >
            {why(@installer, @view)}
          </p>
          <.certificate_line
            :if={@installer.fit == :qualification_expires}
            installer={@installer}
            view={@view}
          />
          <div
            :if={@installer.fit == :qualification_expires}
            style="display: flex; align-items: center; gap: 12px;"
          >
            <span class="t2">Renew it and {Format.first_name(@installer.installer_name)} is back in.</span>
            <button
              :if={!@renewing?}
              type="button"
              class="btn btn-secondary btn-sm"
              style="margin-left: auto;"
              phx-click="renew"
              phx-value-installer={@installer.installer_id}
              id={"renew-#{@installer.installer_id}"}
            >
              Record a renewal
            </button>
          </div>
          <.form
            :if={@renewing?}
            for={%{}}
            as={:renewal}
            phx-submit="record"
            id={"renewal-#{@installer.installer_id}"}
            class="fade"
            style="display: flex; gap: 10px; align-items: flex-end;"
          >
            <input type="hidden" name="installer" value={@installer.installer_id} />
            <input type="hidden" name="renewal[code]" value={expiring_code(@installer, @view)} />
            <FieldComponents.date_field
              label="Valid until"
              name="renewal[valid_until]"
              value={Date.add(@view.window_to, 365)}
              id={"renewal-#{@installer.installer_id}-until"}
              style="flex: 1;"
            />
            <button type="submit" class="btn btn-primary btn-sm" style="height: 36px;">Record the renewal</button>
          </.form>
        </div>
      </div>
    </div>
    """
  end

  attr :installer, :map, required: true
  attr :view, :map, required: true

  @doc """
  The certificate's end, the weeks without it, and the job, on one line of dates. No two labels
  meet, however near the end is to the job: the weeks between say so in full where they fit,
  as "1 week" where only that fits, and not at all otherwise (the field's own width decides,
  `.cert-fit`); the end's day goes left of its mark when the job's days leave it no room
  (`.cert-ends`); and when the certificate ends once the job has begun, the job's days go up
  beside "this job".
  """
  def certificate_line(assigns) do
    ends = assigns.installer.valid_until
    window_from = assigns.view.window_from
    from = Enum.min([Date.add(ends, -5), Date.add(window_from, -3)], Date)
    to = Date.add(assigns.view.window_to, 7)
    span = max(Date.diff(to, from), 1)
    pct = fn day -> Float.round(Date.diff(day, from) * 100 / span, 1) end
    month = Date.beginning_of_month(Date.add(Date.end_of_month(ends), 1))
    name = certificate_name(assigns.installer, assigns.view)
    weeks = div(Date.diff(window_from, ends), 7)

    assigns =
      assign(assigns,
        ends: ends,
        name: name,
        # The labels are 10 px monospace: 6 px a character, and a gap after the name.
        name_w: String.length(name) * 6 + 8,
        range: Format.short_range(window_from, assigns.view.window_to),
        end_x: pct.(ends),
        job_x: pct.(window_from),
        job_w: Float.round(pct.(assigns.view.window_to) - pct.(window_from) + 100 / span, 1),
        month_x: pct.(month),
        month: Format.month(month),
        weeks: weeks,
        after_start: Date.compare(ends, window_from) != :lt
      )

    ~H"""
    <div
      style={"position: relative; height: 56px; margin: 2px 8px 0 0; --e: #{@end_x}%; --j: #{@job_x}%; --name: #{@name_w}px;"}
      role="img"
      aria-label={"Certificate ends #{Format.day_year(@ends)}; the job runs #{Format.short_range(@view.window_from, @view.window_to)}"}
      id={"certificate-#{@installer.installer_id}"}
    >
      <div
        class="hatch-err"
        style="position: absolute; left: var(--e); right: 0; top: 22px; height: 10px; border-radius: 0 3px 3px 0; opacity: 0.8;"
      >
      </div>
      <div
        class="grow-x"
        style="position: absolute; left: 0; width: var(--e); top: 22px; height: 10px; border-radius: 3px 0 0 3px; background: var(--load-3); --i: 2;"
      >
      </div>
      <div style="position: absolute; left: var(--e); top: 16px; width: 2px; height: 22px; background: var(--error-ink);">
      </div>
      <div
        class="grow-x"
        style={"position: absolute; left: var(--j); width: #{@job_w}%; top: 19px; height: 16px; border-radius: 4px; background: var(--accent-mark); box-shadow: 0 0 0 2px var(--surface-2); --i: 6;"}
      >
      </div>
      <span
        class="num"
        style="position: absolute; left: 0; top: 0; font-size: 10px; color: var(--text-secondary); white-space: nowrap;"
      >{@name}</span>
      <span
        :if={@weeks > 0}
        class={"num cert-fit cert-fit-#{min(String.length(gap_text(@weeks)), 37)}"}
        style="position: absolute; left: max(calc(var(--e) + 6px), var(--name)); right: calc(100% - var(--j) + 8px); top: 0; font-size: 10px; color: var(--text-tertiary);"
        data-gap
      ><span class="fit-long">{gap_text(@weeks)}</span><span class="fit-short">{Format.plural(
        @weeks,
        "week",
        "weeks"
      )}</span></span>
      <span
        class="num"
        style={"position: absolute; left: min(max(var(--j), var(--name)), calc(100% - #{label_w("this job" <> if(@after_start, do: " · " <> @range, else: ""))}px)); top: 0; font-size: 10px; color: var(--text-primary); white-space: nowrap;"}
        data-job
      >this job<span :if={@after_start} style="color: var(--text-secondary);"> · {Format.short_range(
        @view.window_from,
        @view.window_to
      )}</span></span>
      <span
        :if={@after_start}
        class="num err"
        style="position: absolute; left: calc(var(--e) + 6px); top: 40px; font-size: 10px; white-space: nowrap;"
        data-ends
      >ends {Format.day(@ends)}</span>
      <span
        :if={!@after_start}
        class="cert-ends"
        style="position: absolute; left: calc(var(--e) + 6px); right: calc(100% - var(--j) + 6px); top: 40px; height: 12px;"
      ><span class="num err" style="font-size: 10px; white-space: nowrap;" data-ends>ends {Format.day(
        @ends
      )}</span></span>
      <span
        :if={!@after_start}
        class="num"
        style={"position: absolute; left: min(var(--j), calc(100% - #{label_w(@range)}px)); top: 40px; font-size: 10px; color: var(--text-secondary); white-space: nowrap;"}
        data-range
      >{@range}</span>
      <span
        :if={@month_x > @end_x + 25 and @month_x < @job_x - 8}
        class="num t3"
        style={"position: absolute; left: #{@month_x}%; top: 40px; font-size: 10px;"}
      >{@month}</span>
    </div>
    """
  end

  # A label's width: 10 px monospace, 6 px a character.
  defp label_w(text), do: String.length(text) * 6

  # The weeks between, in full: 34 characters and more, the widths `.cert-fit-34` to `-37` allow.
  defp gap_text(weeks), do: "#{Format.plural(weeks, "week", "weeks")} without a valid certificate"

  # Each installer in rank, the ones who can take the job first, with how far it slides from
  # its alphabetical place.
  defp rows(installers) do
    {able, unable} = Enum.split_with(installers, &(&1.fit in [:suitable, :on_the_crew]))
    able = Enum.sort_by(able, &(&1.fit != :on_the_crew))
    alphabetical = installers |> Enum.map(& &1.installer_name) |> Enum.sort()
    divided = length(able)

    (Enum.map(able, &{&1, true}) ++ Enum.map(unable, &{&1, false}))
    |> Enum.with_index()
    |> Enum.map(fn {{installer, able?}, index} ->
      final = index * @pitch + if(index >= divided, do: @divider, else: 0)
      alpha = Enum.find_index(alphabetical, &(&1 == installer.installer_name))

      %{
        installer: installer,
        able: able?,
        rank: if(able?, do: Integer.to_string(index + 1), else: ""),
        i: index,
        from: alpha * @pitch - final,
        divider: index == divided and unable != []
      }
    end)
  end

  # Once a crew is booked, the pair shown is the crew; before, the pairs suggested.
  defp pairs_shown(%{crew: [], pairs: pairs}), do: pairs

  defp pairs_shown(view) do
    booked = Enum.filter(view.installers, &(&1.fit == :on_the_crew))

    if length(booked) == 2,
      do: [%{installers: booked, in_region: Enum.count(booked, & &1.in_region), back: 0, rank: 0}],
      else: view.pairs
  end

  defp base(installer) do
    case Geography.home(installer.installer_name) do
      nil -> Orders.region(installer.region)
      home -> "#{home} · #{Orders.region(installer.region)}"
    end
  end

  defp homes(pair) do
    homes = pair.installers |> Enum.map(&Geography.home(&1.installer_name))
    if Enum.any?(homes, &is_nil/1), do: nil, else: homes |> Enum.uniq() |> Format.and_list()
  end

  # Where the order stands among those waiting for a crew, the earliest window first.
  defp waiting_position(%{order: order, waiting: waiting}) do
    case Enum.find_index(waiting, &(&1.order_id == order.order_id)) do
      nil when waiting == [] -> "None waiting for a crew"
      nil -> "#{length(waiting)} waiting for a crew"
      i -> "#{i + 1} of #{length(waiting)} waiting for a crew"
    end
  end

  attr :view, :map, default: nil
  attr :error, :any, default: nil

  @doc "The orders waiting for a crew, the earliest window first, each opening its booking page."
  def waiting(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <FieldComponents.failed>
        The orders waiting for a crew could not be read just now.
      </FieldComponents.failed>
    </div>
    """
  end

  def waiting(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def waiting(assigns) do
    assigns =
      assign(
        assigns,
        :cols,
        "grid-template-columns: 58px minmax(0, 1fr) 72px 132px 56px 84px;"
      )

    ~H"""
    <div class="content" style="gap: 16px;">
      <div class="head in" style="--i: 0;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">Orders waiting for a crew</h1>
          <p class="sub">
            Each confirmed window with no crew booked yet, the earliest first. Open one to book its pair.
          </p>
        </div>
      </div>
      <section
        class="card in"
        style="--i: 1; display: flex; flex-direction: column; overflow: hidden;"
        aria-label="Orders waiting for a crew"
        id="waiting-for-crew"
      >
        <div
          class="kit-row"
          style={"#{@cols} height: 30px; font-family: var(--mono); font-size: 11px; letter-spacing: 0.08em; text-transform: uppercase; color: var(--text-tertiary);"}
        >
          <span>Order</span><span>Customer · site</span><span>Region</span><span>Window</span><span style="text-align: right;">Crew h</span><span
            style="text-align: right;"
            title="Working days until the window opens"
          >Starts in</span>
        </div>
        <.link
          :for={{order, i} <- Enum.with_index(@view.orders)}
          navigate={~p"/orders/#{order.order_reference}/crew"}
          class="kit-row in"
          style={"#{@cols} --i: #{i + 2};"}
          id={"waiting-#{order.order_reference}"}
        >
          <span class="num strong">{order.order_reference}</span>
          <span class="kit-cut" title={"#{order.customer_name} · #{Sites.long(order)}"}>
            <span style="color: var(--text-primary);">{order.customer_name}</span>
            · {Sites.short(order.site_address)}
          </span>
          <span>{Orders.region(order.region)}</span>
          <span>{Format.short_range(order.confirmed_from, order.confirmed_to)}</span>
          <span class="num" style="text-align: right;">{Orders.crew_hours(order.install_minutes)}</span>
          <span style="text-align: right;">{starts_in(order.confirmed_from, @view.today)}</span>
        </.link>
        <p :if={@view.orders == []} class="cap fade" style="padding: 18px;" id="crews-empty">
          Every confirmed window has its crew.
          <.link navigate={~p"/schedule"} class="home-link">Schedule</.link>
        </p>
      </section>
    </div>
    """
  end

  # Working days from today to the window's first day.
  defp starts_in(from, today) do
    case Date.compare(from, today) do
      :gt ->
        Format.plural(
          length(FieldService.WorkingDays.between(Date.add(today, 1), from)),
          "day",
          "days"
        )

      :eq ->
        "today"

      :lt ->
        "started"
    end
  end

  defp region(%{region: nil}), do: ""
  defp region(order), do: ", #{Orders.region(order.region)}"

  defp confirmed_when(%{order: %{window_confirmed_at: nil}}), do: "not confirmed yet"

  defp confirmed_when(%{order: order, now: now}) do
    at = order.window_confirmed_at

    if Format.local_day(at) == Format.local_day(now),
      do: "confirmed today at #{Format.clock(at)}",
      else: "confirmed #{Format.day(Format.local_day(at))}"
  end

  defp suitable_line(view) do
    able = Enum.filter(view.installers, &(&1.fit in [:suitable, :on_the_crew]))
    local = Enum.count(able, & &1.in_region)

    where =
      if view.order.region,
        do: " · #{local} of them in the #{Orders.region(view.order.region)}",
        else: ""

    "#{length(able)} of #{length(view.installers)} can take it#{where}"
  end

  defp can_tip(view) do
    "Holds #{a_certificate(view.order.required_qualifications)} valid through #{Format.day(view.window_to)}, and free every day of the window"
  end

  defp a_certificate(codes), do: "a #{Orders.trade(codes)} certificate"

  defp valid_tip(installer, view) do
    codes = Enum.map_join(view.order.required_qualifications, ", ", &Orders.qualification/1)
    "#{codes}, valid to #{format_until(installer.valid_until)}"
  end

  defp can(%{fit: :on_the_crew}, _view), do: "On the crew"

  defp can(installer, view) do
    days = length(view.working_days)

    if installer.back_from_leave,
      do: "Free, back from leave #{Format.day_month(installer.back_from_leave)}",
      else: "Free all #{days} days"
  end

  defp off(%{fit: :qualification_expires} = i, _view),
    do: "Certificate ends #{Format.day_month(i.valid_until)}"

  defp off(%{fit: :missing_qualification}, view),
    do: "Not a #{Orders.trade(view.order.required_qualifications)} installer"

  defp off(%{fit: :unavailable}, _view), do: "Away in the window"

  defp off(%{fit: :booked} = i, _view),
    do: "Booked on #{i.conflict_order_reference || "another order"}"

  defp off(_installer, _view), do: "Cannot take it"

  defp off_tip(installer, view) do
    held =
      Enum.map_join(
        installer.qualifications,
        " and ",
        &"#{Orders.qualification(&1.code)} until #{Format.day_year(&1.valid_until)}"
      )

    booked =
      if installer.conflict_order_reference,
        do: "; booked on #{installer.conflict_order_reference}, #{conflict_range(installer)}",
        else: ""

    free =
      if installer.free and installer.available,
        do: "; free all #{length(view.working_days)} days of the window",
        else: ""

    held <> booked <> free
  end

  defp why(%{fit: :qualification_expires} = i, view) do
    weeks = div(Date.diff(view.window_from, i.valid_until), 7)
    others = Enum.reject(i.qualifications, &(&1.code in view.order.required_qualifications))
    first = Format.first_name(i.installer_name)

    rest =
      if others == [],
        do: ", and #{first} holds no other qualification.",
        else:
          "; #{first} also holds #{Format.and_list(Enum.map(others, &String.downcase(Orders.qualification(&1.code))))}."

    "#{first}'s #{Orders.trade(view.order.required_qualifications)} certificate ends #{Format.day(i.valid_until)}, #{Format.plural(weeks, "week", "weeks")} before this job#{rest}"
  end

  defp why(%{fit: :missing_qualification} = i, view) do
    held =
      i.qualifications
      |> Enum.map(&String.downcase(Orders.qualification(&1.code)))
      |> Format.and_list()

    first = Format.first_name(i.installer_name)
    holds = if held == "", do: "#{first} holds no qualification", else: "#{first} holds #{held}"

    booked =
      if i.conflict_order_reference,
        do: ", and is booked on #{i.conflict_order_reference}, #{conflict_range(i)}",
        else: ""

    "#{holds}, not #{Orders.trade(view.order.required_qualifications)}#{booked}."
  end

  defp why(%{fit: :booked} = i, _view),
    do:
      "#{Format.first_name(i.installer_name)} is booked on #{i.conflict_order_reference}, #{conflict_range(i)}, which takes days of this window."

  defp why(%{fit: :unavailable} = i, _view),
    do: "#{Format.first_name(i.installer_name)} cannot work on some days of this window."

  defp why(i, _view), do: "#{Format.first_name(i.installer_name)} cannot take this job."

  defp more(%{fit: :qualification_expires} = i),
    do:
      "Record #{Format.first_name(i.installer_name)}'s renewal and they are back in, for this job and every job after that needs it."

  defp more(_installer), do: ""

  defp conflict_range(%{conflict_from: %Date{} = from, conflict_to: %Date{} = to}),
    do: Format.short_range(from, to)

  defp conflict_range(_installer), do: "in the window"

  defp certificate_name(installer, view) do
    code = expiring_code(installer, view)

    "#{Orders.qualification(code)} certificate"
    |> String.replace(" installer certificate", " certificate")
  end

  defp expiring_code(installer, view) do
    installer.qualifications
    |> Enum.filter(&(&1.code in view.order.required_qualifications))
    |> Enum.min_by(& &1.valid_until, Date, fn ->
      %{code: hd(view.order.required_qualifications)}
    end)
    |> Map.get(:code)
  end

  defp format_until(nil), do: "–"
  defp format_until(date), do: Format.day_year(date) |> String.split(" ", parts: 2) |> List.last()

  defp pair_style(true),
    do: "background: var(--surface-3); border: 1px solid var(--border-strong);"

  defp pair_style(false), do: "background: transparent; border: 1px solid var(--border-faint);"

  defp radio_style(on?) do
    "width: 14px; height: 14px; margin-top: 3px; border-radius: 50%; border: 1.5px solid #{if on?, do: "var(--text-primary)", else: "var(--border-strong)"}; box-shadow: inset 0 0 0 3px var(--surface-3); background: #{if on?, do: "var(--accent-mark)", else: "transparent"};"
  end

  defp pair_meta(pair) do
    dates = Enum.map_join(pair.installers, " and ", &format_until(&1.valid_until))
    "Certificates valid to #{dates}"
  end

  defp pair_line(%{installers: [a | _] = installers, in_region: 2} = pair, view) do
    back = Enum.find(installers, & &1.back_from_leave)
    homes = homes(pair)
    region = Orders.region(a.region)
    days = length(view.working_days)

    cond do
      back ->
        "Both #{region}; #{Format.first_name(back.installer_name)} is back from leave on #{Format.day(back.back_from_leave)}."

      homes ->
        "Both #{region}, from #{homes}, and free all #{days} days."

      true ->
        "Both #{region}, and free all #{days} days."
    end
  end

  defp pair_line(%{installers: [a, b], in_region: 0} = pair, view) do
    nights = Format.plural(nights(view.working_days), "night", "nights")

    cond do
      homes = homes(pair) ->
        "From #{homes}: #{nights} away each."

      a.region == b.region ->
        "Both #{Orders.region(a.region)}: #{nights} away each."

      true ->
        "From the #{Orders.region(a.region)} and the #{Orders.region(b.region)}: #{nights} away each."
    end
  end

  defp pair_line(%{installers: [a, b]}, view),
    do:
      "From the #{Orders.region(a.region)} and the #{Orders.region(b.region)}: free all #{length(view.working_days)} days."

  # The nights a crew stays away for the window's working days: home at each weekend.
  defp nights(days) do
    days
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.count(fn [day, next] -> Date.diff(next, day) == 1 end)
  end

  defp pair_first_names(nil), do: ""

  defp pair_first_names(pair),
    do: pair.installers |> Enum.map(&Format.first_name(&1.installer_name)) |> Format.and_list()

  defp closest(view) do
    case Enum.find(view.installers, &(&1.fit in [:booked, :unavailable])) do
      nil -> ""
      i -> " The closest: #{i.installer_name}, #{off(i, view) |> String.downcase()}."
    end
  end

  defp initials(name) do
    parts = String.split(name, " ", trim: true)
    String.upcase(String.first(List.first(parts)) <> String.first(List.last(parts)))
  end

  defp refusal({installer_id, %EhosContract.Rejection{invariant: invariant}}, view) do
    name =
      Enum.find_value(
        view.installers,
        "That installer",
        &(&1.installer_id == installer_id && &1.installer_name)
      )

    case invariant do
      :free_in_the_window ->
        "#{name} is booked on another order in this window: the first of the pair stays booked."

      :holds_every_qualification ->
        "#{name} no longer holds every qualification this job needs: the first of the pair stays booked."

      :available_in_the_window ->
        "#{name} cannot work on a day of this window: the first of the pair stays booked."

      :crew_for_a_confirmed_window ->
        "The window is not confirmed yet: answer the order in the inbox first."

      :on_the_crew_once ->
        "#{name} is on this crew already."

      other ->
        "#{name} could not be booked: #{Phoenix.Naming.humanize(other) |> String.downcase()}."
    end
  end

  defp refusal({_id, :missing_capability}, _view), do: "Only a planner books crews."
  defp refusal(_refusal, _view), do: "That could not be done just now. Try again."
end
