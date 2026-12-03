defmodule KestrowFieldService.Fulfilment.OrderStatusQuery do
  @moduledoc """
  `Orders`' `order_status` query: where one order stands, or nil for one never handed over, with
  the name of whoever confirmed its window as EHOS's people give it now.
  """

  use KestrowFieldService.Contracts.Orders, query: :order_status

  alias KestrowFieldService.Fulfilment.OrderProgress

  @impl true
  def order_status(%OrderStatus{order_id: order_id}, _ctx) do
    case EhosContract.Config.fetch!(:repo).get(Row, order_id) do
      nil -> nil
      row -> row |> List.wrap() |> OrderProgress.with_names() |> hd()
    end
  end
end

defmodule KestrowFieldService.Fulfilment.ScheduleBoardQuery do
  @moduledoc "`Orders`' `schedule_board` query: every order, the open ones first, by window."

  use KestrowFieldService.Contracts.Orders, query: :schedule_board

  import Ecto.Query

  alias KestrowFieldService.Fulfilment.OrderProgress

  @impl true
  def schedule_board(%ScheduleBoard{from: from}, _ctx) do
    since = KestrowFieldService.Clock.midnight(from || four_weeks_ago())

    from(r in Row,
      where: is_nil(r.installed_at) or r.installed_at >= ^since,
      order_by: [
        asc: not is_nil(r.installed_at),
        asc_nulls_last: r.confirmed_from,
        asc: r.requested_from,
        asc: r.order_id
      ]
    )
    |> EhosContract.Config.fetch!(:repo).all()
    |> OrderProgress.with_names()
  end

  defp four_weeks_ago, do: Date.add(KestrowFieldService.Clock.current().today(), -28)
end

defmodule KestrowFieldService.Fulfilment.OrderTimelineQuery do
  @moduledoc """
  `Orders`' `order_timeline` query: one order's stages, or every order's, in order. A kit not yet
  complete is planned for the day its open lines can be ready, counted from today.
  """

  use KestrowFieldService.Contracts.Orders, query: :order_timeline

  import Ecto.Query

  alias KestrowFieldService.Clock
  alias KestrowFieldService.Kitting.ReadyBy

  @impl true
  def order_timeline(%OrderTimeline{order_id: order_id, from: from}, _ctx) do
    rows =
      Row
      |> for_order(order_id, from)
      |> order_by([r], [r.order_id, r.position])
      |> EhosContract.Config.fetch!(:repo).all()

    ready = ReadyBy.orders(Enum.map(rows, & &1.order_id), Clock.current().today())
    Enum.map(rows, &kitted(&1, ready))
  end

  # A kit not yet complete is planned for the day its open lines can be ready, counted from today.
  defp kitted(%Row{stage: :kitted, reached_at: nil, order_id: order_id} = row, ready) do
    case Map.fetch(ready, order_id) do
      {:ok, day} -> %{row | planned_at: Enum.max([row.planned_at, Clock.midnight(day)], DateTime)}
      :error -> row
    end
  end

  defp kitted(row, _ready), do: row

  # Without an order: every order not yet installed, and those installed since `from`.
  defp for_order(query, nil, from) do
    since = Clock.midnight(from || Date.add(Clock.current().today(), -28))

    done =
      from(r in Row,
        where: r.stage == ^:installed and not is_nil(r.reached_at) and r.reached_at < ^since,
        select: r.order_id
      )

    where(query, [r], r.order_id not in subquery(done))
  end

  defp for_order(query, order_id, _from), do: where(query, [r], r.order_id == ^order_id)
end

defmodule KestrowFieldService.Fulfilment.EstimateInstallationWindowQuery do
  @moduledoc """
  `Orders`' `estimate_installation_window` query: the estimate
  `KestrowFieldService.Fulfilment.Estimate` computes from the installers' calendar, as of the
  day given or today.
  """

  use KestrowFieldService.Contracts.Orders, query: :estimate_installation_window

  alias KestrowFieldService.{Clock, Domain}
  alias KestrowFieldService.Fulfilment.{CrewCalendar, Estimate}

  @impl true
  def estimate_installation_window(%EstimateInstallationWindow{} = params, _ctx) do
    known = Keyword.keys(Domain.members(:qualification_code))

    request = %{
      required_qualifications:
        Estimate.qualification_codes(params.required_qualifications, known),
      install_hours: params.install_hours,
      parts_lead_days: params.parts_lead_days,
      requested_from: params.requested_from,
      postcode: params.postcode
    }

    answer =
      CrewCalendar.installers(:estimate)
      |> Estimate.estimate(
        request,
        params.as_of || Clock.current().today(),
        CrewCalendar.holds()
      )

    struct(Row, answer)
  end
end

defmodule KestrowFieldService.Fulfilment.SuggestCrewQuery do
  @moduledoc """
  `Orders`' `suggest_crew` query: how each installer fits an order's crew, for its confirmed
  window, or the requested one while none is: the suitable ones first, those of the order's
  region before the others, then the rest, each with what keeps them off. An order never handed
  over has no suggestions.
  """

  use KestrowFieldService.Contracts.Orders, query: :suggest_crew

  alias KestrowFieldService.Fulfilment.{Crew, CrewCalendar, Regions}

  @fits [
    :suitable,
    :qualification_expires,
    :unavailable,
    :booked,
    :missing_qualification,
    :on_the_crew
  ]

  @impl true
  def suggest_crew(%SuggestCrew{order_id: order_id}, _ctx),
    do: suggest(order_id, CrewCalendar.order(order_id))

  defp suggest(_order_id, nil), do: []

  defp suggest(order_id, order) do
    region = Regions.of_postcode(order.postcode)

    rows =
      for installer <- CrewCalendar.installers(:suggestions) do
        conflict = Crew.conflict(installer, order.from, order.to, order_id)

        %Row{
          installer_id: installer.installer_id,
          installer_name: installer.name,
          region: installer.region,
          in_region: installer.region == region,
          fit: Crew.fit(installer, order.required, order.from, order.to, order_id),
          valid_until: Crew.first_expiry(installer, order.required),
          holds_qualifications: Crew.holds?(installer, order.required),
          valid_through_window: Crew.qualified_through?(installer, order.required, order.to),
          available: Crew.available?(installer, order.from, order.to),
          free: conflict == nil
        }
        |> with_conflict(conflict)
      end

    references = rows |> Enum.map(& &1.conflict_order_id) |> Enum.reject(&is_nil/1)
    references = CrewCalendar.references(references)

    rows
    |> Enum.map(&%{&1 | conflict_order_reference: references[&1.conflict_order_id]})
    |> Enum.sort_by(
      &{Enum.find_index(@fits, fn fit -> fit == &1.fit end), not &1.in_region, &1.installer_name}
    )
  end

  defp with_conflict(row, nil), do: row

  defp with_conflict(row, {order_id, {from, to}}),
    do: %{row | conflict_order_id: order_id, conflict_from: from, conflict_to: to}
end

defmodule KestrowFieldService.Fulfilment.OrderNumberingQuery do
  @moduledoc "`Orders`' `order_numbering` query: each series, by its letters."

  use KestrowFieldService.Contracts.Orders, query: :order_numbering

  import Ecto.Query

  @impl true
  def order_numbering(%OrderNumbering{}, _ctx),
    do: EhosContract.Config.fetch!(:repo).all(from(r in Row, order_by: r.series))
end

defmodule KestrowFieldService.Fulfilment.OrderLinesQuery do
  @moduledoc "`Orders`' `order_lines` query: one order's lines, in the order Sales sent them."

  use KestrowFieldService.Contracts.Orders, query: :order_lines

  import Ecto.Query

  @impl true
  def order_lines(%OrderLines{order_id: order_id}, _ctx) do
    from(r in Row, where: r.order_id == ^order_id, order_by: r.position)
    |> EhosContract.Config.fetch!(:repo).all()
  end
end

defmodule KestrowFieldService.Fulfilment.OrderHistoryQuery do
  @moduledoc """
  `Orders`' `order_history` query: one order's facts, oldest first, each with the name of the
  person who acted, as EHOS's people give it now (`KestrowFieldService.People`).
  """

  use KestrowFieldService.Contracts.Orders, query: :order_history

  import Ecto.Query

  alias KestrowFieldService.People

  @impl true
  def order_history(%OrderHistory{order_id: order_id}, _ctx) do
    rows =
      from(r in Row, where: r.order_id == ^order_id, order_by: r.position)
      |> EhosContract.Config.fetch!(:repo).all()

    names = People.names(Enum.map(rows, & &1.actor_subject))
    for row <- rows, do: %{row | actor_name: names[row.actor_subject]}
  end
end
