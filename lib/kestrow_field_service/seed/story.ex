defmodule KestrowFieldService.Seed.Story do
  @moduledoc """
  The `small` profile's sample data: the UI design's demo data, Kestrow & Sons' field service in
  late November 2026, as `KestrowFieldService.Seed` records it through the contracts' commands.
  The steps are commands, in the order a planner, the warehouse and Sales would send them, so they
  can become the load of an environment that sends them through `/api`. Every name, company,
  address and id is made up.

  - **Order references start at KO-0084**, and the orders are accepted in their numbers' order.
  - **Eight installers**, five of the North and three of the Midlands. Priya Nair's fire door
    certificate, the only one she holds, ends on 4 December 2026, so she can be booked on no job
    after it. Everyone is off from Christmas Eve to New Year's Day; Liam O'Connor also on
    30 November and from 21 December, Sam Okafor from 23 December, Tom Ashworth 11–15 January.
  - **Sixteen orders**, KO-0084 to KO-0099, with the design's windows, crews and kits. Fire door
    orders come from Sales quotes; the security doorsets (KO-0084, KO-0092, KO-0096) are direct
    orders, with no quote reference. KO-0087's site was not ready and its window moved to
    1–3 December; KO-0089's crew is on site; KO-0088 waits for a crew; KO-0094 has another window
    proposed; KO-0095 was just received.
  - **Stock** is counted twice: generously before the November orders' kits open, so they open
    from stock, and as the warehouse counted it on 25 November before the later ones, so KO-0093
    and after have lines to order (the design's KO-0093: closers 18 on hand for 24).

  Dates a kit is ready by count from the day the seed runs, as they would from the day an order
  is accepted. A new policy or process manager takes what the log holds as history, so the story
  opens its orders' kits, and the windows that have begun, itself, as `open_kit` and
  `installation_window` would.
  """

  alias KestrowFieldService.Contracts.{Kitting, Orders, Workforce}
  alias KestrowFieldService.Contracts.Kitting.Commands, as: Kit
  alias KestrowFieldService.Contracts.Orders.Commands, as: Order
  alias KestrowFieldService.Contracts.Workforce.Commands, as: Roster
  alias KestrowFieldService.Domain.Values.{Component, ConfigurationChoice, OrderLine}
  alias KestrowFieldService.Fulfilment.OrderNumbers
  alias KestrowFieldService.Kitting.Kit, as: KitLines

  @first_number 84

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

  # Before the November orders' kits open: enough of everything they need.
  @stock_before [
    {"DS-FRAME-SGL", 200},
    {"DS-LEAF", 200},
    {"DS-CORE-FD30", 200},
    {"DS-CORE-FD30S", 100},
    {"DS-CORE-FD60", 100},
    {"DS-HINGE-SET", 400},
    {"DS-HW-LEVER", 200},
    {"DS-HW-FLAT", 100},
    {"DS-SEAL-INT", 300},
    {"DS-CLOSER-CERT", 200},
    {"DS-SEC-LEAF", 30},
    {"DS-SEC-FRAME", 30},
    {"DS-HINGE-HD", 120},
    {"DS-STRIKE-EL", 30},
    {"DS-ACCESS-CTRL", 30}
  ]

  # As the warehouse counted it on 25 November.
  @stock_now [
    {"DS-LEAF", 0},
    {"DS-CORE-FD30", 0},
    {"DS-CORE-FD60", 0},
    {"DS-CLOSER-CERT", 18},
    {"DS-FRAME-DBL", 15},
    {"DS-HINGE-SET", 180},
    {"DS-SEAL-INT", 96},
    {"DS-FLUSH-BOLT", 40},
    {"DS-STRIKE-EL", 0}
  ]

  @doc "The profile's steps, `{key, contract, command}`, in the order they are issued."
  @spec steps() :: [{String.t(), module(), struct()}]
  def steps do
    [
      {"order-numbers", Orders,
       %Order.StartOrderNumbers{series: OrderNumbers.series(), first_number: @first_number}}
    ] ++
      installers() ++
      unavailable() ++
      stock("before", @stock_before) ++
      Enum.flat_map(84..92, &order/1) ++
      stock("25-nov", @stock_now) ++
      Enum.flat_map(93..99, &order/1)
  end

  @doc "The id the story gives order KO-00`number`."
  @spec order_id(84..99) :: String.t()
  def order_id(number), do: "8d3c2f60-1a5b-4e7c-b0d9-2c6a#{pad(number, 8)}"

  defp installers do
    for {{key, name, region, held}, index} <- Enum.with_index(@installers, 1),
        step <- [
          {"installer-#{key}", Workforce,
           %Roster.RegisterInstaller{
             installer_id: installer_id(index),
             name: name,
             region: region
           }}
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
        ],
        do: step
  end

  defp unavailable do
    for {key, from, to} <- @unavailable do
      {"unavailable-#{key}-#{from}", Workforce,
       %Roster.RecordUnavailability{
         installer_id: installer(key),
         unavailable_from: from,
         unavailable_to: to
       }}
    end
  end

  defp stock(moment, counts) do
    for {sku, on_hand} <- counts,
        do: {"stock-#{moment}-#{sku}", Kitting, %Kit.RecordStock{sku: sku, on_hand: on_hand}}
  end

  # Each order: accepted, its kit opened, then what happened to it, as the design has it.
  defp order(84) do
    accept(
      84,
      nil,
      "Wincobank Logistics Ltd",
      "Attercliffe Works, Sheffield",
      "S9 2RL",
      {~D[2026-11-30], ~D[2026-12-04]},
      [security(6, 320)]
    ) ++
      confirm(84, ~D[2026-12-01], ~D[2026-12-02]) ++
      crew(84, ["gareth", "liam"]) ++
      in_stock(84, ~w(DS-SEC-LEAF DS-SEC-FRAME DS-HINGE-HD DS-ACCESS-CTRL)) ++
      ordered(84, "DS-STRIKE-EL", ~D[2026-11-24]) ++ received(84, "DS-STRIKE-EL")
  end

  defp order(85) do
    accept(
      85,
      "KQ-0108",
      "Moorside Learning Trust",
      "Moorside Primary School, Oldham",
      "OL1 3HD",
      {~D[2026-11-30], ~D[2026-12-04]},
      [fd30(24, 200)]
    ) ++
      confirm(85, ~D[2026-11-30], ~D[2026-12-04]) ++
      crew(85, ["tom", "priya"]) ++ in_stock(85, skus(fd30(1, 0)))
  end

  # Four days for a five-day job: the crew works 8.6 hours a day.
  defp order(86) do
    accept(
      86,
      "KQ-0113",
      "Peak Edge Housing",
      "Ladybower Court, Chesterfield",
      "S40 1LA",
      {~D[2026-12-07], ~D[2026-12-11]},
      [fd30s(26, 159)]
    ) ++
      confirm(86, ~D[2026-12-07], ~D[2026-12-10]) ++ crew(86, ["dan", "joe"])
  end

  # The openings were not ready on the first day; the window moved to 1–3 December.
  defp order(87) do
    accept(
      87,
      "KQ-0121",
      "Trentside Housing Association",
      "Meadow Lane Flats, Nottingham",
      "NG2 3HU",
      {~D[2026-11-16], ~D[2026-11-20]},
      [fd30s(14, 201)]
    ) ++
      confirm(87, ~D[2026-11-16], ~D[2026-11-18]) ++
      [
        {"ko-0087-open", Orders, %Order.OpenWindow{order_id: order_id(87)}},
        {"ko-0087-not-ready", Orders,
         %Order.ReportSiteNotReady{order_id: order_id(87), problem: :openings_not_ready}},
        {"ko-0087-reschedule", Orders,
         %Order.RescheduleWindow{
           order_id: order_id(87),
           window_from: ~D[2026-12-01],
           window_to: ~D[2026-12-03],
           reason: :site_not_ready
         }}
      ] ++ crew(87, ["kasia", "sam"]) ++ in_stock(87, skus(fd30s(1, 0)))
  end

  # Confirmed, waiting for a crew; its leaves are due on 9 December.
  defp order(88) do
    accept(
      88,
      "KQ-0124",
      "Ribble Estates Ltd",
      "Lune Street Offices, Preston",
      "PR1 2QA",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd60(10, 240)]
    ) ++
      confirm(88, ~D[2026-12-14], ~D[2026-12-16]) ++
      ordered(88, "DS-LEAF", ~D[2026-12-09]) ++
      in_stock(88, skus(fd60(1, 0)) -- ["DS-LEAF"])
  end

  # On site since Monday 23 November.
  defp order(89) do
    accept(
      89,
      "KQ-0125",
      "Pennine Vale Homes",
      "Ashgrove Court, Huddersfield",
      "HD1 2ES",
      {~D[2026-11-23], ~D[2026-11-27]},
      [fd30s(18, 210)]
    ) ++
      confirm(89, ~D[2026-11-23], ~D[2026-11-27]) ++
      crew(89, ["tom", "priya"]) ++
      in_stock(89, skus(fd30s(1, 0))) ++
      [
        {"ko-0089-open", Orders, %Order.OpenWindow{order_id: order_id(89)}},
        {"ko-0089-on-site", Orders, %Order.ReportOnSite{order_id: order_id(89)}}
      ]
  end

  # Its leaves are due on 8 December, a day after the crew starts.
  defp order(90) do
    accept(
      90,
      "KQ-0127",
      "Arden Quarter Student Living",
      "Arden Quarter, Coventry",
      "CV1 5FB",
      {~D[2026-12-07], ~D[2026-12-11]},
      [fd30(22, 180)]
    ) ++
      confirm(90, ~D[2026-12-07], ~D[2026-12-11]) ++
      crew(90, ["kasia", "sam"]) ++
      ordered(90, "DS-LEAF", ~D[2026-12-08]) ++
      in_stock(90, skus(fd30(1, 0)) -- ["DS-LEAF"])
  end

  defp order(91) do
    accept(
      91,
      "KQ-0129",
      "Holme Moss Developments",
      "Thornbury Lane Care Home, Bradford",
      "BD3 7AE",
      {~D[2026-11-30], ~D[2026-12-04]},
      [fd30(24, 160)]
    ) ++
      confirm(91, ~D[2026-11-30], ~D[2026-12-04]) ++
      crew(91, ["dan", "joe"]) ++ in_stock(91, skus(fd30(1, 0)))
  end

  # A direct order; its electric strikes are due on 3 December.
  defp order(92) do
    accept(
      92,
      nil,
      "Ordsall Quay Developments",
      "Irwell Wharf apartments, Manchester",
      "M4 6BF",
      {~D[2026-12-07], ~D[2026-12-11]},
      [security(10, 300)]
    ) ++
      confirm(92, ~D[2026-12-07], ~D[2026-12-11]) ++
      crew(92, ["liam", "gareth"]) ++
      ordered(92, "DS-STRIKE-EL", ~D[2026-12-03]) ++
      in_stock(92, ~w(DS-SEC-LEAF DS-SEC-FRAME DS-HINGE-HD DS-ACCESS-CTRL))
  end

  # Sales' KQ-0147: confirmed for 18–25 January, Dan and Joe booked, the kit to order.
  defp order(93) do
    accept(
      93,
      "KQ-0147",
      "Calder Vale Construction Ltd",
      "Kirkgate Student Residence, Leeds",
      "LS2 7HZ",
      {~D[2027-01-11], ~D[2027-01-29]},
      [fd60_double(12, 480)]
    ) ++
      confirm(93, ~D[2027-01-18], ~D[2027-01-25]) ++ crew(93, ["dan", "joe"])
  end

  defp order(94) do
    accept(
      94,
      "KQ-0140",
      "Wharfedale Schools Partnership",
      "Otley Road Primary, Leeds",
      "LS16 5EL",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd30(15, 160)]
    ) ++
      [
        {"ko-0094-propose", Orders,
         window(Order.ProposeWindow, 94, ~D[2026-12-21], ~D[2026-12-23])}
      ]
  end

  # Sales' KQ-0142, just received: 8 doorsets of 155 crew minutes.
  defp order(95) do
    accept(
      95,
      "KQ-0142",
      "Brightside Regeneration Ltd",
      "Sheaf Street Lofts, Sheffield",
      "S1 2BJ",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd30(8, 155)]
    )
  end

  defp order(96) do
    accept(
      96,
      nil,
      "Greaves & Holt Ltd",
      "Mansfield Road Business Park, Nottingham",
      "NG5 1AA",
      {~D[2027-01-18], ~D[2027-01-22]},
      [security(8, 360)]
    ) ++
      confirm(96, ~D[2027-01-19], ~D[2027-01-21]) ++ crew(96, ["gareth", "liam"])
  end

  defp order(97) do
    accept(
      97,
      "KQ-0133",
      "Aire Valley Care Group",
      "Rosewood Care Home, Keighley",
      "BD21 3NR",
      {~D[2027-01-11], ~D[2027-01-15]},
      [fd30(20, 180)]
    ) ++
      confirm(97, ~D[2027-01-11], ~D[2027-01-15]) ++ crew(97, ["dan", "joe"])
  end

  defp order(98) do
    accept(
      98,
      "KQ-0135",
      "Strutt Street Developments Ltd",
      "Derwent Mill Apartments, Derby",
      "DE1 3GA",
      {~D[2027-01-11], ~D[2027-01-15]},
      [fd60(16, 221)]
    ) ++
      confirm(98, ~D[2027-01-11], ~D[2027-01-15]) ++
      crew(98, ["kasia", "sam"]) ++
      ordered(98, "DS-LEAF", ~D[2026-12-18]) ++
      ordered(98, "DS-CORE-FD60", ~D[2026-12-18]) ++
      in_stock(98, skus(fd60(1, 0)) -- ["DS-LEAF", "DS-CORE-FD60"])
  end

  # Its leaves are due on 8 December.
  defp order(99) do
    accept(
      99,
      "KQ-0137",
      "Hockley Yard Developments Ltd",
      "Lace Market Lofts, Nottingham",
      "NG1 1HF",
      {~D[2026-12-14], ~D[2026-12-18]},
      [fd60(18, 240)]
    ) ++
      confirm(99, ~D[2026-12-14], ~D[2026-12-18]) ++
      crew(99, ["kasia", "sam"]) ++
      ordered(99, "DS-LEAF", ~D[2026-12-08]) ++
      ordered(99, "DS-CORE-FD60", ~D[2026-12-08]) ++
      in_stock(99, skus(fd60(1, 0)) -- ["DS-LEAF", "DS-CORE-FD60"])
  end

  # The order, and its kit opened as `open_kit` opens it.
  defp accept(number, quote, customer, site, postcode, {from, to}, lines) do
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

    [
      {"#{key(number)}-accept", Orders, accept}
      | for {sku, label, quantity, lead_days} <- KitLines.lines_for(lines) do
          {"#{key(number)}-kit-#{sku}", Kitting,
           %Kit.OpenKitLine{
             order_id: order_id(number),
             sku: sku,
             label: label,
             quantity: quantity,
             lead_days: lead_days
           }}
        end
    ]
  end

  defp confirm(number, from, to),
    do: [{"#{key(number)}-confirm", Orders, window(Order.ConfirmWindow, number, from, to)}]

  defp crew(number, members) do
    for member <- members,
        do:
          {"#{key(number)}-crew-#{member}", Orders,
           %Order.AssignInstaller{order_id: order_id(number), installer_id: installer(member)}}
  end

  defp in_stock(number, skus) do
    for sku <- skus,
        do:
          {"#{key(number)}-in-stock-#{sku}", Kitting,
           %Kit.MarkInStock{order_id: order_id(number), sku: sku}}
  end

  defp ordered(number, sku, expected_on) do
    [
      {"#{key(number)}-ordered-#{sku}", Kitting,
       %Kit.MarkOrdered{order_id: order_id(number), sku: sku, expected_on: expected_on}}
    ]
  end

  defp received(number, sku) do
    [
      {"#{key(number)}-received-#{sku}", Kitting,
       %Kit.MarkReceived{order_id: order_id(number), sku: sku}}
    ]
  end

  defp window(command, number, from, to),
    do: struct!(command, order_id: order_id(number), window_from: from, window_to: to)

  defp skus(%OrderLine{components: components}), do: Enum.map(components, & &1.sku)

  defp key(number), do: "ko-" <> pad(number, 4)
  defp pad(number, digits), do: String.pad_leading(Integer.to_string(number), digits, "0")

  defp installer_id(index), do: "5b0e7a10-3c41-4f6e-9d2a-7e1f#{pad(index, 8)}"

  defp installer(key) do
    index = Enum.find_index(@installers, fn {name, _, _, _} -> name == key end)
    installer_id(index + 1)
  end

  defp fd30(quantity, minutes) do
    line(
      "fd30",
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

  defp fd30s(quantity, minutes) do
    line(
      "fd30s",
      "FD30S flat entrance doorset",
      quantity,
      minutes,
      [fire_rating: "FD30S", use: "flat entrance"],
      [
        {"DS-FRAME-SGL", "Single doorset frame, hardwood", 1, 10},
        {"DS-LEAF", "Door leaf, flush, primed", 1, 12},
        {"DS-CORE-FD30S", "FD30S fire and smoke core", 1, 14},
        {"DS-HINGE-SET", "Hinge set, three steel hinges", 1, 5},
        {"DS-HW-FLAT", "Flat entrance lock and viewer", 1, 7},
        {"DS-SEAL-INT", "Intumescent seal and smoke brush set", 1, 7},
        {"DS-CLOSER-CERT", "Overhead closer, certified", 1, 7}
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
      [fire_rating: "FD60", leaf: "single"],
      [
        {"DS-FRAME-SGL", "Single doorset frame, hardwood", 1, 10},
        {"DS-LEAF", "Door leaf, flush, primed", 1, 12},
        {"DS-CORE-FD60", "FD60 fire core, 54 mm leaf", 1, 21},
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

  # A security doorset with an electric lock: a security door installer and an electrician.
  defp security(quantity, minutes) do
    line(
      "sec",
      "Security doorset, electric lock",
      quantity,
      minutes,
      [lock: "electric strike", access_control: "card reader"],
      [
        {"DS-SEC-LEAF", "Steel security leaf", 1, 20},
        {"DS-SEC-FRAME", "Steel security frame", 1, 20},
        {"DS-HINGE-HD", "Heavy-duty hinge set", 1, 5},
        {"DS-STRIKE-EL", "Electric strike, fail-secure", 1, 9},
        {"DS-ACCESS-CTRL", "Access control kit", 1, 5}
      ],
      [:security_door_installer, :electrician]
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
