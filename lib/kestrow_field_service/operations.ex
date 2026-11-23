defmodule KestrowFieldService.Operations do
  @moduledoc """
  The operations dashboard's reads: the record of each past week (`KestrowFieldService.Record`,
  the demo's history for the twelve weeks before 23 November 2026), the crews' utilisation week by
  week back and ahead (`Planning.utilisation_by_week/3`), fire door capacity ahead
  (`Planning.crew_capacity/3`) for the decisions of the week, the firm weeks' load
  (`Planning.installer_load/3`) to say why one runs low, and the board and roster for where the
  open orders stand and what is at risk. Read as the person signed in: only a planner may ask
  them all.

  `range` is `:long`, twelve weeks back and six ahead, or `:short`, four back and two ahead;
  `region` keeps the orders of one region.
  """

  alias EhOsContract.Actor
  alias KestrowFieldService.{Ask, Clock, DemoHistory, Planning, Record}

  @doc "The dashboard now, over `range` and of `region` (nil for every region)."
  @spec view(Actor.t(), :long | :short, atom() | nil) :: {:ok, map()} | {:error, term()}
  def view(%Actor{} = actor, range \\ :long, region \\ nil) do
    now = Clock.current().now()
    today = DateTime.to_date(now)
    this_week = Record.monday(today)
    {back, ahead} = if range == :short, do: {4, 2}, else: {12, 6}
    first = Date.add(this_week, -7 * back)
    last = Date.add(this_week, 7 * ahead + 4)
    firm = Date.add(this_week, 7)

    with {:ok, all} <- Ask.board(actor),
         board = Enum.filter(all, &(region == nil or &1.region == region)),
         {:ok, record} <- Record.weeks(actor, board, today, back),
         {:ok, utilisation} <- Planning.utilisation_by_week(actor, first, last),
         {:ok, capacity} <- Planning.crew_capacity(actor, firm, ahead),
         {:ok, load} <- Planning.installer_load(actor, firm, Date.add(firm, 11)),
         {:ok, roster} <- Ask.query(actor, "installers") do
      {:ok,
       %{
         now: now,
         today: today,
         this_week: this_week,
         range: range,
         region: region,
         back: back,
         record: record,
         utilisation: Enum.map(utilisation, &with_history/1),
         capacity: for(week <- capacity, week.qualifications == [:fire_door_installer], do: week),
         load: load,
         board: board,
         roster: roster
       }}
    end
  end

  # A week of the demo's history draws the fixture's share booked.
  defp with_history(week) do
    case DemoHistory.week(week.week_of) do
      nil ->
        Map.put(week, :demo?, false)

      demo ->
        %{week | booked_share: demo.booked_share / 100, soft_share: 0.0} |> Map.put(:demo?, true)
    end
  end
end
