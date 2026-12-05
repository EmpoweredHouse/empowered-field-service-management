defmodule KestrowFieldService.Domain do
  @moduledoc """
  The words Kestrow & Sons' field service shares between its contracts: its two contexts, the
  glossary of each, who acts in them, and the values their fields are typed with.

  Its `name` is the application's name in EHOS, so its capabilities are
  `kestrow-field-service.<command or query>` and its roles `kestrow-field-service.<actor>`. The
  vocabulary is in `deps/ehos_contract/packages/ehos_contract/docs/contract.md`.

  - **Workforce** knows the installers: who they are (a name and a region, nothing more), the
    qualifications they hold and until when, and the days they cannot work.
  - **Fulfilment** takes an order Sales hands over and sees it installed: the window agreed with
    the customer, the kit the warehouse gathers, the crew the planner books, and what the crew
    reports from site. It learns from workforce, never the other way round.
  """

  use EhosContract.Domain, name: :"kestrow-field-service", language: :en

  subdomain(:installation, "Installation", type: :core)
  subdomain(:installer_workforce, "Installer workforce", type: :supporting)

  context :fulfilment, "Fulfilment", subdomain: :installation do
    term("Order",
      definition:
        "What Sales hands over once the customer accepts a quote: the products to install, the " <>
          "site, and the dates the customer asked for"
    )

    term("Order reference",
      definition:
        "The number field service gives an order when it accepts it, in acceptance order: " <>
          "the series and four digits, KO-0084"
    )

    term("Series", definition: "The letters every order reference starts with: KO")

    term("Direct order",
      definition:
        "An order a planner takes in, with no Sales quote: a security doorset, which Sales " <>
          "does not sell"
    )

    term("Order line",
      definition:
        "One configured product of an order, with its quantity and what fitting it takes"
    )

    term("History", definition: "Every fact of an order, in the order it happened, and who acted")

    term("Configuration",
      definition: "The choices that make an order line's product, by attribute"
    )

    term("Component", definition: "A part of a product that the kit needs, by its SKU")
    term("SKU", definition: "The warehouse's code for a component")

    term("Lead days",
      definition: "How many days a component takes to arrive once it is ordered from the supplier"
    )

    term("Installation",
      definition: "The work of fitting an order's products on site, from acceptance to installed"
    )

    term("Window", definition: "The days a crew installs an order on site")

    term("Requested window",
      definition: "The days the customer asked for, which Sales hands over with the order"
    )

    term("Proposed window",
      definition: "Days a planner offers the customer when the requested window cannot be kept"
    )

    term("Confirmed window",
      definition: "The window a planner commits to: the only date fulfilment promises"
    )

    term("Kit", definition: "Every component an order needs, gathered for the crew")

    term("Kit line",
      definition: "One SKU of a kit, with the quantity the order needs and where it stands"
    )

    term("Stock", definition: "How many of a SKU the warehouse counted on its shelves")
    term("Installer", definition: "A person on a crew, whom workforce registers and certifies")
    term("Crew", definition: "The installers booked to install an order in its window")
    term("Booking", definition: "An installer on an order's crew, for the days of its window")

    term("Qualification",
      definition: "A certificate a crew member must hold for the work, valid until a date"
    )

    term("Estimate",
      definition:
        "The earliest window a qualified crew could start, given the parts and the requested " <>
          "dates: an answer to Sales, never a commitment"
    )

    term("Stage",
      definition: "A step of an order on its way to installed, in the process's order"
    )

    term("Timeline", definition: "Each stage of an order, when it was planned and when reached")
    term("Region", definition: "The part of the country a postcode lies in")
    term("Suggestion", definition: "How well an installer fits an order's crew, best first")
  end

  context :workforce, "Workforce", subdomain: :installer_workforce do
    term("Installer", definition: "A person who fits Kestrow's products on site")

    term("Qualification",
      definition: "A certificate an installer holds, by its code, valid until a date"
    )

    term("Unavailability",
      definition: "Days an installer cannot work, with no reason recorded"
    )

    term("Region", definition: "The part of the country an installer works from")
    term("Roster", definition: "Every installer, with their qualifications and unavailable days")
  end

  # Fulfilment books installers that workforce registers and certifies; workforce knows nothing
  # of orders.
  relation(:customer_supplier, upstream: :workforce, downstream: :fulfilment)

  actor :planner, :human, "Planner" do
    responsibility(:answer_orders, "Confirms or proposes each order's window")
    responsibility(:book_crews, "Books a qualified crew for each confirmed window")
    responsibility(:keep_the_roster, "Keeps installers, their qualifications and days off")
  end

  actor :warehouse, :human, "Warehouse", context: :fulfilment do
    responsibility(:gather_kits, "Marks each kit line in stock, ordered or received")
  end

  actor :installer, :human, "Installer", context: :fulfilment do
    responsibility(
      :report_from_site,
      "Reports the crew on site, a site not ready, the order installed"
    )
  end

  # The role Sales calls this application as, on behalf of the person signed in there, since no
  # application calls another as itself on EHOS yet; the hand-over itself arrives as Sales' event.
  # It may do what docs/integration.md lists, and no more.
  actor :sales_coordinator, :human, "Sales coordinator", context: :fulfilment do
    responsibility(:hand_over_orders, "Hands over each order the customer accepted")
  end

  # The seed's, which records sample data in an ephemeral environment (`KestrowFieldService.Seed`): a command
  # it issues names it in `by:`, beside the person who issues it.
  actor(:sample_data, :system, "Sample data")

  value(
    :qualification_code,
    {:enum,
     [
       fire_door_installer: "Fire door installer",
       security_door_installer: "Security door installer",
       electrician: "Electrician"
     ]},
    label: "Qualification"
  )

  value(:region, {:enum, [midlands: "Midlands", north: "North"]}, label: "Region")

  value :configuration_choice, label: "Configuration choice" do
    field(:attribute, :string)
    field(:value, :string)
  end

  value :component, label: "Component" do
    field(:sku, :id)
    field(:label, :string)
    field(:quantity, :integer, label: "Quantity per unit of the line")
    field(:lead_days, :integer)
  end

  value :order_line, label: "Order line" do
    field(:line_id, :id)
    field(:product_label, :string)
    field(:configuration, {:list, :configuration_choice})
    field(:quantity, :integer)
    field(:components, {:list, :component})
    field(:required_qualifications, {:list, :qualification_code})
    field(:install_minutes_per_unit, :integer)
  end

  value :held_qualification, label: "Qualification held" do
    field(:code, :qualification_code)
    field(:valid_until, :date)
  end

  value :unavailable_days, label: "Unavailable days" do
    field(:from, :date)
    field(:to, :date)
  end

  value :booking, label: "Booking" do
    field(:order_id, :id)
    field(:window_from, :date)
    field(:window_to, :date)
  end

  value :crew_member, label: "Crew member" do
    field(:installer_id, :id)
    field(:name, :string)
    field(:window_from, :date, label: "First day of the window booked for")
    field(:window_to, :date, label: "Last day of the window booked for")

    field(:flagged, :booking_conflict,
      optional: true,
      label: "What a later change broke in the booking"
    )
  end

  value :checked_booking, label: "Booking, as a change to the installer checks it" do
    field(:order_id, :id)
    field(:window_from, :date)
    field(:window_to, :date)
    field(:required_qualifications, {:list, :qualification_code})
    field(:flagged, {:list, :booking_conflict})
  end

  value(
    :site_report,
    {:enum,
     [
       on_site: "The crew is on site",
       not_ready: "The site is not ready",
       installed: "The order is installed"
     ]},
    label: "What an installer reports from site"
  )

  value(
    :booking_conflict,
    {:enum,
     [
       unavailable: "A day off recorded after the booking falls on a working day of it",
       qualification_expires: "A qualification it needs now ends before the booking does"
     ]},
    label: "What broke a booking after it was made"
  )

  value :kit_line_view, label: "Kit line, as the kit sees it" do
    field(:sku, :id)
    field(:status, :line_status)
    field(:from_stock, :boolean)
    field(:ready_by, :date)
  end

  value(
    :installation_status,
    {:enum,
     [
       received: "Received",
       window_proposed: "Window proposed",
       window_confirmed: "Window confirmed",
       on_site: "On site",
       site_not_ready: "Site not ready",
       installed: "Installed"
     ]},
    label: "Status of an installation"
  )

  value(
    :stage,
    {:enum,
     [
       received: "Received",
       window_confirmed: "Window confirmed",
       kitting: "Kitting",
       kitted: "Kitted",
       scheduled: "Scheduled",
       on_site: "On site",
       installed: "Installed"
     ]},
    label: "Stage"
  )

  value(
    :kit_status,
    {:enum, [to_order: "To order", on_order: "On order", to_pick: "To pick", ready: "Ready"]},
    label: "Kit status"
  )

  value(
    :line_status,
    {:enum, [open: "Open", in_stock: "In stock", ordered: "Ordered", received: "Received"]},
    label: "Kit line status"
  )

  value(
    :reschedule_reason,
    {:enum,
     [
       site_not_ready: "Site not ready",
       customer_request: "Customer's request",
       crew_unavailable: "Crew unavailable",
       parts_late: "Parts late"
     ]},
    label: "Why a window was rescheduled"
  )

  value(
    :site_problem,
    {:enum,
     [
       no_access: "No access to the site",
       openings_not_ready: "Openings not ready",
       other_trades_on_site: "Other trades still working",
       no_power: "No power on site",
       other: "Something else"
     ]},
    label: "What kept the site from being ready"
  )

  value(
    :release_reason,
    {:enum,
     [
       window_rescheduled: "The window was rescheduled",
       planner_decision: "The planner's decision"
     ]},
    label: "Why an installer left a crew"
  )

  value(
    :order_fact,
    {:enum,
     [
       received: "Received",
       numbered: "Numbered",
       window_proposed: "Window proposed",
       window_confirmed: "Window confirmed",
       window_rescheduled: "Window rescheduled",
       window_opened: "Window opened",
       crew_on_site: "Crew on site",
       site_not_ready: "Site not ready",
       installed: "Installed",
       answer_overdue: "Answer overdue",
       installer_assigned: "Installer assigned",
       installer_released: "Installer released",
       kit_line_opened: "Kit line opened",
       kit_line_in_stock: "Kit line in stock",
       kit_line_ordered: "Kit line ordered",
       kit_line_received: "Kit line received",
       kit_complete: "Kit complete"
     ]},
    label: "A fact of an order's history"
  )

  value(
    :acting_role,
    {:enum,
     [
       planner: "Planner",
       warehouse: "Warehouse",
       installer: "Installer",
       sales_coordinator: "Sales coordinator",
       sample_data: "Sample data",
       field_service: "Field service itself"
     ]},
    label: "Who acted, by role"
  )

  value(
    :limiting_bound,
    {:enum,
     [
       parts: "Parts and the requested date",
       crew: "A free qualified crew",
       size: "The job's size: no crew of up to four fits it in a window of 14 days"
     ]},
    label: "What decided the earliest start"
  )

  value(
    :crew_fit,
    {:enum,
     [
       suitable: "Suitable",
       missing_qualification: "Lacks a required qualification",
       qualification_expires: "A required qualification expires before the window ends",
       unavailable: "Unavailable in the window",
       booked: "Booked on another order in the window",
       on_the_crew: "Already on the crew"
     ]},
    label: "How an installer fits a crew"
  )

  # What an AI assistant sees of every contract of this domain, unless the contract answers for
  # itself (`EhosContract.Assistant`): nothing is open by default, and the person confirms each
  # command and recording a contract opens. A domain never features a capability. Workforce
  # keeps the default: its installers' names, qualifications and unavailable days are theirs.
  @behaviour EhosContract.Assistant

  alias EhosContract.Assistant.Capability

  @impl EhosContract.Assistant
  def exposure(%Capability{}), do: :hidden

  @impl EhosContract.Assistant
  def confirm?(%Capability{kind: kind}) when kind in [:command, :record], do: true
  def confirm?(%Capability{}), do: false
end
