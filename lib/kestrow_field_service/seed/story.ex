defmodule KestrowFieldService.Seed.Story do
  @moduledoc """
  The `small` profile's sample data: Kestrow & Sons' field service in late November 2026, as
  `KestrowFieldService.Seed` records it through the contracts' commands. Every name, company,
  address and id is made up.

  - **Eight installers**, four working from the North and four from the Midlands, with mixed
    qualifications. Sam Whitfield's fire door certificate expires on 4 December 2026, so he can
    take no fire door job in January; Priya Shah's electrician certificate expires on
    18 December, inside the planner's thirty days.
  - **Unavailable days**: Ana Kowal's Christmas leave, Raj Patel's training week, Lee Barton's
    week off in January.
  - **Stock** for the parts the warehouse keeps; the FD60 and security door leaves are made to
    order, so they have no stock record.
  - **Seven orders**, one at each point of the process: installed after a site that was not ready
    (Sheffield); on site now (Leeds, Aire Street); kitting, with leaves on order (Halifax); two in
    January, a security door job crewed by Dan and Sam and a fire door job nobody is booked on yet,
    where Sam's certificate shows the conflict (Manchester, Leeds); one whose requested window
    could not be kept, with another proposed (Birmingham); and one just received (Nottingham).

  A new policy or process manager takes what the log holds as history, so the story opens its
  orders' kits and its windows itself, as `open_kit` and `installation_window` would.
  """

  alias KestrowFieldService.Contracts.{Kitting, Orders, Workforce}
  alias KestrowFieldService.Contracts.Kitting.Commands, as: Kit
  alias KestrowFieldService.Contracts.Orders.Commands, as: Order
  alias KestrowFieldService.Contracts.Workforce.Commands, as: Roster
  alias KestrowFieldService.Domain.Values.{Component, ConfigurationChoice, OrderLine}
  alias KestrowFieldService.Fulfilment.OrderNumbers

  @installers [
    {"dan", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000001", "Dan Okafor", :north,
     [fire_door_installer: ~D[2027-09-30], security_door_installer: ~D[2027-03-31]]},
    {"ana", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000002", "Ana Kowal", :north,
     [fire_door_installer: ~D[2027-06-30], electrician: ~D[2028-01-31]]},
    {"sam", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000003", "Sam Whitfield", :north,
     [fire_door_installer: ~D[2026-12-04], security_door_installer: ~D[2027-08-31]]},
    {"lee", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000004", "Lee Barton", :north,
     [security_door_installer: ~D[2027-05-31], electrician: ~D[2027-02-28]]},
    {"raj", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000005", "Raj Patel", :midlands,
     [fire_door_installer: ~D[2028-01-31], security_door_installer: ~D[2027-11-30]]},
    {"megan", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000006", "Megan Hughes", :midlands,
     [fire_door_installer: ~D[2027-04-30]]},
    {"tom", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000007", "Tom Ellery", :midlands,
     [security_door_installer: ~D[2027-10-31], electrician: ~D[2027-07-31]]},
    {"priya", "5b0e7a10-3c41-4f6e-9d2a-7e1f00000008", "Priya Shah", :midlands,
     [fire_door_installer: ~D[2027-02-15], electrician: ~D[2026-12-18]]}
  ]

  @unavailable [
    {"ana", ~D[2026-12-21], ~D[2027-01-01]},
    {"raj", ~D[2026-11-30], ~D[2026-12-04]},
    {"lee", ~D[2027-01-11], ~D[2027-01-15]}
  ]

  @stock [
    {"KD-FD30-LEAF", 12},
    {"KD-HINGE-SS", 400},
    {"KD-CLOSER-OH", 25},
    {"KD-SEAL-INT", 60},
    {"KD-ACCESS-CTRL", 4}
  ]

  @doc "The profile's steps, `{key, contract, command}`, in the order they are issued."
  @spec steps() :: [{String.t(), module(), struct()}]
  def steps do
    [
      {"order-numbers", Orders,
       %Order.StartOrderNumbers{series: OrderNumbers.series(), first_number: 84}}
    ] ++
      installers() ++
      unavailable() ++
      stock() ++
      sheffield() ++
      aire_street() ++
      halifax() ++
      manchester() ++
      canal_wharf() ++
      birmingham() ++
      nottingham()
  end

  defp installers do
    for {key, id, name, region, held} <- @installers,
        step <- [
          {"installer-#{key}", Workforce,
           %Roster.RegisterInstaller{installer_id: id, name: name, region: region}}
          | for(
              {code, valid_until} <- held,
              do:
                {"qualification-#{key}-#{code}", Workforce,
                 %Roster.RecordQualification{
                   installer_id: id,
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

  defp stock do
    for {sku, on_hand} <- @stock,
        do: {"stock-#{sku}", Kitting, %Kit.RecordStock{sku: sku, on_hand: on_hand}}
  end

  # Installed: the site was not ready on the first window, rescheduled a week later.
  defp sheffield do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000001"

    accept(order, "sheffield", %{
      quote_reference: "Q-2026-0371",
      customer_name: "Don Valley Lettings Ltd",
      site_address: "14 Furnival Gate, Sheffield",
      postcode: "S1 4QR",
      requested_from: ~D[2026-11-09],
      requested_to: ~D[2026-11-20],
      lines: [fd30(2)]
    }) ++
      [
        {"sheffield-confirm", Orders,
         window(Order.ConfirmWindow, order, ~D[2026-11-09], ~D[2026-11-10])},
        {"sheffield-not-ready", Orders,
         %Order.ReportSiteNotReady{order_id: order, problem: :openings_not_ready}},
        {"sheffield-reschedule", Orders,
         %Order.RescheduleWindow{
           order_id: order,
           window_from: ~D[2026-11-16],
           window_to: ~D[2026-11-17],
           reason: :site_not_ready
         }}
      ] ++
      mark(order, "sheffield",
        in_stock: ["KD-FD30-LEAF", "KD-HINGE-SS", "KD-CLOSER-OH", "KD-SEAL-INT"]
      ) ++
      crew(order, "sheffield", ["dan", "sam"]) ++
      [
        {"sheffield-open", Orders, %Order.OpenWindow{order_id: order}},
        {"sheffield-on-site", Orders, %Order.ReportOnSite{order_id: order}},
        {"sheffield-installed", Orders, %Order.ReportInstalled{order_id: order}}
      ]
  end

  # On site now: the kit complete, Dan and Ana fitting six FD30 doorsets.
  defp aire_street do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000002"

    accept(order, "aire-street", %{
      quote_reference: "Q-2026-0388",
      customer_name: "Pennine Housing Trust",
      site_address: "Block C, Aire Street, Leeds",
      postcode: "LS1 4DP",
      requested_from: ~D[2026-11-23],
      requested_to: ~D[2026-11-27],
      lines: [fd30(6)]
    }) ++
      [
        {"aire-street-confirm", Orders,
         window(Order.ConfirmWindow, order, ~D[2026-11-24], ~D[2026-11-25])}
      ] ++
      [
        {"aire-street-order-leaves", Kitting,
         %Kit.MarkOrdered{order_id: order, sku: "KD-FD30-LEAF", expected_on: ~D[2026-11-20]}},
        {"aire-street-receive-leaves", Kitting,
         %Kit.MarkReceived{order_id: order, sku: "KD-FD30-LEAF"}}
      ] ++
      mark(order, "aire-street", in_stock: ["KD-HINGE-SS", "KD-CLOSER-OH", "KD-SEAL-INT"]) ++
      crew(order, "aire-street", ["dan", "ana"]) ++
      [
        {"aire-street-open", Orders, %Order.OpenWindow{order_id: order}},
        {"aire-street-on-site", Orders, %Order.ReportOnSite{order_id: order}}
      ]
  end

  # Kitting: the FD60 leaves on order from the supplier, the rest picked; no crew yet.
  defp halifax do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000003"

    accept(order, "halifax", %{
      quote_reference: "Q-2026-0405",
      customer_name: "Calder Valley Schools Trust",
      site_address: "Brook Lane Academy, Halifax",
      postcode: "HX1 2AB",
      requested_from: ~D[2026-12-07],
      requested_to: ~D[2026-12-18],
      lines: [fd60(4)]
    }) ++
      [
        {"halifax-confirm", Orders,
         window(Order.ConfirmWindow, order, ~D[2026-12-14], ~D[2026-12-15])},
        {"halifax-order-leaves", Kitting,
         %Kit.MarkOrdered{order_id: order, sku: "KD-FD60-LEAF", expected_on: ~D[2026-12-08]}}
      ] ++ mark(order, "halifax", in_stock: ["KD-HINGE-SS", "KD-SEAL-INT"])
  end

  # January, security doors: Dan and Sam booked, which leaves the North short for Canal Wharf.
  defp manchester do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000004"

    accept(order, "manchester", %{
      quote_reference: "Q-2026-0421",
      customer_name: "Northgate Data Centres Ltd",
      site_address: "Plot 7, Trafford Park, Manchester",
      postcode: "M17 1AA",
      requested_from: ~D[2027-01-11],
      requested_to: ~D[2027-01-15],
      lines: [sd3(2)]
    }) ++
      [
        {"manchester-confirm", Orders,
         window(Order.ConfirmWindow, order, ~D[2027-01-12], ~D[2027-01-12])}
      ] ++
      crew(order, "manchester", ["dan", "sam"])
  end

  # January, fire doors, no crew yet: Sam's certificate expires in December, Dan is in
  # Manchester, so only Ana of the North fits; Raj, Megan and Priya fit from the Midlands.
  defp canal_wharf do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000005"

    accept(order, "canal-wharf", %{
      quote_reference: "Q-2026-0412",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: ~D[2027-01-11],
      requested_to: ~D[2027-01-22],
      lines: [fd60(4)]
    }) ++
      [
        {"canal-wharf-confirm", Orders,
         window(Order.ConfirmWindow, order, ~D[2027-01-12], ~D[2027-01-13])}
      ]
  end

  # The requested December week could not be kept: another window proposed in January.
  defp birmingham do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000006"

    accept(order, "birmingham", %{
      quote_reference: "Q-2026-0430",
      customer_name: "Mercia Offices LLP",
      site_address: "3 Colmore Row, Birmingham",
      postcode: "B3 2BJ",
      requested_from: ~D[2026-12-14],
      requested_to: ~D[2026-12-18],
      lines: [sd3(3)]
    }) ++
      [
        {"birmingham-propose", Orders,
         window(Order.ProposeWindow, order, ~D[2027-01-18], ~D[2027-01-19])}
      ]
  end

  # Just received: nobody has answered it yet.
  defp nottingham do
    order = "8d3c2f60-1a5b-4e7c-b0d9-2c6a00000007"

    accept(order, "nottingham", %{
      quote_reference: "Q-2026-0427",
      customer_name: "Trent Side Care Homes",
      site_address: "Riverside House, Nottingham",
      postcode: "NG2 3AE",
      requested_from: ~D[2027-02-01],
      requested_to: ~D[2027-02-12],
      lines: [fd30(10), fd60(2)]
    })
  end

  # The order, and its kit opened as `open_kit` opens it.
  defp accept(order, key, fields) do
    accept = struct!(Order.AcceptOrder, Map.put(fields, :order_id, order))

    [
      {"#{key}-accept", Orders, accept}
      | for {sku, label, quantity, lead_days} <-
              KestrowFieldService.Kitting.Kit.lines_for(accept.lines) do
          {"#{key}-kit-#{sku}", Kitting,
           %Kit.OpenKitLine{
             order_id: order,
             sku: sku,
             label: label,
             quantity: quantity,
             lead_days: lead_days
           }}
        end
    ]
  end

  defp mark(order, key, in_stock: skus) do
    for sku <- skus,
        do: {"#{key}-in-stock-#{sku}", Kitting, %Kit.MarkInStock{order_id: order, sku: sku}}
  end

  defp crew(order, key, members) do
    for member <- members,
        do:
          {"#{key}-crew-#{member}", Orders,
           %Order.AssignInstaller{order_id: order, installer_id: installer(member)}}
  end

  defp window(command, order, from, to),
    do: struct!(command, order_id: order, window_from: from, window_to: to)

  defp installer(key) do
    {^key, id, _name, _region, _held} = List.keyfind(@installers, key, 0)
    id
  end

  defp fd30(quantity) do
    %OrderLine{
      line_id: "line-fd30-#{quantity}",
      product_label: "FD30 fire doorset, single leaf",
      configuration: [
        %ConfigurationChoice{attribute: "fire_rating", value: "FD30"},
        %ConfigurationChoice{attribute: "leaf", value: "single"},
        %ConfigurationChoice{attribute: "finish", value: "oak veneer"}
      ],
      quantity: quantity,
      components: [
        %Component{sku: "KD-FD30-LEAF", label: "FD30 door leaf", quantity: 1, lead_days: 10},
        %Component{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 3, lead_days: 2},
        %Component{sku: "KD-CLOSER-OH", label: "Overhead closer", quantity: 1, lead_days: 5},
        %Component{sku: "KD-SEAL-INT", label: "Intumescent seal kit", quantity: 1, lead_days: 3}
      ],
      required_qualifications: [:fire_door_installer],
      install_minutes_per_unit: 180
    }
  end

  defp fd60(quantity) do
    %OrderLine{
      line_id: "line-fd60-#{quantity}",
      product_label: "FD60 fire doorset, double leaf",
      configuration: [
        %ConfigurationChoice{attribute: "fire_rating", value: "FD60"},
        %ConfigurationChoice{attribute: "leaf", value: "double"},
        %ConfigurationChoice{attribute: "vision_panel", value: "yes"}
      ],
      quantity: quantity,
      components: [
        %Component{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15},
        %Component{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 6, lead_days: 2},
        %Component{sku: "KD-SEAL-INT", label: "Intumescent seal kit", quantity: 2, lead_days: 3}
      ],
      required_qualifications: [:fire_door_installer],
      install_minutes_per_unit: 300
    }
  end

  defp sd3(quantity) do
    %OrderLine{
      line_id: "line-sd3-#{quantity}",
      product_label: "SR3 security doorset with access control",
      configuration: [
        %ConfigurationChoice{attribute: "security_rating", value: "SR3"},
        %ConfigurationChoice{attribute: "access_control", value: "card reader"}
      ],
      quantity: quantity,
      components: [
        %Component{sku: "KD-SD3-LEAF", label: "SR3 steel door leaf", quantity: 1, lead_days: 20},
        %Component{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 4, lead_days: 2},
        %Component{sku: "KD-ACCESS-CTRL", label: "Access control kit", quantity: 1, lead_days: 5}
      ],
      required_qualifications: [:security_door_installer],
      install_minutes_per_unit: 480
    }
  end
end
