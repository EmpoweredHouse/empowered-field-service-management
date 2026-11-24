defmodule KestrowFieldService.Seed.Story do
  @moduledoc """
  The sample data: the UI design's demo data, Kestrow & Sons' field service from 19 October to
  25 November 2026. `KestrowFieldService.Seed` records it, and `KestrowFieldService.Seed.Load`
  sends it through `/api`. Each step is a command, the moment the story sends it and the person
  who does (`KestrowFieldService.Seed.Step`), and the steps are in the order of their times.
  England is on UTC from November to March, so a time here is the one the design shows. Every
  name, company, address and id is made up.

  - **The people**: Rachel Hirst plans, Andy Kaye keeps the warehouse, Ruth Ellison hands Sales'
    orders over, and the installers report from site.
  - **Order references start at KO-0080**, and the orders are accepted in their numbers' order:
    KO-0080 to KO-0086 in October, KO-0087 on 2 November, KO-0092 on 12 November, and Sales'
    KQ-0147, KQ-0140 and KQ-0142 become KO-0093 to KO-0095 on 25 November.
  - **Eight installers**, five of the North and three of the Midlands. Priya Nair's fire door
    certificate, the only one she holds, ends on 4 December 2026, so she can be booked on no job
    after it. Everyone is off from Christmas Eve to New Year's Day; Liam O'Connor also on
    30 November and from 21 December, Sam Okafor from 23 December, Tom Ashworth 11–15 January.
  - **Sixteen orders**, KO-0080 to KO-0095, with the design's windows, crews and kits. Fire door
    orders come from Sales quotes; the security doorsets (KO-0080, KO-0084, KO-0092) are direct
    orders, which Rachel takes in. KO-0087's crew found the openings not ready on 16 November,
    so its window moved to 1–3 December, and its crew, free then, stayed on it; KO-0089's crew is on
    site; KO-0088 waits for a crew; KO-0094 has another window proposed; KO-0095 was handed over
    at 13:50 on 25 November, its answer due by 09:50 the next morning, four working hours on.
    Every order is answered in time, so `answer_clock` would record no `answer_overdue`, and the
    seed issues none.
  - **Kits**: the orders Sales handed over on 25 November carry the Sales catalogue's parts; the
    older ones the design's own. Stock is counted on 23 October, so the first orders' kits open
    to order and the next ones' from stock, and again on 25 November, before KO-0093.

  **Two tellings.** `:small` stops at the story's present, 08:40 on 25 November, Sales' own
  present: nothing Sales has not handed over in its seed, so KQ-0147, handed over live, takes
  the next number, KO-0093. `:full` is the whole story, to 15:30, for the design's screens.
  `steps/1` gives either, or the story before any moment.

  **Times move with the day the seed runs** (`shift/2`): each step is stamped its time in the
  story plus how far the present is from now, as Sales' seed moves its own, so the two apps'
  histories meet. The business dates stay: the windows, days off, certificates and expected
  deliveries are the design's. So the move is bounded by what keeps every site report inside its
  window, and a window opens at midnight of its first day, as `installation_window` opens it,
  whatever the move.

  A new policy or process manager takes what the log holds as history, so the seed opens the
  orders' kits and the windows that have begun, and keeps a rescheduled crew, itself, as
  `open_kit` and `installation_window` would: those steps are `by: :reaction`.
  """

  alias KestrowFieldService.Contracts.{Kitting, Orders, Workforce}
  alias KestrowFieldService.Contracts.Kitting.Commands, as: Kit
  alias KestrowFieldService.Contracts.Orders.Commands, as: Order
  alias KestrowFieldService.Contracts.Workforce.Commands, as: Roster
  alias KestrowFieldService.Domain.Values.{Component, ConfigurationChoice, OrderLine}
  alias KestrowFieldService.Fulfilment.OrderNumbers
  alias KestrowFieldService.Kitting.Kit, as: KitLines
  alias KestrowFieldService.Seed.Step

  @first_number 80

  @installers [
    {"dan", "Dan Whitfield", :north,
     [fire_door_installer: ~D[2027-06-30], security_door_installer: ~D[2027-10-31]]},
    {"priya", "Priya Nair", :north, [fire_door_installer: ~D[2026-12-04]]},
    {"tom", "Tom Ashworth", :north,
     [fire_door_installer: ~D[2027-08-31], electrician: ~D[2027-05-31]]},
    {"gareth", "Gareth Lloyd", :north,
     [security_door_installer: ~D[2027-09-30], electrician: ~D[2027-02-19]]},
    {"kasia", "Kasia Nowak", :midlands,
     [fire_door_installer: ~D[2027-10-20], security_door_installer: ~D[2027-07-31]]},
    {"liam", "Liam O'Connor", :midlands,
     [security_door_installer: ~D[2027-11-30], electrician: ~D[2027-06-30]]},
    {"sam", "Sam Okafor", :midlands, [fire_door_installer: ~D[2027-02-12]]},
    {"joe", "Joe Barraclough", :north, [fire_door_installer: ~D[2027-03-15]]}
  ]

  @unavailable [
    {"dan", ~D[2026-12-24], ~D[2027-01-01]},
    {"priya", ~D[2026-12-24], ~D[2027-01-01]},
    {"tom", ~D[2026-12-24], ~D[2027-01-01]},
    {"tom", ~D[2027-01-11], ~D[2027-01-15]},
    {"gareth", ~D[2026-12-24], ~D[2027-01-01]},
    {"kasia", ~D[2026-12-24], ~D[2027-01-01]},
    {"liam", ~D[2026-11-30], ~D[2026-11-30]},
    {"liam", ~D[2026-12-21], ~D[2027-01-01]},
    {"sam", ~D[2026-12-23], ~D[2027-01-01]},
    {"joe", ~D[2026-12-24], ~D[2027-01-01]}
  ]

  # Before the October orders' first kit lines are marked: what the design's kits draw on.
  @stock_october [
    {"DS-FD30S-LEAF", 64},
    {"DS-FRAME-FD30", 51},
    {"DS-HINGE-SS", 410},
    {"DS-CLOSER-OH", 38},
    {"DS-SEAL-SMK", 90},
    {"DS-LEVER-SS", 44},
    {"DS-SEAL-INT", 96},
    {"DS-FRAME-FD60", 40},
    {"DS-HINGE-HD", 120},
    {"DS-PSU-12V", 30},
    {"DS-LOCK-MP5", 30},
    {"DS-CABLE-LOOP", 30},
    {"DS-LOCK-KEY", 20},
    {"DS-SIGN-FD", 50},
    {"DS-FD30-LEAF", 0},
    {"DS-FD60-LEAF", 0},
    {"DS-VIEWER-FR", 0},
    {"DS-SD-LEAF", 0},
    {"DS-SD-FRAME", 0},
    {"DS-ESTRIKE-12V", 0}
  ]

  # As the warehouse counted it on 25 November, before KO-0093 came in.
  @stock_now [
    {"DS-FD30S-LEAF", 64},
    {"DS-FRAME-FD30", 51},
    {"DS-HINGE-SS", 410},
    {"DS-CLOSER-OH", 38},
    {"DS-SEAL-SMK", 90},
    {"DS-LEVER-SS", 44},
    {"DS-CORE-FD60", 0},
    {"DS-VP-FIRE", 0},
    {"DS-LEAF", 0},
    {"DS-HW-PANIC", 0},
    {"DS-CLOSER-CERT", 18},
    {"DS-FRAME-DBL", 15},
    {"DS-HINGE-SET", 180},
    {"DS-SEAL-INT", 96},
    {"DS-FLUSH-BOLT", 40},
    {"DS-FRAME-SGL", 0},
    {"DS-CORE-FD30", 0},
    {"DS-HW-LEVER", 0}
  ]

  @handover ~U[2026-11-25 10:12:00Z]
  @presents %{small: ~U[2026-11-25 08:40:00Z], full: ~U[2026-11-25 15:30:00Z]}

  @doc """
  The people who send the story's steps: their key in a step's `by`, the id the story gives them
  as a person signed in through EHOS, their name, and the role they act in.
  """
  @spec people() :: [%{key: atom(), person_id: String.t(), name: String.t(), role: atom()}]
  def people do
    [
      %{key: :rachel, person_id: person_id(1), name: "Rachel Hirst", role: :planner},
      %{key: :andy, person_id: person_id(2), name: "Andy Kaye", role: :warehouse},
      %{key: :ruth, person_id: person_id(3), name: "Ruth Ellison", role: :sales_coordinator}
    ] ++
      for {{key, name, _region, _held}, index} <- Enum.with_index(@installers, 1) do
        %{
          key: String.to_atom(key),
          person_id: person_id(10 + index),
          name: name,
          role: :installer
        }
      end
  end

  @doc "The story's present in a telling: 08:40 on 25 November for `:small`, 15:30 for `:full`."
  @spec present(:small | :full) :: DateTime.t()
  def present(telling), do: Map.fetch!(@presents, telling)

  @doc """
  How far to move the story's times so that its present is `now`, in microseconds, within the
  bounds that keep every site report on a day of its window (`shift_bounds/1`).
  """
  @spec shift(:small | :full, DateTime.t()) :: integer()
  def shift(telling, now) do
    {earliest, latest} = shift_bounds(steps(telling))
    now |> DateTime.diff(present(telling), :microsecond) |> max(earliest) |> min(latest)
  end

  @doc """
  The moves that keep each site report of `steps` within its window, its first day's midnight
  to its last day's end: the latest of the earliest and the earliest of the latest.
  """
  @spec shift_bounds([Step.t()]) :: {integer(), integer()}
  def shift_bounds(steps) do
    bounds =
      for {report, {from, to}} <- site_reports(steps) do
        {DateTime.diff(midnight(from), report.at, :microsecond),
         DateTime.diff(midnight(Date.add(to, 1)), report.at, :microsecond) - 1}
      end

    {bounds |> Enum.map(&elem(&1, 0)) |> Enum.max(),
     bounds |> Enum.map(&elem(&1, 1)) |> Enum.min()}
  end

  @doc "Whether a step keeps its time in the story whatever the move: a window opening at midnight."
  @spec fixed?(Step.t()) :: boolean()
  def fixed?(%Step{command: %Order.OpenWindow{}}), do: true
  def fixed?(%Step{}), do: false

  @doc "The whole story's steps, in the order of their times."
  @spec steps() :: [Step.t()]
  def steps do
    [
      step(
        "order-numbers",
        Orders,
        %Order.StartOrderNumbers{series: OrderNumbers.series(), first_number: @first_number},
        ~U[2026-10-19 08:00:00Z],
        :rachel
      )
    ]
    |> Kernel.++(installers(~U[2026-10-19 08:05:00Z]))
    |> Kernel.++(linked(~U[2026-10-19 08:30:00Z]))
    |> Kernel.++(unavailable(~U[2026-10-19 08:40:00Z]))
    |> Kernel.++(stock("23-oct", @stock_october, ~U[2026-10-23 16:00:00Z]))
    |> Kernel.++(Enum.flat_map(80..95, &order/1))
    |> Kernel.++(stock("25-nov", @stock_now, ~U[2026-11-25 08:00:00Z]))
    |> Enum.sort_by(& &1.at, DateTime)
  end

  @doc "The steps of a telling (`:small` or `:full`), or of the whole story before `moment`."
  @spec steps(:small | :full | DateTime.t()) :: [Step.t()]
  def steps(:full), do: steps()
  def steps(:small), do: steps(present(:small))

  def steps(%DateTime{} = moment),
    do: Enum.filter(steps(), &(DateTime.compare(&1.at, moment) == :lt))

  @doc "The id the story gives order KO-00`number`."
  @spec order_id(80..95) :: String.t()
  def order_id(number), do: "8d3c2f60-1a5b-4e7c-b0d9-2c6a#{pad(number, 8)}"

  defp installers(at) do
    @installers
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {{key, name, region, held}, index} ->
      [
        {"installer-#{key}", Workforce,
         %Roster.RegisterInstaller{installer_id: installer_id(index), name: name, region: region}}
        | for(
            {code, valid_until} <- held,
            do:
              {"qualification-#{key}-#{code}", Workforce,
               %Roster.RecordQualification{
                 installer_id: installer_id(index),
                 code: code,
                 valid_until: valid_until
               }}
          )
      ]
    end)
    |> timed(at, 60, :rachel)
  end

  # Each installer is the person who signs in as them, so their reports from site are theirs.
  defp linked(at) do
    for {{key, _name, _region, _held}, index} <- Enum.with_index(@installers, 1) do
      {"person-#{key}", Workforce,
       %Roster.LinkPerson{installer_id: installer_id(index), person_id: person_id(10 + index)}}
    end
    |> timed(at, 30, :rachel)
  end

  defp unavailable(at) do
    for {key, from, to} <- @unavailable do
      {"unavailable-#{key}-#{from}", Workforce,
       %Roster.RecordUnavailability{
         installer_id: installer(key),
         unavailable_from: from,
         unavailable_to: to
       }}
    end
    |> timed(at, 60, :rachel)
  end

  defp stock(moment, counts, at) do
    for {sku, on_hand} <- counts do
      {"stock-#{moment}-#{sku}", Kitting, %Kit.RecordStock{sku: sku, on_hand: on_hand}}
    end
    |> timed(at, 10, :andy)
  end

  # Each order: accepted, its kit opened, then what happened to it, as the design has it.
  defp order(80) do
    accept(
      80,
      nil,
      "Greaves & Holt Ltd",
      "Mansfield Road Business Park, Nottingham",
      "NG5 1AA",
      {~D[2027-01-18], ~D[2027-01-22]},
      [security(8, 360)],
      ~U[2026-10-20 09:20:00Z]
    ) ++
      confirm(80, ~D[2027-01-19], ~D[2027-01-21], ~U[2026-10-20 09:40:00Z]) ++
      crew(80, ["gareth", "liam"], ~U[2026-10-20 09:45:00Z])
  end

  defp order(81) do
    accept(
      81,
      "KQ-0102",
      "Aire Valley Care Group",
      "Rosewood Care Home, Keighley",
      "BD21 3NR",
      {~D[2027-01-11], ~D[2027-01-15]},
      [fd30(20, 180)],
      ~U[2026-10-20 14:05:00Z]
    ) ++
      confirm(81, ~D[2027-01-11], ~D[2027-01-15], ~U[2026-10-20 15:10:00Z]) ++
      crew(81, ["dan", "joe"], ~U[2026-10-20 15:15:00Z])
  end

  # Its FD60 leaves are due on 10 December.
  defp order(82) do
    accept(
      82,
      "KQ-0104",
      "Strutt Street Developments Ltd",
      "Derwent Mill Apartments, Derby",
      "DE1 3GA",
      {~D[2027-01-11], ~D[2027-01-15]},
      [fd60(16, 221)],
      ~U[2026-10-21 10:30:00Z]
    ) ++
      confirm(82, ~D[2027-01-11], ~D[2027-01-15], ~U[2026-10-21 11:45:00Z]) ++
      crew(82, ["kasia", "sam"], ~U[2026-10-21 11:50:00Z]) ++
      ordered(82, ["DS-FD60-LEAF"], ~D[2026-12-10], ~U[2026-11-17 09:10:00Z]) ++
      in_stock(82, skus(fd60(1, 0)) -- ["DS-FD60-LEAF"], ~U[2026-11-17 09:15:00Z])
  end

  # Its FD60 leaves are due on 8 December.
  defp order(83) do
    accept(
      83,
      "KQ-0106",
      "Hockley Yard Developments Ltd",
      "Lace Market Lofts, Nottingham",
      "NG1 1HF",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd60(18, 240)],
      ~U[2026-10-21 13:15:00Z]
    ) ++
      confirm(83, ~D[2026-12-14], ~D[2026-12-18], ~U[2026-10-21 14:20:00Z]) ++
      crew(83, ["kasia", "sam"], ~U[2026-10-21 14:25:00Z]) ++
      ordered(83, ["DS-FD60-LEAF"], ~D[2026-12-08], ~U[2026-11-13 09:30:00Z]) ++
      in_stock(83, skus(fd60(1, 0)) -- ["DS-FD60-LEAF"], ~U[2026-11-13 09:35:00Z])
  end

  # A direct order; its electric strikes came in on 24 November.
  defp order(84) do
    accept(
      84,
      nil,
      "Wincobank Logistics Ltd",
      "Attercliffe Works, Sheffield",
      "S9 2RL",
      {~D[2026-11-30], ~D[2026-12-04]},
      [security(6, 320)],
      ~U[2026-10-22 11:00:00Z]
    ) ++
      confirm(84, ~D[2026-12-01], ~D[2026-12-02], ~U[2026-10-22 11:50:00Z]) ++
      crew(84, ["gareth", "liam"], ~U[2026-10-22 11:55:00Z]) ++
      ordered(
        84,
        ~w(DS-SD-LEAF DS-SD-FRAME DS-ESTRIKE-12V),
        ~D[2026-11-24],
        ~U[2026-11-02 09:00:00Z]
      ) ++
      in_stock(84, ~w(DS-PSU-12V DS-LOCK-MP5 DS-CABLE-LOOP DS-HINGE-HD), ~U[2026-11-02 09:10:00Z]) ++
      received(84, ~w(DS-SD-LEAF DS-SD-FRAME DS-ESTRIKE-12V), ~U[2026-11-24 14:30:00Z])
  end

  defp order(85) do
    accept(
      85,
      "KQ-0108",
      "Moorside Learning Trust",
      "Moorside Primary School, Oldham",
      "OL1 3HD",
      {~D[2026-11-30], ~D[2026-12-04]},
      [fd30(24, 200)],
      ~U[2026-10-26 09:40:00Z]
    ) ++
      confirm(85, ~D[2026-11-30], ~D[2026-12-04], ~U[2026-10-26 10:55:00Z]) ++
      crew(85, ["tom", "priya"], ~U[2026-10-26 11:00:00Z]) ++
      ordered(85, ["DS-FD30-LEAF"], ~D[2026-11-20], ~U[2026-10-27 09:00:00Z]) ++
      in_stock(85, skus(fd30(1, 0)) -- ["DS-FD30-LEAF"], ~U[2026-10-27 09:05:00Z]) ++
      received(85, ["DS-FD30-LEAF"], ~U[2026-11-20 10:00:00Z])
  end

  # Four days for a five-day job: the crew works 8.6 hours a day. Everything is on the shelves.
  defp order(86) do
    accept(
      86,
      "KQ-0113",
      "Peak Edge Housing",
      "Ladybower Court, Chesterfield",
      "S40 1LA",
      {~D[2026-12-07], ~D[2026-12-11]},
      [fd30s(26, 159)],
      ~U[2026-10-29 10:15:00Z]
    ) ++
      confirm(86, ~D[2026-12-07], ~D[2026-12-10], ~U[2026-10-29 11:30:00Z]) ++
      crew(86, ["dan", "joe"], ~U[2026-10-29 11:35:00Z])
  end

  # Booked for 16–18 November; the crew found the openings not ready, and the window moved to
  # 1–3 December, which the crew is free for, so it stays on it.
  defp order(87) do
    accept(
      87,
      "KQ-0121",
      "Trentside Housing Association",
      "Meadow Lane Flats, Nottingham",
      "NG2 3HU",
      {~D[2026-11-16], ~D[2026-11-20]},
      [fd30s_viewer(14, 190), riser(2, 80)],
      ~U[2026-11-02 11:05:00Z]
    ) ++
      confirm(87, ~D[2026-11-16], ~D[2026-11-18], ~U[2026-11-02 13:20:00Z]) ++
      in_stock(87, skus(fd30s_viewer(1, 0)) -- ["DS-VIEWER-FR"], ~U[2026-11-03 08:40:00Z]) ++
      in_stock(87, skus(riser(1, 0)) -- skus(fd30s_viewer(1, 0)), ~U[2026-11-03 08:45:00Z]) ++
      ordered(87, ["DS-VIEWER-FR"], ~D[2026-11-12], ~U[2026-11-03 09:00:00Z]) ++
      crew(87, ["kasia", "sam"], ~U[2026-11-04 09:10:00Z], "first") ++
      received(87, ["DS-VIEWER-FR"], ~U[2026-11-13 14:30:00Z]) ++
      open_window(87, ~D[2026-11-16]) ++
      report(87, "on-site", :on_site, ~U[2026-11-16 07:41:00Z], :kasia) ++
      report(
        87,
        "not-ready",
        {:not_ready, :openings_not_ready},
        ~U[2026-11-16 08:05:00Z],
        :kasia
      ) ++
      [
        step(
          "ko-0087-reschedule",
          Orders,
          %Order.RescheduleWindow{
            order_id: order_id(87),
            window_from: ~D[2026-12-01],
            window_to: ~D[2026-12-03],
            reason: :site_not_ready
          },
          ~U[2026-11-16 09:20:00Z],
          :rachel
        )
      ] ++
      rebook(87, ["kasia", "sam"], ~U[2026-11-16 09:20:01Z])
  end

  # Confirmed, waiting for a crew; its FD60 leaves are due on 9 December.
  defp order(88) do
    accept(
      88,
      "KQ-0124",
      "Ribble Estates Ltd",
      "Lune Street Offices, Preston",
      "PR1 2QA",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd60(10, 240)],
      ~U[2026-11-09 09:30:00Z]
    ) ++
      confirm(88, ~D[2026-12-14], ~D[2026-12-16], ~U[2026-11-09 10:20:00Z]) ++
      ordered(88, ["DS-FD60-LEAF"], ~D[2026-12-09], ~U[2026-11-09 14:00:00Z]) ++
      in_stock(88, skus(fd60(1, 0)) -- ["DS-FD60-LEAF"], ~U[2026-11-09 14:05:00Z])
  end

  # On site since Monday 23 November, 07:52.
  defp order(89) do
    accept(
      89,
      "KQ-0125",
      "Pennine Vale Homes",
      "Ashgrove Court, Huddersfield",
      "HD1 2ES",
      {~D[2026-11-23], ~D[2026-11-27]},
      [fd30s(18, 210)],
      ~U[2026-11-09 11:45:00Z]
    ) ++
      confirm(89, ~D[2026-11-23], ~D[2026-11-27], ~U[2026-11-09 12:30:00Z]) ++
      crew(89, ["tom", "priya"], ~U[2026-11-09 12:35:00Z]) ++
      in_stock(89, skus(fd30s(1, 0)), ~U[2026-11-10 09:00:00Z]) ++
      open_window(89, ~D[2026-11-23]) ++
      report(89, "on-site", :on_site, ~U[2026-11-23 07:52:00Z], :tom)
  end

  # Its FD30 leaves are due on 8 December, a day after the crew starts.
  defp order(90) do
    accept(
      90,
      "KQ-0127",
      "Arden Quarter Student Living",
      "Arden Quarter, Coventry",
      "CV1 5FB",
      {~D[2026-12-07], ~D[2026-12-11]},
      [fd30(22, 180)],
      ~U[2026-11-10 09:10:00Z]
    ) ++
      confirm(90, ~D[2026-12-07], ~D[2026-12-11], ~U[2026-11-10 10:00:00Z]) ++
      crew(90, ["kasia", "sam"], ~U[2026-11-10 10:05:00Z]) ++
      ordered(90, ["DS-FD30-LEAF"], ~D[2026-12-08], ~U[2026-11-10 15:00:00Z]) ++
      in_stock(90, skus(fd30(1, 0)) -- ["DS-FD30-LEAF"], ~U[2026-11-23 09:00:00Z])
  end

  defp order(91) do
    accept(
      91,
      "KQ-0129",
      "Holme Moss Developments",
      "Thornbury Lane Care Home, Bradford",
      "BD3 7AE",
      {~D[2026-11-30], ~D[2026-12-04]},
      [fd30(24, 160)],
      ~U[2026-11-11 13:30:00Z]
    ) ++
      confirm(91, ~D[2026-11-30], ~D[2026-12-04], ~U[2026-11-11 14:40:00Z]) ++
      crew(91, ["dan", "joe"], ~U[2026-11-11 14:45:00Z]) ++
      ordered(91, ["DS-FD30-LEAF"], ~D[2026-11-20], ~U[2026-11-12 09:00:00Z]) ++
      in_stock(91, skus(fd30(1, 0)) -- ["DS-FD30-LEAF"], ~U[2026-11-12 09:05:00Z]) ++
      received(91, ["DS-FD30-LEAF"], ~U[2026-11-20 10:30:00Z])
  end

  # A direct order, received at 10:05 and answered at 11:32; its electric strikes are due on
  # 3 December, a working day before the crew starts.
  defp order(92) do
    accept(
      92,
      nil,
      "Ordsall Quay Developments",
      "Irwell Wharf apartments, Manchester",
      "M4 6BF",
      {~D[2026-12-07], ~D[2026-12-11]},
      [security(10, 300)],
      ~U[2026-11-12 10:05:00Z]
    ) ++
      confirm(92, ~D[2026-12-07], ~D[2026-12-11], ~U[2026-11-12 11:32:00Z]) ++
      ordered(92, ~w(DS-SD-LEAF DS-SD-FRAME), ~D[2026-11-18], ~U[2026-11-13 09:20:00Z]) ++
      crew(92, ["liam", "gareth"], ~U[2026-11-16 15:40:00Z]) ++
      in_stock(92, ~w(DS-PSU-12V DS-LOCK-MP5 DS-CABLE-LOOP DS-HINGE-HD), ~U[2026-11-17 10:00:00Z]) ++
      received(92, ~w(DS-SD-LEAF DS-SD-FRAME), ~U[2026-11-18 11:00:00Z]) ++
      ordered(92, ["DS-ESTRIKE-12V"], ~D[2026-12-03], ~U[2026-11-18 11:05:00Z])
  end

  # Sales' KQ-0147, handed over at 10:12: confirmed for 18–25 January at 10:14, Dan and Joe
  # booked at 10:16, the kit to order.
  defp order(93) do
    accept(
      93,
      "KQ-0147",
      "Calder Vale Construction Ltd",
      "Kirkgate Student Residence, Leeds",
      "LS2 7HZ",
      {~D[2027-01-11], ~D[2027-01-29]},
      [fd60_double(12, 480)],
      @handover
    ) ++
      confirm(93, ~D[2027-01-18], ~D[2027-01-25], ~U[2026-11-25 10:14:00Z]) ++
      crew(93, ["dan", "joe"], ~U[2026-11-25 10:16:00Z])
  end

  # Sales' KQ-0140, handed over at 11:10; another window proposed at 12:15.
  defp order(94) do
    accept(
      94,
      "KQ-0140",
      "Wharfedale Schools Partnership",
      "Otley Road Primary, Leeds",
      "LS16 5EL",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd30_catalogue(15, 160)],
      ~U[2026-11-25 11:10:00Z]
    ) ++
      [
        step(
          "ko-0094-propose",
          Orders,
          window(Order.ProposeWindow, 94, ~D[2026-12-21], ~D[2026-12-23]),
          ~U[2026-11-25 12:15:00Z],
          :rachel
        )
      ]
  end

  # Sales' KQ-0142, handed over at 13:50: 8 doorsets of 155 crew minutes.
  defp order(95) do
    accept(
      95,
      "KQ-0142",
      "Brightside Regeneration Ltd",
      "Sheaf Street Lofts, Sheffield",
      "S1 2BJ",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd30_catalogue(8, 155)],
      ~U[2026-11-25 13:50:00Z]
    )
  end

  # The order, by Ruth from a Sales quote or by Rachel as a direct order, and its kit opened a
  # second later, as `open_kit` opens it.
  defp accept(number, quote, customer, site, postcode, {from, to}, lines, at) do
    accept = %Order.AcceptOrder{
      order_id: order_id(number),
      quote_reference: quote,
      customer_name: customer,
      site_address: site,
      postcode: postcode,
      requested_from: from,
      requested_to: to,
      lines: lines
    }

    kit =
      for {sku, label, quantity, lead_days} <- KitLines.lines_for(lines) do
        {"#{key(number)}-kit-#{sku}", Kitting,
         %Kit.OpenKitLine{
           order_id: order_id(number),
           sku: sku,
           label: label,
           quantity: quantity,
           lead_days: lead_days
         }}
      end

    [step("#{key(number)}-accept", Orders, accept, at, if(quote, do: :ruth, else: :rachel))] ++
      timed(kit, DateTime.add(at, 1), 1, :reaction)
  end

  defp confirm(number, from, to, at) do
    [
      step(
        "#{key(number)}-confirm",
        Orders,
        window(Order.ConfirmWindow, number, from, to),
        at,
        :rachel
      )
    ]
  end

  defp crew(number, members, at, round \\ nil) do
    for member <- members do
      {"#{key(number)}-crew-#{member}#{if round, do: "-#{round}"}", Orders,
       %Order.AssignInstaller{order_id: order_id(number), installer_id: installer(member)}}
    end
    |> timed(at, 30, :rachel)
  end

  # A rescheduled window keeps each crew member who still fits it, as `installation_window` asks.
  defp rebook(number, members, at) do
    for member <- members do
      {"#{key(number)}-keep-#{member}", Orders,
       %Order.RebookInstaller{order_id: order_id(number), installer_id: installer(member)}}
    end
    |> timed(at, 1, :reaction)
  end

  # The window opens at midnight of its first day, as `installation_window` opens it.
  defp open_window(number, day) do
    [
      step(
        "#{key(number)}-open",
        Orders,
        %Order.OpenWindow{order_id: order_id(number)},
        midnight(day),
        :reaction
      )
    ]
  end

  # A crew member's report from site, sent by them as the installer they are.
  defp report(number, what, {report, problem}, at, by) do
    command = %Order.ReportFromSite{
      order_id: order_id(number),
      installer_id: installer(Atom.to_string(by)),
      report: report,
      problem: problem
    }

    [step("#{key(number)}-#{what}", Orders, command, at, by)]
  end

  defp report(number, what, report, at, by), do: report(number, what, {report, nil}, at, by)

  defp in_stock(number, skus, at) do
    for sku <- skus do
      {"#{key(number)}-in-stock-#{sku}", Kitting,
       %Kit.MarkInStock{order_id: order_id(number), sku: sku}}
    end
    |> timed(at, 10, :andy)
  end

  defp ordered(number, skus, expected_on, at) do
    for sku <- skus do
      {"#{key(number)}-ordered-#{sku}", Kitting,
       %Kit.MarkOrdered{order_id: order_id(number), sku: sku, expected_on: expected_on}}
    end
    |> timed(at, 10, :andy)
  end

  defp received(number, skus, at) do
    for sku <- skus do
      {"#{key(number)}-received-#{sku}", Kitting,
       %Kit.MarkReceived{order_id: order_id(number), sku: sku}}
    end
    |> timed(at, 10, :andy)
  end

  # Each report from site with the window it was confirmed or rescheduled to before it.
  defp site_reports(steps) do
    {reports, _windows} =
      Enum.flat_map_reduce(steps, %{}, fn %Step{command: command} = step, windows ->
        case command do
          %{__struct__: module, order_id: order_id, window_from: from, window_to: to}
          when module in [Order.ConfirmWindow, Order.RescheduleWindow] ->
            {[], Map.put(windows, order_id, {from, to})}

          %Order.ReportFromSite{order_id: order_id} ->
            {[{step, Map.fetch!(windows, order_id)}], windows}

          _other ->
            {[], windows}
        end
      end)

    reports
  end

  defp midnight(day), do: KestrowFieldService.Clock.midnight(day)

  # Steps sent one after another by one person, `gap` seconds apart from `at`.
  defp timed(steps, at, gap, by) do
    for {{key, contract, command}, index} <- Enum.with_index(steps) do
      step(key, contract, command, DateTime.add(at, index * gap), by)
    end
  end

  defp step(key, contract, command, at, by),
    do: %Step{key: key, contract: contract, command: command, at: at, by: by}

  defp window(command, number, from, to),
    do: struct!(command, order_id: order_id(number), window_from: from, window_to: to)

  defp skus(%OrderLine{components: components}), do: Enum.map(components, & &1.sku)

  defp key(number), do: "ko-" <> pad(number, 4)
  defp pad(number, digits), do: String.pad_leading(Integer.to_string(number), digits, "0")

  defp installer_id(index), do: "5b0e7a10-3c41-4f6e-9d2a-7e1f#{pad(index, 8)}"
  defp person_id(index), do: "6f1c2a90-4e7b-4d21-8c3a-5e9d#{pad(index, 8)}"

  defp installer(key) do
    index = Enum.find_index(@installers, fn {name, _, _, _} -> name == key end)
    installer_id(index + 1)
  end

  # The design's own kits, for the orders before 25 November.
  defp fd30(quantity, minutes) do
    line(
      "fd30",
      "FD30 fire doorset, single leaf",
      quantity,
      minutes,
      [leaf: "single, 44 mm", rating: "FD30", finish: "painted"],
      [
        {"DS-FD30-LEAF", "FD30 door leaf, 44 mm", 1, 14},
        {"DS-FRAME-FD30", "FD30 softwood frame", 1, 10},
        {"DS-HINGE-SS", "Stainless hinge, grade 13", 3, 5},
        {"DS-CLOSER-OH", "Overhead closer, EN 1154", 1, 7},
        {"DS-SEAL-INT", "Intumescent seal kit", 1, 7}
      ],
      [:fire_door_installer]
    )
  end

  defp fd30s(quantity, minutes) do
    line(
      "fd30s",
      "FD30S flat entrance doorset, single leaf",
      quantity,
      minutes,
      [leaf: "single, 44 mm", rating: "FD30S, smoke seals", finish: "painted"],
      fd30s_components(),
      [:fire_door_installer]
    )
  end

  # KO-0087's flat entrance doors, with fire-rated viewers.
  defp fd30s_viewer(quantity, minutes) do
    line(
      "fd30s-viewer",
      "FD30S flat entrance doorset, single leaf",
      quantity,
      minutes,
      [
        leaf: "single, 44 mm",
        rating: "FD30S, smoke seals",
        finish: "painted, RAL 9010",
        closer: "overhead, EN 1154 size 3",
        viewer: "fire-rated",
        furniture: "lever on rose, satin stainless"
      ],
      fd30s_components() ++ [{"DS-VIEWER-FR", "Fire-rated door viewer", 1, 10}],
      [:fire_door_installer]
    )
  end

  defp fd30s_components do
    [
      {"DS-FD30S-LEAF", "FD30S door leaf, 44 mm", 1, 14},
      {"DS-FRAME-FD30", "FD30 softwood frame", 1, 10},
      {"DS-HINGE-SS", "Stainless hinge, grade 13", 3, 5},
      {"DS-CLOSER-OH", "Overhead closer, EN 1154", 1, 7},
      {"DS-SEAL-SMK", "Intumescent and smoke seal kit", 1, 7},
      {"DS-LEVER-SS", "Lever on rose, satin stainless", 1, 5}
    ]
  end

  # KO-0087's riser cupboards.
  defp riser(quantity, minutes) do
    line(
      "riser",
      "FD30 riser cupboard doorset, single leaf",
      quantity,
      minutes,
      [
        leaf: "single, 44 mm",
        rating: "FD30",
        lock: "key-operated",
        sign: "fire door keep locked",
        finish: "painted, RAL 7035"
      ],
      [
        {"DS-FD30-LEAF", "FD30 door leaf, 44 mm", 1, 14},
        {"DS-FRAME-FD30", "FD30 softwood frame", 1, 10},
        {"DS-HINGE-SS", "Stainless hinge, grade 13", 3, 5},
        {"DS-LOCK-KEY", "Key-operated lock", 1, 7},
        {"DS-SIGN-FD", "Fire door keep locked sign", 1, 3}
      ],
      [:fire_door_installer]
    )
  end

  defp fd60(quantity, minutes) do
    line(
      "fd60",
      "FD60 fire doorset, single leaf",
      quantity,
      minutes,
      [leaf: "single, 54 mm", rating: "FD60", finish: "painted"],
      [
        {"DS-FD60-LEAF", "FD60 door leaf, 54 mm", 1, 21},
        {"DS-FRAME-FD60", "FD60 hardwood frame", 1, 10},
        {"DS-HINGE-SS", "Stainless hinge, grade 13", 3, 5},
        {"DS-CLOSER-OH", "Overhead closer, EN 1154", 1, 7},
        {"DS-SEAL-INT", "Intumescent seal kit", 1, 7},
        {"DS-LEVER-SS", "Lever on rose, satin stainless", 1, 5}
      ],
      [:fire_door_installer]
    )
  end

  # A security doorset with an electric lock: a security door installer and an electrician.
  defp security(quantity, minutes) do
    line(
      "sec",
      "Security doorset, electric lock",
      quantity,
      minutes,
      [lock: "multipoint, 5-point", strike: "electric, 12 V fail-secure"],
      [
        {"DS-SD-LEAF", "Steel security leaf", 1, 20},
        {"DS-SD-FRAME", "Steel security frame", 1, 20},
        {"DS-ESTRIKE-12V", "Electric strike, 12 V fail-secure", 1, 14},
        {"DS-PSU-12V", "Lock power supply, 12 V", 1, 7},
        {"DS-LOCK-MP5", "Multipoint lock, 5-point", 1, 7},
        {"DS-CABLE-LOOP", "Armoured cable loop", 1, 5},
        {"DS-HINGE-HD", "Heavy-duty hinge", 4, 5}
      ],
      [:security_door_installer, :electrician]
    )
  end

  # The Sales catalogue's parts, for the orders Sales handed over on 25 November.
  defp fd30_catalogue(quantity, minutes) do
    line(
      "fd30-catalogue",
      "FD30 fire doorset, single leaf",
      quantity,
      minutes,
      [fire_rating: "FD30", leaf: "single", glazing: "none"],
      [
        {"DS-FRAME-SGL", "Single doorset frame, hardwood", 1, 10},
        {"DS-LEAF", "Door leaf, flush, primed", 1, 12},
        {"DS-CORE-FD30", "FD30 fire core, 44 mm leaf", 1, 14},
        {"DS-HINGE-SET", "Hinge set, three steel hinges", 1, 5},
        {"DS-HW-LEVER", "Lever handle set", 1, 5},
        {"DS-SEAL-INT", "Intumescent seal and smoke brush set", 1, 7},
        {"DS-CLOSER-CERT", "Overhead closer, certified", 1, 7}
      ],
      [:fire_door_installer]
    )
  end

  # Sales' catalogue's own parts for KQ-0147.
  defp fd60_double(quantity, minutes) do
    line(
      "fd60d",
      "FD60 fire doorset, double leaf",
      quantity,
      minutes,
      [fire_rating: "FD60", leaf: "double", vision_panel: "fire-rated", hardware: "panic bar"],
      [
        {"DS-CORE-FD60", "FD60 fire core, 54 mm leaf", 2, 21},
        {"DS-VP-FIRE", "Vision panel kit, fire-rated", 2, 18},
        {"DS-LEAF", "Door leaf, flush, primed", 2, 12},
        {"DS-HW-PANIC", "Panic bar, push-bar exit", 2, 12},
        {"DS-CLOSER-CERT", "Overhead closer, certified", 2, 7},
        {"DS-FRAME-DBL", "Double doorset frame, hardwood", 1, 10},
        {"DS-HINGE-SET", "Hinge set, three steel hinges", 2, 5},
        {"DS-SEAL-INT", "Intumescent seal and smoke brush set", 2, 7},
        {"DS-FLUSH-BOLT", "Flush bolt pair", 1, 5}
      ],
      [:fire_door_installer]
    )
  end

  defp line(kind, label, quantity, minutes, configuration, components, required) do
    %OrderLine{
      line_id: "line-#{kind}-#{quantity}",
      product_label: label,
      configuration:
        for(
          {attribute, value} <- configuration,
          do: %ConfigurationChoice{attribute: Atom.to_string(attribute), value: value}
        ),
      quantity: quantity,
      components:
        for {sku, name, per_unit, lead_days} <- components do
          %Component{sku: sku, label: name, quantity: per_unit, lead_days: lead_days}
        end,
      required_qualifications: required,
      install_minutes_per_unit: minutes
    }
  end
end
