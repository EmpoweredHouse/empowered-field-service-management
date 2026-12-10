defmodule FieldServiceWeb.OrderComponents do
  @moduledoc """
  The order detail as the design draws it: the stage strip, the window and crew, the lines with
  their spec and the kit in one line, and the feed from site and office.
  """
  use FieldServiceWeb, :html

  alias FieldServiceWeb.{FieldComponents, Format, History, Icons, Orders, Reschedule, Sites}

  attr :view, :map, default: nil
  attr :error, :any, default: nil
  attr :reference, :string, required: true
  attr :filter, :atom, default: :all
  attr :open, :any, required: true
  attr :rescheduling, :map, default: nil
  attr :refusal, :string, default: nil

  def page(%{error: :not_found} = assigns) do
    ~H"""
    <div class="content">
      <div style="max-width: 520px;" id="not-found">
        <EhosDesign.Components.outcome kind={:error} title={"No order #{@reference}"}>
          The board has no order of that number. New orders from Sales appear in the inbox.
        </EhosDesign.Components.outcome>
      </div>
    </div>
    """
  end

  def page(%{view: nil, error: error} = assigns) when error != nil do
    ~H"""
    <div class="content">
      <FieldComponents.failed>The order could not be read just now.</FieldComponents.failed>
    </div>
    """
  end

  def page(%{view: nil} = assigns), do: ~H|<div class="content"></div>|

  def page(assigns) do
    assigns =
      assign(assigns,
        order: assigns.view.order,
        stages: History.stages(assigns.view),
        feed: History.feed(assigns.view)
      )

    ~H"""
    <div class="content" style="gap: 16px;">
      <div class="head in" style="--i: 0; position: relative; z-index: 3;">
        <div style="display: flex; flex-direction: column; gap: 6px;">
          <h1 class="title">{@order.customer_name}</h1>
          <p class="sub" style="display: flex; align-items: center; gap: 6px;">
            <Icons.icon name={:pin} size={14} />{Sites.long(@order)}<span class="t3">{source(@order)}</span>
          </p>
        </div>
        <div class="head-right" style="position: relative;">
          <.link
            navigate={~p"/orders/#{@order.order_reference}/timeline"}
            class="btn btn-secondary btn-sm"
          >Timeline</.link>
          <button
            :if={@order.status in [:window_confirmed, :on_site, :site_not_ready]}
            type="button"
            class="btn btn-ghost btn-sm"
            phx-click="reschedule_open"
            id="reschedule-open"
          >
            Reschedule
          </button>
          <Reschedule.popover :if={@rescheduling} params={@rescheduling} refusal={@refusal} />
        </div>
      </div>

      <section
        class="card in"
        style="--i: 1; padding: 14px 20px 14px;"
        aria-label="Stage progress"
        id="stages"
      >
        <div style="display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); gap: 0;">
          <div
            :for={{stage, i} <- Enum.with_index(@stages)}
            style="display: flex; flex-direction: column; gap: 6px; padding-right: 12px;"
          >
            <div style="display: flex; align-items: center; height: 14px;">
              <span style={node_style(stage.state)}></span>
              <span class="grow-x" style={"#{line_style(stage, i, length(@stages))} --i: #{i};"}></span>
            </div>
            <div style="display: flex; flex-direction: column; gap: 2px;">
              <span class="strong">{stage.name}</span>
              <span class="num t2">{stage.date}</span>
              <span class="t3" style="line-height: 1.35;"><span
                :if={stage.was}
                style="text-decoration: line-through;"
              >{stage.was}</span>{stage.note}</span>
            </div>
          </div>
        </div>
      </section>

      <div style="flex: 1; min-height: 0; display: grid; grid-template-columns: 480px minmax(0, 1fr); gap: 16px;">
        <div style="display: flex; flex-direction: column; gap: 16px; min-height: 0;">
          <section
            class="card in"
            style="--i: 2; padding: 14px 18px 16px; display: flex; flex-direction: column; gap: 12px;"
            aria-label="Window and crew"
            id="window-and-crew"
          >
            <h2 class="h4">Window and crew</h2>
            <div style="display: flex; align-items: baseline; gap: 10px;">
              <span class="h3">{window_text(@order)}</span>
              <span class="cap">{window_state(@order)} · asked for {Format.range(
                @order.requested_from,
                @order.requested_to
              )}</span>
            </div>
            <div style="display: flex; align-items: center; gap: 10px;">
              <div :if={@order.crew != []} class="avatar-stack">
                <div
                  :for={member <- @order.crew}
                  class="avatar avatar-sm"
                  title={certificate_tip(member, @view)}
                >
                  {initials(member.name)}
                </div>
              </div>
              <span :if={@order.crew != []} class="t2">
                <%= for {member, i} <- Enum.with_index(@order.crew) do %>
                  <span :if={i > 0}>{if i == length(@order.crew) - 1, do: " and ", else: ", "}</span><span title={
                    certificate(member, @view)
                  }>{member.name}</span>
                <% end %>
                <span :if={booked_on(@view)} class="t3"> · booked {booked_on(@view)}</span>
              </span>
              <span :if={@order.crew == []} class="t2">No crew booked yet</span>
              <.link
                :if={@order.status == :window_confirmed or @order.crew != []}
                navigate={~p"/orders/#{@order.order_reference}/crew"}
                class="btn btn-ghost btn-sm"
                style="margin-left: auto;"
              >
                {if @order.crew == [], do: "Book the crew", else: "Change crew"}
              </.link>
            </div>
          </section>

          <section
            class="card in"
            style="--i: 3; display: flex; flex-direction: column; min-height: 0; overflow: hidden; flex: 1;"
            aria-label="Lines and kit"
          >
            <div class="card-head" style="padding: 12px 18px;">
              <h2 class="h4">Lines</h2>
              <span class="cap" style="margin-left: auto;">
                {Orders.quantity(@view.lines)} doorsets ·
                <span class="num">{Orders.crew_hours(@order.install_minutes)}</span>
                crew h · {Format.plural(
                  Orders.crew_days(@order.install_minutes),
                  "working day",
                  "working days"
                )} for 2
              </span>
            </div>
            <div style="min-height: 0; overflow-y: auto;">
              <div
                :for={line <- @view.lines}
                style="padding: 12px 18px; border-bottom: 1px solid var(--border-faint); display: flex; flex-direction: column; gap: 4px;"
                id={"line-#{line.position}"}
              >
                <div style="display: flex; align-items: baseline; gap: 10px;">
                  <span class="strong" style="min-width: 0;">{line.product_label}</span>
                  <span class="num strong" style="margin-left: auto;">× {line.quantity}</span>
                </div>
                <div style="display: flex; align-items: center; gap: 10px;">
                  <span class="t3">{line_meta(line)}</span>
                  <button
                    type="button"
                    class="btn btn-ghost btn-sm"
                    style="margin-left: auto; height: 26px; padding: 0 10px;"
                    phx-click="spec"
                    phx-value-line={line.position}
                    aria-expanded={to_string(MapSet.member?(@open, to_string(line.position)))}
                  >
                    {if MapSet.member?(@open, to_string(line.position)), do: "Hide spec", else: "Spec"}
                  </button>
                </div>
                <div class={["expand", MapSet.member?(@open, to_string(line.position)) && "open"]}>
                  <div>
                    <div style="display: grid; grid-template-columns: 84px minmax(0, 1fr); row-gap: 4px; column-gap: 12px; padding-top: 8px;">
                      <%= for choice <- line.configuration do %>
                        <span class="t3">{attribute(choice.attribute)}</span><span class="t2">{choice.value}</span>
                      <% end %>
                    </div>
                  </div>
                </div>
              </div>
            </div>
            <div
              style="margin-top: auto; display: flex; align-items: center; gap: 12px; padding: 14px 18px; border-top: 1px solid var(--border-faint);"
              id="kit-line"
            >
              <h2 class="h4">Kit</h2>
              <FieldComponents.state :if={@order.kit_status == :ready}>
                {kit_text(@order, @view.kit)}
              </FieldComponents.state>
              <span :if={@order.kit_status != :ready} class="t2">{kit_text(@order, @view.kit)}</span>
              <.link
                navigate={~p"/kitting?#{[kit: @order.order_reference]}"}
                class="home-link"
                style="margin-left: auto;"
              >Open in Kitting</.link>
            </div>
          </section>
        </div>

        <section
          class="card in"
          style="--i: 4; display: flex; flex-direction: column; min-height: 0; overflow: hidden;"
          aria-label="From site and office"
          id="feed"
        >
          <div class="card-head" style="padding: 10px 14px 10px 18px;">
            <h2 class="h4">From site and office</h2>
            <span class="cap">newest first</span>
            <div class="seg" style="margin-left: auto;">
              <button
                type="button"
                class={@filter == :all && "on"}
                phx-click="filter"
                phx-value-filter="all"
                id="feed-all"
              >All</button>
              <button
                type="button"
                class={@filter == :site && "on"}
                phx-click="filter"
                phx-value-filter="site"
                id="feed-site"
              >From site</button>
            </div>
          </div>
          <ol style="list-style: none; margin: 0; padding: 6px 0 0; display: flex; flex-direction: column; min-height: 0; overflow-y: auto; flex: 1;">
            <li
              :for={
                {entry, i} <-
                  @feed |> Enum.filter(&(@filter == :all or &1.site?)) |> Enum.with_index()
              }
              class="fade"
              style={"#{row_style(entry)} --i: #{i};"}
            >
              <div style="display: flex; flex-direction: column; align-items: center; gap: 3px; padding-top: 5px;">
                <span style={mark_style(entry.mark)}></span>
                <span style="width: 1px; flex: 1; background: var(--border-faint);"></span>
              </div>
              <span class="num t3" style="white-space: nowrap;">{Format.stamp(entry.at, " · ")}</span>
              <div style="display: flex; flex-direction: column; gap: 1px; min-width: 0; padding-bottom: 6px;">
                <div style="color: var(--text-primary);">{entry.what}</div>
                <div class="t3">{entry.who}</div>
              </div>
            </li>
            <li
              :if={@filter == :site and not Enum.any?(@feed, & &1.site?)}
              class="cap"
              style="padding: 8px 18px;"
              id="no-reports"
            >
              No reports from site yet. The crew reports here once the window opens.
            </li>
          </ol>
        </section>
      </div>
    </div>
    """
  end

  defp source(%{quote_reference: nil} = order), do: "#{region(order)} · direct order"
  defp source(order), do: "#{region(order)} · from quote #{order.quote_reference}"

  defp region(%{region: nil}), do: ""
  defp region(order), do: "· #{Orders.region(order.region)}"

  defp node_style(:reached),
    do:
      "width: 12px; height: 12px; border-radius: 50%; flex: none; background: var(--text-primary);"

  defp node_style(:now),
    do:
      "width: 14px; height: 14px; border-radius: 50%; flex: none; background: var(--accent-mark); box-shadow: 0 0 0 3px var(--accent-soft);"

  defp node_style(:next),
    do:
      "width: 12px; height: 12px; border-radius: 50%; flex: none; background: var(--surface-1); border: 1.5px solid var(--border-strong);"

  defp line_style(_stage, i, count) when i == count - 1, do: "flex: 1; height: 0;"

  defp line_style(%{state: :reached}, _i, _count),
    do:
      "flex: 1; height: 2px; margin: 0 6px; background: var(--text-primary); transform-origin: left center;"

  defp line_style(_stage, _i, _count),
    do:
      "flex: 1; height: 1px; margin: 0 6px; background: var(--border-strong); transform-origin: left center;"

  defp window_text(%{confirmed_from: %Date{} = from, confirmed_to: to}),
    do: Format.range(from, to)

  defp window_text(%{proposed_from: %Date{} = from, proposed_to: to}), do: Format.range(from, to)
  defp window_text(order), do: Format.range(order.requested_from, order.requested_to)

  defp window_state(%{confirmed_from: %Date{}}), do: "confirmed"
  defp window_state(%{proposed_from: %Date{}}), do: "proposed"
  defp window_state(_order), do: "not answered yet"

  defp certificate(member, view) do
    case Map.get(view.roster, member.installer_id) do
      nil -> member.name
      installer -> qualifications(installer, view.order)
    end
  end

  defp certificate_tip(member, view),
    do:
      "#{member.name} · #{certificate(member, view) |> String.downcase() |> String.capitalize()}"

  defp qualifications(installer, order) do
    installer.qualifications
    |> Enum.filter(&(&1.code in order.required_qualifications))
    |> Enum.map_join(
      ", ",
      &"#{Orders.trade([&1.code]) |> String.capitalize()} certificate to #{Format.day_month(&1.valid_until)} #{&1.valid_until.year}"
    )
  end

  defp booked_on(view) do
    case view.history |> Enum.filter(&(&1.fact == :installer_assigned)) |> List.last() do
      nil -> nil
      fact -> Format.day_month(Format.local_day(fact.occurred_at))
    end
  end

  defp initials(name) do
    parts = String.split(name, " ", trim: true)
    String.upcase(String.first(List.first(parts)) <> String.first(List.last(parts)))
  end

  defp line_meta(line) do
    hours = Float.round(line.install_minutes / 60, 1)
    hours = if hours == trunc(hours), do: trunc(hours), else: hours

    "#{line.install_minutes_per_unit} min each · #{hours} crew h · #{Format.plural(length(line.components), "component", "components")}"
  end

  defp attribute(name), do: name |> String.replace("_", " ") |> String.capitalize()

  defp kit_text(%{kit_status: :ready} = order, kit),
    do: "Kit complete · #{length(kit)} SKUs · ready #{Format.day(order.kit_ready_by)}"

  defp kit_text(order, kit) do
    ready = Enum.count(kit, &(&1.status in [:in_stock, :received]))
    "#{ready} of #{length(kit)} SKUs ready · kit ready by #{Format.day(order.kit_ready_by)}"
  end

  defp row_style(%{site?: true}),
    do:
      "display: grid; grid-template-columns: 12px 140px minmax(0, 1fr); gap: 12px; padding: 6px 8px 0 10px; margin: 0 8px 3px; border-radius: 8px; background: var(--surface-2); box-shadow: inset 0 0 0 1px var(--border-faint);"

  defp row_style(_entry),
    do:
      "display: grid; grid-template-columns: 12px 140px minmax(0, 1fr); gap: 12px; padding: 0 16px 0 18px;"

  defp mark_style(:ring),
    do:
      "width: 9px; height: 9px; border-radius: 50%; flex: none; background: transparent; border: 1.5px solid var(--text-tertiary);"

  defp mark_style(:error), do: dot("var(--error-ink)")
  defp mark_style(:accent), do: dot("var(--accent-mark)")
  defp mark_style(_ink), do: dot("var(--text-primary)")

  defp dot(colour),
    do: "width: 9px; height: 9px; border-radius: 50%; flex: none; background: #{colour};"
end
