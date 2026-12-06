defmodule KestrowFieldService.Contracts.Orders do
  @moduledoc """
  An order Sales hands over, until it is installed. Sales accepts the order once the customer
  accepted the quote; a planner confirms the window the customer asked for, or proposes another,
  and the confirmed window is the only date this application commits to. The planner books a crew
  of installers who hold every qualification the order needs, valid through the window, and are
  free in it. The crew reports from site: on site, the site not ready, installed.

  Before a window is confirmed, Sales asks for an estimate: the earliest a qualified crew could
  start. It is an answer, never a commitment. docs/integration.md is what Sales calls.

  The kit lives in `KestrowFieldService.Contracts.Kitting`, and the run of an order across both in
  `KestrowFieldService.Processes.OrderToInstallation`.
  """

  # The id types every event this contract records ("kestrow-field-service.orders.<event>"):
  # renaming it later leaves the log's earlier rows unread as those events.
  use EhosContract.Contract,
    domain: KestrowFieldService.Domain,
    context: :fulfilment,
    id: "kestrow-field-service.orders"

  consumes(
    KestrowFieldService.Contracts.Workforce,
    [:registered, :qualification_recorded, :unavailability_recorded, :person_linked],
    as: [registered: :installer_registered]
  )

  consumes(KestrowFieldService.Contracts.Kitting, [
    :line_opened,
    :line_confirmed_in_stock,
    :line_ordered,
    :line_received,
    :kitting_completed
  ])

  # An order Sales hands over once the customer accepted the quote (docs/integration.md): Sales'
  # publication `kestrow-sales.order_handed_over.v1`, keyed on its `order_id`. Its fields are
  # `accept_order`'s, by the same names and the same values, so the order taken from it is the
  # order Sales would have sent. Keep `as:` once the inbox has run: it names the inbox's durable
  # consumer.
  subscribe {:"kestrow-sales", :order_handed_over, 1}, as: :order_handed_over do
    field(:order_id, :id)
    field(:quote_reference, :string, optional: true)
    field(:customer_name, :string)
    field(:site_address, :string)
    field(:postcode, :string)
    field(:requested_from, :date)
    field(:requested_to, :date)
    field(:lines, {:list, :order_line})
  end

  # The order most scenarios start from: four FD60 fire doorsets for a site in Leeds, which the
  # customer would like fitted in the second half of January.
  @accepted %{
    quote_reference: "Q-2026-0412",
    customer_name: "Harrow Build Ltd",
    site_address: "Unit 4, Canal Wharf, Leeds",
    postcode: "LS11 5QR",
    requested_from: "2027-01-11",
    requested_to: "2027-01-22",
    lines: [
      %{
        line_id: "line-1",
        product_label: "FD60 fire doorset, double leaf",
        configuration: [%{attribute: "fire_rating", value: "FD60"}],
        quantity: 4,
        components: [
          %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15}
        ],
        required_qualifications: [:fire_door_installer],
        install_minutes_per_unit: 240
      }
    ]
  }

  aggregate :installation, "Installation of an order" do
    # Sales gives the order's identity, its own UUID, so accepting an order is idempotent on it.
    identity(:order_id)

    lifecycle do
      status(:received, "Received")
      status(:window_proposed, "Window proposed")
      status(:window_confirmed, "Window confirmed")
      status(:on_site, "On site")
      status(:site_not_ready, "Site not ready")
      status(:installed, "Installed", final: true)

      initial(:received, on: :order_accepted)
      transition([:received, :window_proposed], :window_proposed, :window_proposed)
      transition([:received, :window_proposed], :window_confirmed, :window_confirmed)

      transition(
        [:window_confirmed, :on_site, :site_not_ready],
        :window_rescheduled,
        :window_confirmed
      )

      transition([:window_confirmed, :on_site], :crew_arrived_on_site, :on_site)
      transition([:window_confirmed, :on_site], :site_found_not_ready, :site_not_ready)
      transition(:on_site, :order_installed, :installed)
    end

    state do
      field(:accepted, :integer, optional: true, label: "A digest of the order as accepted")
      field(:requested_from, :date, optional: true)
      field(:requested_to, :date, optional: true)
      field(:proposed_from, :date, optional: true)
      field(:proposed_to, :date, optional: true)
    end

    invariant(:accepted_order_unchanged, "An order accepted again is the order first accepted")
    invariant(:window_in_order, "A window ends on or after the day it starts")
    invariant(:window_at_most_two_weeks, "A window spans at most 14 days")

    invariant(
      :window_not_in_the_past,
      "A window is proposed, confirmed or rescheduled to start today or later, in London"
    )

    invariant(
      :window_on_working_days,
      "A window starts and ends on a working day: Monday to Friday, but England and Wales's " <>
        "bank holidays"
    )

    invariant(
      :window_agreed_with_customer,
      "A window is confirmed inside the window the customer requested, or as proposed to them"
    )

    invariant(:window_settled_once, "Once confirmed, a window changes only by rescheduling")
    invariant(:only_a_confirmed_window_changes, "Only a confirmed window is rescheduled or opens")

    invariant(
      :progress_within_a_confirmed_window,
      "An installer reports from site only on an order whose window is confirmed"
    )

    invariant(:installed_after_arrival, "An order is reported installed once the crew is on site")

    invariant(
      :overdue_only_unanswered,
      "An order's answer is recorded overdue only while the order has none"
    )

    command :accept_order, "Accept an order Sales hands over, or a planner's direct order",
      by: [:sales_coordinator, :planner, :sample_data],
      emits: :order_accepted,
      rejects: [
        :accepted_order_unchanged,
        :window_in_order,
        :order_has_lines,
        :quantities_at_least_one,
        :figures_within_reason,
        :order_within_size,
        :lines_name_their_components,
        :requested_window_not_over
      ] do
      # Absent for a direct order, which no Sales quote precedes.
      field(:quote_reference, :string, optional: true)
      field(:customer_name, :string)
      field(:site_address, :string)
      field(:postcode, :string)
      field(:requested_from, :date)
      field(:requested_to, :date)
      field(:lines, {:list, :order_line})

      constraint(:order_has_lines, "An order has at least one line")

      constraint(
        :quantities_at_least_one,
        "Every line, and every component of it, has a quantity of at least one"
      )

      constraint(
        :figures_within_reason,
        "A line or a component counts at most 1,000 units, a component arrives within 365 " <>
          "days, and fitting one unit takes 0 to 2,400 crew minutes"
      )

      constraint(
        :order_within_size,
        "An order has at most 100 lines, and a line at most 50 components"
      )

      constraint(
        :lines_name_their_components,
        "Every line names at least one component, so every order has a kit to gather"
      )

      constraint(
        :requested_window_not_over,
        "The window the customer requested ends today or later, in London"
      )
    end

    command :propose_window, "Propose the customer another window",
      by: [:planner, :sample_data],
      emits: :window_proposed,
      rejects: [
        :window_settled_once,
        :window_in_order,
        :window_at_most_two_weeks,
        :window_not_in_the_past,
        :window_on_working_days
      ],
      from: [:received, :window_proposed],
      or_rejects: :window_settled_once do
      field(:window_from, :date)
      field(:window_to, :date)
    end

    command :confirm_window, "Confirm the window",
      by: [:planner, :sample_data],
      emits: :window_confirmed,
      rejects: [
        :window_settled_once,
        :window_in_order,
        :window_at_most_two_weeks,
        :window_not_in_the_past,
        :window_on_working_days,
        :window_agreed_with_customer
      ],
      from: [:received, :window_proposed],
      or_rejects: :window_settled_once do
      field(:window_from, :date)
      field(:window_to, :date)
    end

    command :reschedule_window, "Reschedule the window",
      by: [:planner, :sample_data],
      emits: :window_rescheduled,
      rejects: [
        :only_a_confirmed_window_changes,
        :window_in_order,
        :window_at_most_two_weeks,
        :window_not_in_the_past,
        :window_on_working_days
      ],
      from: [:window_confirmed, :on_site, :site_not_ready],
      or_rejects: :only_a_confirmed_window_changes do
      field(:window_from, :date)
      field(:window_to, :date)
      field(:reason, :reschedule_reason)
    end

    # Issued by `installation_window` on the window's first day, never by a person; the seed
    # opens its sample windows itself, since a new process manager steers no run it finds.
    command(:open_window, "Open the window on its first day",
      by: :sample_data,
      emits: :window_opened,
      rejects: :only_a_confirmed_window_changes
    )

    # Sent by `relay_site_reports` once `crew_booking` accepted a crew member's report from site.
    command(:report_on_site, "Report the crew on site",
      by: :sample_data,
      emits: :crew_arrived_on_site,
      rejects: :progress_within_a_confirmed_window,
      from: [:window_confirmed, :on_site],
      or_rejects: :progress_within_a_confirmed_window
    )

    # Sent by `relay_site_reports` once `crew_booking` accepted a crew member's report from site.
    command :report_site_not_ready, "Report the site not ready",
      by: :sample_data,
      emits: :site_found_not_ready,
      rejects: :progress_within_a_confirmed_window,
      from: [:window_confirmed, :on_site],
      or_rejects: :progress_within_a_confirmed_window do
      field(:problem, :site_problem)
    end

    # Sent by `relay_site_reports` once `crew_booking` accepted a crew member's report from site.
    command(:report_installed, "Report the order installed",
      by: :sample_data,
      emits: :order_installed,
      rejects: :installed_after_arrival,
      from: :on_site,
      or_rejects: :installed_after_arrival
    )

    event :order_accepted, "Order accepted" do
      field(:quote_reference, :string, optional: true)
      field(:customer_name, :string)
      field(:site_address, :string)
      field(:postcode, :string)
      field(:requested_from, :date)
      field(:requested_to, :date)
      field(:lines, {:list, :order_line})
    end

    event :window_proposed, "Another window proposed" do
      field(:window_from, :date)
      field(:window_to, :date)
    end

    event :window_confirmed, "Window confirmed" do
      field(:window_from, :date)
      field(:window_to, :date)
    end

    event :window_rescheduled, "Window rescheduled" do
      field(:window_from, :date)
      field(:window_to, :date)
      field(:reason, :reschedule_reason)
    end

    event(:window_opened, "Window opened")
    event(:crew_arrived_on_site, "Crew arrived on site")

    event :site_found_not_ready, "Site found not ready" do
      field(:problem, :site_problem)
    end

    event(:order_installed, "Order installed")

    # `answer_clock` issues it once four working hours pass with no answer.
    command :record_answer_overdue, "Record that an order's answer is overdue",
      emits: :answer_overdue,
      rejects: :overdue_only_unanswered,
      from: :received,
      or_rejects: :overdue_only_unanswered do
      field(:due_at, :timestamp)
    end

    event :answer_overdue, "Answer overdue" do
      field(:due_at, :timestamp, label: "When the answer was due, four working hours on")
    end
  end

  # Field service numbers each order it accepts, Sales' and direct ones alike, in the order it
  # accepts them: KO-0084, KO-0085, … One series, so one unit, which every acceptance waits for;
  # the log's append lock already makes them wait for one another.
  aggregate :order_numbers, "The order references of a series" do
    identity(:series)

    state do
      field(:first_number, :integer, optional: true)
      field(:last_number, :integer, optional: true)
    end

    invariant(
      :numbers_start_once,
      "The first number is set once, and before any order is numbered"
    )

    # The demo starts at 84, so the design's KO-0084 is the first; with none set, numbers start
    # at 1.
    command :start_order_numbers, "Set the number order references start from",
      by: [:planner, :sample_data],
      emits: :numbering_started,
      rejects: [:numbers_start_once, :first_number_in_range] do
      field(:first_number, :integer)
      constraint(:first_number_in_range, "The first number is 1 to 9,999")
    end

    # Issued by `number_each_order` in the transaction that accepts the order, never by a person.
    command :number_order, "Give an accepted order the next reference", emits: :order_numbered do
      field(:order_id, :id)
    end

    event :numbering_started, "Order numbers started" do
      field(:first_number, :integer)
    end

    event :order_numbered, "Order numbered" do
      field(:order_id, :id)
      field(:number, :integer)
      field(:order_reference, :string)
    end
  end

  # An order takes the number after the last one given, or the first number when it is the
  # first: KO and four digits.
  policy(:number_each_order, "Each accepted order takes the next reference of the series",
    handles: :order_accepted,
    issues: :number_order
  )

  # Sales' hand-over issues the same `accept_order` a call from Sales did, so an order delivered
  # twice, or sent both ways, is one order: the inbox drops a message it took, and the
  # installation accepts the same order again with no event.
  policy(:accept_handed_over_orders, "An order Sales hands over is accepted as Sales sent it",
    handles: :order_handed_over,
    issues: :accept_order
  )

  dcb :crew_booking, "An installer booked on an order's crew" do
    identity([:order_id, :installer_id])

    # The order: what it needs and its window.
    consults(:order_accepted, match: :order_id)
    consults(:window_confirmed, match: :order_id)
    consults(:window_rescheduled, match: :order_id)
    consults(:order_installed, match: :order_id)

    # The installer: who they are, what they hold, when they cannot work, where they are booked.
    consults(:installer_registered, match: :installer_id)
    consults(:qualification_recorded, match: :installer_id)
    consults(:unavailability_recorded, match: :installer_id)
    consults(:installer_assigned, match: :installer_id)
    consults(:installer_released, match: :installer_id)
    consults(:booking_ended, match: :installer_id)
    consults(:person_linked, match: :installer_id)
    consults(:crew_arrived_on_site, match: :order_id)
    consults(:site_found_not_ready, match: :order_id)

    state do
      field(:required_qualifications, {:list, :qualification_code}, default: [])
      field(:person_id, :id, optional: true, label: "The person who signs in as the installer")

      field(:site_report, :site_report,
        optional: true,
        label: "The order's last report from site since its window was set"
      )

      field(:window_from, :date, optional: true)
      field(:window_to, :date, optional: true)
      field(:installer_name, :string, optional: true)
      field(:qualifications, {:list, :held_qualification}, default: [])
      field(:unavailable, {:list, :unavailable_days}, default: [])
      field(:bookings, {:list, :booking}, default: [])
      field(:installed_on, :date, optional: true, label: "The day the order was installed")
    end

    invariant(
      :crew_for_a_confirmed_window,
      "A crew is booked only for an order whose window is confirmed"
    )

    invariant(:installer_on_the_roster, "Only a registered installer joins a crew")

    invariant(
      :holds_every_qualification,
      "Every crew member holds every qualification the order requires, valid on every day of " <>
        "the window"
    )

    invariant(
      :free_in_the_window,
      "A crew member is booked on no other order on a working day of the window"
    )

    invariant(
      :available_in_the_window,
      "A crew member has no unavailable day on a working day of the window"
    )

    invariant(:on_the_crew_once, "An installer is on an order's crew once")
    invariant(:no_crew_once_installed, "An installed order takes no crew")

    invariant(
      :reported_by_the_installer,
      "A report from site comes from the person who signs in as the installer it names"
    )

    invariant(
      :reported_by_the_crew,
      "Only an installer booked on the order reports from its site"
    )

    invariant(
      :reported_on_a_day_of_the_booking,
      "A report from site comes on a day of the installer's booking, in London"
    )

    invariant(
      :reported_as_the_site_stands,
      "A report from site follows the site: on site or not ready until installed, installed " <>
        "once on site, and nothing once the site was found not ready, until the window moves"
    )

    invariant(
      :bookings_end_on_installation,
      "A booking ends early only once its order is installed, on the day it was"
    )

    invariant(:only_a_crew_member_is_released, "Only an installer on the crew is released")

    invariant(
      :rescheduling_keeps_the_new_bookings,
      "A rescheduled window releases a booking made for the old window, never one made for the new"
    )

    command(:assign_installer, "Assign an installer to the crew",
      by: [:planner, :sample_data],
      emits: :installer_assigned,
      rejects: [
        :crew_for_a_confirmed_window,
        :no_crew_once_installed,
        :installer_on_the_roster,
        :on_the_crew_once,
        :holds_every_qualification,
        :available_in_the_window,
        :free_in_the_window
      ]
    )

    # A planner releases one; `installation_window` releases the whole crew when the window is
    # rescheduled, since each booking holds the window it was made for.
    command :release_installer, "Release an installer from the crew",
      by: [:planner, :sample_data],
      emits: :installer_released,
      rejects: [:only_a_crew_member_is_released, :rescheduling_keeps_the_new_bookings] do
      field(:reason, :release_reason)
    end

    event :installer_assigned, "Installer assigned to the crew" do
      field(:installer_name, :string)
      field(:window_from, :date)
      field(:window_to, :date)

      # Absent from bookings made before 24 November 2026, which no change is checked against.
      field(:required_qualifications, {:list, :qualification_code},
        optional: true,
        label: "What the order required when the installer was booked"
      )
    end

    event :installer_released, "Installer released from the crew" do
      field(:reason, :release_reason)
    end

    # The installer the credential's person is, on a day of their booking: `relay_site_reports`
    # then records it on the order.
    command :report_from_site, "Report from the site",
      by: [:installer, :sample_data],
      emits: :site_reported,
      rejects: [
        :reported_by_the_installer,
        :reported_by_the_crew,
        :reported_on_a_day_of_the_booking,
        :reported_as_the_site_stands
      ] do
      field(:report, :site_report)
      field(:problem, :site_problem, optional: true)
      actor_is(:person_id, or_rejects: :reported_by_the_installer)
    end

    event :site_reported, "A crew member reported from site" do
      field(:report, :site_report)
      field(:problem, :site_problem, optional: true)
    end

    # `installation_window` keeps each crew member of a rescheduled window who still fits it, booked
    # for the new days, and releases the others.
    command(:rebook_installer, "Keep a crew member for the rescheduled window, or release them",
      by: :sample_data,
      emits: [:installer_assigned, :installer_released],
      rejects: [:only_a_crew_member_is_released]
    )

    # `installation_window` ends each booking of an installed order: its later days are free.
    command(:end_booking, "End a crew member's booking on the day the order was installed",
      emits: :booking_ended,
      rejects: [:only_a_crew_member_is_released, :bookings_end_on_installation]
    )

    event :booking_ended, "A crew member's booking ended with the installation" do
      field(:last_day, :date, label: "The last day the booking holds")
    end
  end

  policy(:relay_site_reports, "A crew member's report from site is recorded on the order",
    handles: :site_reported,
    issues: [:report_on_site, :report_site_not_ready, :report_installed]
  )

  # A change to an installer's days off or certificates is never refused; it flags the bookings it
  # breaks, so the planner sees them on the board.
  dcb :installer_bookings, "An installer's bookings, against their days off and certificates" do
    identity(:installer_id)

    consults(:installer_assigned, match: :installer_id)
    consults(:installer_released, match: :installer_id)
    consults(:booking_ended, match: :installer_id)
    consults(:qualification_recorded, match: :installer_id)
    consults(:unavailability_recorded, match: :installer_id)
    consults(:booking_flagged, match: :installer_id)

    state do
      field(:bookings, {:list, :checked_booking}, default: [])
      field(:qualifications, {:list, :held_qualification}, default: [])
      field(:unavailable, {:list, :unavailable_days}, default: [])
    end

    invariant(
      :breaks_a_booking,
      "A check flags each booking a change broke, once for each reason, and is refused when the " <>
        "change broke none"
    )

    command(:check_bookings, "Flag the bookings a change to the installer breaks",
      by: :sample_data,
      emits: :booking_flagged,
      rejects: [:breaks_a_booking]
    )

    event :booking_flagged, "A booking a later change broke" do
      field(:order_id, :id)
      field(:reason, :booking_conflict)
    end
  end

  policy(
    :flag_broken_bookings,
    "A day off or a certificate recorded for an installer checks their bookings",
    handles: [:unavailability_recorded, :qualification_recorded],
    issues: :check_bookings,
    delivery: :at_least_once,
    idempotency: [key: :event_id, owner: :infrastructure]
  )

  process_manager :installation_window, "Watching an order's confirmed window",
    correlate: :order_id do
    state do
      field(:opens_at, :timestamp, optional: true)
      field(:crew, {:list, :id}, default: [])
    end

    starts_on(:window_confirmed, sets: :window_opens)
    on(:window_rescheduled, issues: :rebook_installer, sets: :window_opens)
    on(:installer_assigned)
    on(:installer_released)
    on(:order_installed, issues: :end_booking)

    timer(:window_opens, "First day of the window", at: :opens_at, issues: :open_window)

    ends_on(:order_installed)

    constraint(
      :installation_frees_the_crew,
      "An installed order ends every booking of its crew on the day it was installed"
    )

    constraint(
      :rescheduling_keeps_who_it_can,
      "A rescheduled window keeps each crew member still free, available and qualified on every " <>
        "day of the new one, and releases the others"
    )
  end

  # The engine's promise counts a fixed time, and four working hours are not one: this records the
  # breach at the hour the business counts (`KestrowFieldService.Fulfilment.WorkingHours`).
  process_manager :answer_clock, "Waiting for the answer to an order handed over",
    correlate: :order_id do
    state do
      field(:answer_due_at, :timestamp, optional: true)
    end

    starts_on(:order_accepted, sets: :answer_due)
    on(:window_proposed, cancels: :answer_due)

    timer(:answer_due, "The answer's due time",
      at: :answer_due_at,
      issues: :record_answer_overdue
    )

    ends_on(:window_confirmed)

    constraint(
      :answered_within_four_working_hours,
      "An order is answered within four working hours of its handover: 09:00 to 17:00 in " <>
        "London, Monday to Friday but bank holidays; one handed over outside them counts from " <>
        "the next opening"
    )
  end

  domain_service :installation_calendar, "The working days of an installation" do
    function :crew_days, "Working days a crew of two takes for an installation" do
      argument(:install_hours, :integer, label: "Crew hours the installation takes")
      returns(:integer)

      rule(
        :two_installers_eight_hours,
        "A crew of two works 16 hours a day, so a job takes its hours over 16, rounded up, and " <>
          "at least one day",
        examples: [{[1], 1}, {[16], 1}, {[17], 2}, {[40], 3}, {[0], 1}]
      )
    end

    function :working_day, "Whether a crew works on a day" do
      argument(:day, :date)
      returns(:boolean)

      rule(
        :weekdays_but_bank_holidays,
        "A crew works Monday to Friday, except on a bank holiday in England",
        examples: [
          {["2026-11-25"], true},
          {["2026-11-28"], false},
          {["2026-12-25"], false},
          {["2026-12-28"], false},
          {["2027-01-01"], false},
          {["2027-01-04"], true},
          {["2028-01-03"], false},
          {["2028-12-26"], false}
        ]
      )
    end
  end

  read_model :order_progress, "Each order, where it stands",
    projects: [
      :order_accepted,
      :order_numbered,
      :window_proposed,
      :window_confirmed,
      :window_rescheduled,
      :crew_arrived_on_site,
      :site_found_not_ready,
      :order_installed,
      :installer_assigned,
      :installer_released,
      :booking_ended,
      :booking_flagged,
      :line_opened,
      :line_confirmed_in_stock,
      :line_ordered,
      :line_received,
      :kitting_completed
    ],
    table: "order_progress",
    key: :order_id do
    field(:order_id, :id)
    field(:order_reference, :string, optional: true, label: "KO-0084, once numbered")
    field(:quote_reference, :string, optional: true, label: "None for a direct order")
    field(:customer_name, :string)
    field(:site_address, :string)
    field(:postcode, :string)
    field(:region, :region, optional: true, label: "The postcode's region; none outside both")
    field(:requested_from, :date)
    field(:requested_to, :date)
    field(:required_qualifications, {:list, :qualification_code})
    field(:install_minutes, :integer, label: "Crew minutes the whole order takes")
    field(:status, :installation_status)
    field(:stage, :stage)
    field(:proposed_from, :date, optional: true)
    field(:proposed_to, :date, optional: true)
    field(:confirmed_from, :date, optional: true)
    field(:confirmed_to, :date, optional: true)
    field(:kit_status, :kit_status, optional: true)
    field(:kit_ready_by, :date, optional: true)
    field(:crew, {:list, :crew_member})
    field(:crew_assigned, :boolean)
    field(:received_at, :timestamp)
    field(:window_confirmed_at, :timestamp, optional: true)

    field(:window_confirmed_by, :string,
      optional: true,
      label: "The EHOS subject of the person who confirmed it then; none for sample data"
    )

    field(:window_confirmed_by_name, :string,
      optional: true,
      label: "Their name, as EHOS's people give it when the order is read"
    )

    field(:kitting_at, :timestamp, optional: true)
    field(:kitted_at, :timestamp, optional: true)
    field(:scheduled_at, :timestamp, optional: true)
    field(:on_site_at, :timestamp, optional: true)
    field(:installed_at, :timestamp, optional: true)
  end

  read_model :order_lines, "Each order's lines, as accepted",
    projects: :order_accepted,
    table: "order_lines",
    key: [:order_id, :position] do
    field(:order_id, :id)
    field(:position, :integer, label: "The line's place in the order, from 1")
    field(:line_id, :id)
    field(:product_label, :string)
    field(:configuration, {:list, :configuration_choice})
    field(:quantity, :integer)
    field(:components, {:list, :component})
    field(:required_qualifications, {:list, :qualification_code})
    field(:install_minutes_per_unit, :integer)
    field(:install_minutes, :integer, label: "Crew minutes the line takes, every unit")
  end

  # Who acted is the role the command allowed and, for a person, the opaque subject of their
  # EHOS credential: the log keeps no person's name.
  read_model :order_history, "Every fact of each order, in order, and who acted",
    projects: [
      :order_accepted,
      :order_numbered,
      :window_proposed,
      :window_confirmed,
      :window_rescheduled,
      :window_opened,
      :crew_arrived_on_site,
      :site_found_not_ready,
      :order_installed,
      :site_reported,
      :answer_overdue,
      :installer_assigned,
      :installer_released,
      :line_opened,
      :line_confirmed_in_stock,
      :line_ordered,
      :line_received,
      :kitting_completed
    ],
    table: "order_history",
    key: [:order_id, :position] do
    field(:order_id, :id)
    field(:position, :integer, label: "The fact's place in the log")
    field(:occurred_at, :timestamp)
    field(:fact, :order_fact)
    field(:actor_role, :acting_role, optional: true)
    field(:actor_subject, :string, optional: true, label: "The EHOS subject of the person")

    field(:actor_name, :string,
      optional: true,
      label: "The person's name, as EHOS's people give it when the history is read"
    )

    field(:order_reference, :string, optional: true)
    field(:window_from, :date, optional: true)
    field(:window_to, :date, optional: true)
    field(:replaced_from, :date, optional: true, label: "First day of the window replaced")
    field(:replaced_to, :date, optional: true, label: "Last day of the window replaced")
    field(:reschedule_reason, :reschedule_reason, optional: true)
    field(:site_problem, :site_problem, optional: true)
    field(:installer_id, :id, optional: true)
    field(:installer_name, :string, optional: true)
    field(:release_reason, :release_reason, optional: true)
    field(:sku, :id, optional: true)
    field(:expected_on, :date, optional: true)
    field(:kit_status, :kit_status, optional: true)
  end

  read_model :order_numbering, "Where each series of order references stands",
    projects: [:numbering_started, :order_numbered],
    table: "order_numbering",
    key: :series do
    field(:series, :string)
    field(:first_number, :integer)
    field(:last_reference, :string, optional: true, label: "The last reference given")
    field(:next_reference, :string, label: "The reference the next order accepted takes")
  end

  read_model :order_timeline, "Each order's stages, planned and reached",
    projects: [
      :order_accepted,
      :order_numbered,
      :window_confirmed,
      :window_rescheduled,
      :crew_arrived_on_site,
      :order_installed,
      :installer_assigned,
      :line_opened,
      :line_confirmed_in_stock,
      :line_ordered,
      :line_received,
      :kitting_completed
    ],
    table: "order_timeline",
    key: [:order_id, :stage] do
    field(:order_id, :id)
    field(:order_reference, :string, optional: true)
    field(:stage, :stage)
    field(:position, :integer, label: "The stage's place in the process, from 1")
    field(:planned_at, :timestamp, optional: true)

    field(:previous_planned_at, :timestamp,
      optional: true,
      label: "What was planned before the latest change of plan"
    )

    field(:reached_at, :timestamp, optional: true)
  end

  # Both read the calendars their projections keep in tables of their own, and compute their
  # answer: neither keeps rows of its own shape.
  read_model :installation_estimate, "The earliest window a qualified crew could start",
    delivery: :at_least_once,
    projects: [
      :installer_registered,
      :qualification_recorded,
      :unavailability_recorded,
      :order_accepted,
      :window_confirmed,
      :window_rescheduled,
      :installer_assigned,
      :installer_released,
      :booking_ended,
      :order_installed
    ] do
    field(:earliest_start, :date, optional: true)
    field(:estimated_end, :date, optional: true)
    field(:limited_by, :limiting_bound)
    field(:qualified_installers, :integer)

    field(:crew_size, :integer,
      optional: true,
      label: "The installers the job is planned for, 2 to 4; none when no start was found"
    )
  end

  read_model :crew_suggestions, "How each installer fits an order's crew",
    delivery: :at_least_once,
    projects: [
      :order_accepted,
      :order_numbered,
      :window_confirmed,
      :window_rescheduled,
      :installer_registered,
      :qualification_recorded,
      :unavailability_recorded,
      :installer_assigned,
      :installer_released,
      :booking_ended
    ] do
    field(:installer_id, :id)
    field(:installer_name, :string)
    field(:region, :region)
    field(:in_region, :boolean, label: "Works from the region of the order's postcode")
    field(:fit, :crew_fit)

    field(:valid_until, :date,
      optional: true,
      label: "When the first of the order's qualifications they hold expires"
    )

    field(:holds_qualifications, :boolean, label: "Holds every qualification the order needs")
    field(:valid_through_window, :boolean, label: "Each of them valid to the window's last day")
    field(:available, :boolean, label: "No unavailable day on a working day of the window")
    field(:free, :boolean, label: "Booked on no other order on a working day of the window")

    field(:conflict_order_id, :id,
      optional: true,
      label: "The other order booked on the window's days, the earliest"
    )

    field(:conflict_order_reference, :string, optional: true)
    field(:conflict_from, :date, optional: true)
    field(:conflict_to, :date, optional: true)
  end

  query :order_status, "Where an order stands",
    reads: :order_progress,
    by: [:sales_coordinator, :planner],
    returns: :one do
    param(:order_id, :id)
  end

  # The warehouse reads it for the day each crew starts, which its kit has to be ready by.
  query :schedule_board, "Every order, by its window",
    reads: :order_progress,
    by: [:planner, :warehouse] do
    param(:from, :date,
      optional: true,
      label: "Installed orders since this day; four weeks before today when left out"
    )

    constraint(
      :open_orders_by_window,
      "Orders not yet installed come first, by their confirmed window, then those still " <>
        "unconfirmed by the date requested"
    )

    constraint(
      :bounded_by_from,
      "It answers every order not yet installed, and those installed since `from`, so it does " <>
        "not grow with the log"
    )
  end

  query(:order_numbering, "Where order references stand", reads: :order_numbering, by: :planner)

  query :order_lines, "An order's lines, in order",
    reads: :order_lines,
    by: [:planner, :warehouse] do
    param(:order_id, :id)
  end

  query :order_history, "An order's history, oldest first",
    reads: :order_history,
    by: :planner do
    param(:order_id, :id)

    constraint(
      :what_changed,
      "A rescheduled window names the window it replaced and why, a site not ready its " <>
        "problem, and a release the installer it released"
    )
  end

  query :order_timeline, "Each order's stages, planned and reached",
    reads: :order_timeline,
    by: :planner do
    param(:order_id, :id, optional: true, label: "One order; every order when left out")

    param(:from, :date,
      optional: true,
      label:
        "Without an order, orders installed since this day; four weeks before today when left out"
    )

    constraint(
      :bounded_by_from,
      "Without an order, it answers every order not yet installed, and those installed since " <>
        "`from`, so it does not grow with the log"
    )
  end

  query :estimate_installation_window, "Estimate the earliest installation window",
    reads: :installation_estimate,
    by: [:sales_coordinator, :planner],
    returns: :one do
    param(:required_qualifications, :string, label: "Qualification codes, comma-separated")
    param(:install_hours, :integer, label: "Crew hours the installation takes")
    param(:parts_lead_days, :integer, label: "Days until the parts are in")
    param(:requested_from, :date)
    param(:postcode, :string)

    param(:as_of, :date,
      optional: true,
      label: "The day the estimate is made; today when left out"
    )

    constraint(
      :a_qualified_crew_of_two,
      "The start is the first working day, on or after both today plus the parts' lead days " <>
        "and the requested date, on which two installers of the postcode's region, each " <>
        "holding every required qualification valid through the job, are free for the job's " <>
        "working days"
    )

    constraint(
      :promised_days_held,
      "A confirmed window that has no crew of two yet holds the missing installers of its " <>
        "region, needing the same qualifications, on its working days: the estimate never " <>
        "offers days the planner has promised"
    )

    constraint(
      :a_larger_crew_for_a_long_job,
      "A job two installers would take more than 14 days over is planned for the smallest " <>
        "crew, up to four, whose working days fit a window of 14 days, each on 8 hours a day"
    )

    constraint(
      :parts_or_crew,
      "It is limited by parts when the start is the first working day the dates allow, by the " <>
        "crew when no qualified crew was free then, and by size when no crew of up to four fits " <>
        "a window of 14 days or the region has too few qualified installers for one that does"
    )
  end

  query :suggest_crew, "Suggest installers for an order's crew",
    reads: :crew_suggestions,
    by: :planner do
    param(:order_id, :id)

    constraint(
      :suitable_first,
      "Suitable installers come first, those of the order's region before the others, then " <>
        "the rest with what keeps each off the crew"
    )

    constraint(
      :each_check_and_the_conflict,
      "Each installer says which checks they pass, and one booked elsewhere names the earliest " <>
        "order whose booking takes a working day of the window"
    )
  end

  scenario "Sales hands over an order the customer accepted" do
    command(:accept_order, %{
      quote_reference: "Q-2026-0412",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "line-1",
          product_label: "FD60 fire doorset, double leaf",
          configuration: [%{attribute: "fire_rating", value: "FD60"}],
          quantity: 4,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15},
            %{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 6, lead_days: 2}
          ],
          required_qualifications: [:fire_door_installer],
          install_minutes_per_unit: 240
        }
      ]
    })

    expect(:order_accepted, %{quote_reference: "Q-2026-0412"})
  end

  scenario "an order accepted again with other lines is refused" do
    given(:order_accepted, %{
      quote_reference: "Q-2026-0412",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "line-1",
          product_label: "FD60 fire doorset",
          configuration: [],
          quantity: 4,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15}
          ],
          required_qualifications: [:fire_door_installer],
          install_minutes_per_unit: 240
        }
      ]
    })

    command(:accept_order, %{
      quote_reference: "Q-2026-0412",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "line-1",
          product_label: "FD60 fire doorset",
          configuration: [],
          quantity: 6,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15}
          ],
          required_qualifications: [:fire_door_installer],
          install_minutes_per_unit: 240
        }
      ]
    })

    rejected(:accepted_order_unchanged)
  end

  # A scenario's command is sent at 09:00 on 1 January 2026, unless a given says otherwise.
  scenario "a requested window already over is refused" do
    command(:accept_order, %{@accepted | requested_from: "2025-12-01", requested_to: "2025-12-05"})

    rejected(:requested_window_not_over)
  end

  # The command is sent a minute after the order: on the 13th, then on the 12th.
  scenario "a window starting before today is not confirmed" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-13T08:00:00Z")

    command(:confirm_window, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    rejected(:window_not_in_the_past)
  end

  # 2027-01-16 is a Saturday, 2027-01-17 a Sunday.
  scenario "a window is not proposed to start on a weekend" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    command(:propose_window, %{
      order_id: "order-1",
      window_from: "2027-01-16",
      window_to: "2027-01-19"
    })

    rejected(:window_on_working_days)
  end

  scenario "a window is not confirmed to end on a weekend" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    command(:confirm_window, %{
      order_id: "order-1",
      window_from: "2027-01-13",
      window_to: "2027-01-17"
    })

    rejected(:window_on_working_days)
  end

  # Boxing Day 2026 is a Saturday, so its bank holiday is Monday 28 December.
  scenario "a window is not rescheduled to start on a bank holiday" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    command(:reschedule_window, %{
      order_id: "order-1",
      window_from: "2026-12-28",
      window_to: "2026-12-30",
      reason: :customer_request
    })

    rejected(:window_on_working_days)
  end

  scenario "a window starting today is confirmed" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    command(:confirm_window, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    expect(:window_confirmed, %{window_from: "2027-01-12"})
  end

  scenario "a line with no component is refused" do
    line = hd(@accepted.lines)
    command(:accept_order, %{@accepted | lines: [%{line | components: []}]})
    rejected(:lines_name_their_components)
  end

  scenario "an order of more than 100 lines is refused" do
    line = hd(@accepted.lines)

    lines =
      for n <- 1..101, do: %{line | line_id: "line-#{n}"}

    command(:accept_order, %{@accepted | lines: lines})
    rejected(:order_within_size)
  end

  scenario "a line of more than 50 components is refused" do
    line = hd(@accepted.lines)

    components =
      for n <- 1..51,
          do: %{sku: "KD-PART-#{n}", label: "Part #{n}", quantity: 1, lead_days: 5}

    command(:accept_order, %{@accepted | lines: [%{line | components: components}]})
    rejected(:order_within_size)
  end

  scenario "an order with no lines is refused" do
    command(:accept_order, %{
      quote_reference: "Q-2026-0413",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: []
    })

    rejected(:order_has_lines)
  end

  scenario "a line of no doors is refused" do
    command(:accept_order, %{
      quote_reference: "Q-2026-0414",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "line-1",
          product_label: "FD60 fire doorset",
          configuration: [],
          quantity: 0,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15}
          ],
          required_qualifications: [],
          install_minutes_per_unit: 240
        }
      ]
    })

    rejected(:quantities_at_least_one)
  end

  scenario "a lead time of years is refused" do
    command(:accept_order, %{
      quote_reference: "Q-2026-0416",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-11",
      requested_to: "2027-01-22",
      lines: [
        %{
          line_id: "line-1",
          product_label: "FD60 fire doorset",
          configuration: [],
          quantity: 1,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 3_000_000}
          ],
          required_qualifications: [],
          install_minutes_per_unit: 240
        }
      ]
    })

    rejected(:figures_within_reason)
  end

  scenario "a requested window that ends before it starts is refused" do
    command(:accept_order, %{
      quote_reference: "Q-2026-0415",
      customer_name: "Harrow Build Ltd",
      site_address: "Unit 4, Canal Wharf, Leeds",
      postcode: "LS11 5QR",
      requested_from: "2027-01-22",
      requested_to: "2027-01-11",
      lines: [
        %{
          line_id: "line-1",
          product_label: "FD60 fire doorset",
          configuration: [],
          quantity: 1,
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15}
          ],
          required_qualifications: [],
          install_minutes_per_unit: 240
        }
      ]
    })

    rejected(:window_in_order)
  end

  scenario "a planner takes in a direct order, with no Sales quote" do
    command(:accept_order, Map.delete(@accepted, :quote_reference))
    expect(:order_accepted, %{quote_reference: nil, customer_name: "Harrow Build Ltd"})
  end

  scenario "order references start where the planner sets them" do
    command(:start_order_numbers, %{series: "KO", first_number: 84})
    expect(:numbering_started, %{first_number: 84})
  end

  scenario "the first number is not set again" do
    given(:numbering_started, %{series: "KO", first_number: 84})
    command(:start_order_numbers, %{series: "KO", first_number: 1})
    rejected(:numbers_start_once)
  end

  scenario "the first number is not set once orders are numbered" do
    given(:order_numbered, %{
      series: "KO",
      order_id: "order-1",
      number: 1,
      order_reference: "KO-0001"
    })

    command(:start_order_numbers, %{series: "KO", first_number: 84})
    rejected(:numbers_start_once)
  end

  scenario "a first number past four digits is refused" do
    command(:start_order_numbers, %{series: "KO", first_number: 10_000})
    rejected(:first_number_in_range)
  end

  scenario "the first order accepted takes the first number" do
    given(:numbering_started, %{series: "KO", first_number: 84})
    command(:number_order, %{series: "KO", order_id: "order-1"})
    expect(:order_numbered, %{order_id: "order-1", number: 84, order_reference: "KO-0084"})
  end

  scenario "the next order takes the next number" do
    given(:numbering_started, %{series: "KO", first_number: 84})

    given(:order_numbered, %{
      series: "KO",
      order_id: "order-1",
      number: 84,
      order_reference: "KO-0084"
    })

    command(:number_order, %{series: "KO", order_id: "order-2"})
    expect(:order_numbered, %{order_id: "order-2", number: 85, order_reference: "KO-0085"})
  end

  scenario "with no first number set, orders are numbered from 1" do
    command(:number_order, %{series: "KO", order_id: "order-1"})
    expect(:order_numbered, %{number: 1, order_reference: "KO-0001"})
  end

  scenario "the planner sees which reference the next order takes" do
    given(:numbering_started, %{series: "KO", first_number: 84})

    given(:order_numbered, %{
      series: "KO",
      order_id: "order-1",
      number: 84,
      order_reference: "KO-0084"
    })

    query(:order_numbering)

    answers([
      %{series: "KO", first_number: 84, last_reference: "KO-0084", next_reference: "KO-0085"}
    ])
  end

  scenario "an order Sales hands over is accepted as Sales sent it" do
    target(:accept_handed_over_orders)
    on(:order_handed_over, Map.put(@accepted, :order_id, "order-1"))
    issues(:accept_order, Map.put(@accepted, :order_id, "order-1"))
  end

  scenario "an accepted order is numbered" do
    target(:number_each_order)
    on(:order_accepted, Map.put(@accepted, :order_id, "order-1"))
    issues(:number_order, %{series: "KO", order_id: "order-1"})
  end

  scenario "a planner confirms days inside the requested window" do
    given(:order_accepted, @accepted)
    command(:confirm_window, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    expect(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
  end

  scenario "a planner proposes other days" do
    given(:order_accepted, @accepted)
    command(:propose_window, %{window_from: "2027-01-25", window_to: "2027-01-26"})
    expect(:window_proposed, %{window_from: "2027-01-25"})
  end

  scenario "a planner proposes again when the customer turns the first proposal down" do
    given(:order_accepted, @accepted)
    given(:window_proposed, %{window_from: "2027-01-25", window_to: "2027-01-26"})
    command(:propose_window, %{window_from: "2027-02-01", window_to: "2027-02-02"})
    expect(:window_proposed, %{window_from: "2027-02-01"})
  end

  scenario "the customer takes the proposed window, and the planner confirms it" do
    given(:order_accepted, @accepted)
    given(:window_proposed, %{window_from: "2027-01-25", window_to: "2027-01-26"})
    command(:confirm_window, %{window_from: "2027-01-25", window_to: "2027-01-26"})
    expect(:window_confirmed, %{window_from: "2027-01-25"})
  end

  scenario "days outside the requested window, never proposed, are not confirmed" do
    given(:order_accepted, @accepted)
    command(:confirm_window, %{window_from: "2027-02-01", window_to: "2027-02-02"})
    rejected(:window_agreed_with_customer)
  end

  scenario "a window longer than two weeks is not proposed" do
    given(:order_accepted, @accepted)
    command(:propose_window, %{window_from: "2027-02-01", window_to: "2027-02-15"})
    rejected(:window_at_most_two_weeks)
  end

  scenario "a confirmed window is not confirmed again" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    command(:confirm_window, %{window_from: "2027-01-14", window_to: "2027-01-15"})
    rejected(:window_settled_once)
  end

  scenario "a confirmed window is rescheduled at the customer's request" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})

    command(:reschedule_window, %{
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    expect(:window_rescheduled, %{window_from: "2027-01-19", reason: :customer_request})
  end

  scenario "a crew on site is moved to other days" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:crew_arrived_on_site)

    command(:reschedule_window, %{
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :crew_unavailable
    })

    expect(:window_rescheduled, %{reason: :crew_unavailable})
  end

  scenario "a site not ready is rescheduled" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:site_found_not_ready, %{problem: :openings_not_ready})

    command(:reschedule_window, %{
      window_from: "2027-01-26",
      window_to: "2027-01-27",
      reason: :site_not_ready
    })

    expect(:window_rescheduled, %{reason: :site_not_ready})
  end

  scenario "a window nobody confirmed is not rescheduled" do
    given(:order_accepted, @accepted)

    command(:reschedule_window, %{
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    rejected(:only_a_confirmed_window_changes)
  end

  scenario "a rescheduled window that ends before it starts is refused" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})

    command(:reschedule_window, %{
      window_from: "2027-01-20",
      window_to: "2027-01-19",
      reason: :customer_request
    })

    rejected(:window_in_order)
  end

  scenario "a confirmed window opens on its first day" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    command(:open_window)
    expect(:window_opened)
  end

  scenario "the crew reports on site" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    command(:report_on_site)
    expect(:crew_arrived_on_site)
  end

  scenario "the crew reports on site again on the second day" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:crew_arrived_on_site)
    command(:report_on_site)
    expect(:crew_arrived_on_site)
  end

  scenario "the crew finds the openings not ready" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    command(:report_site_not_ready, %{problem: :openings_not_ready})
    expect(:site_found_not_ready, %{problem: :openings_not_ready})
  end

  scenario "the crew on site loses power" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:crew_arrived_on_site)
    command(:report_site_not_ready, %{problem: :no_power})
    expect(:site_found_not_ready, %{problem: :no_power})
  end

  scenario "nobody reports from site before the window is confirmed" do
    given(:order_accepted, @accepted)
    command(:report_on_site)
    rejected(:progress_within_a_confirmed_window)
  end

  scenario "the crew reports the order installed" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:crew_arrived_on_site)
    command(:report_installed)
    expect(:order_installed)
  end

  scenario "an order is not installed before the crew is on site" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    command(:report_installed)
    rejected(:installed_after_arrival)
  end

  scenario "a planner books a qualified, free installer" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:installer_registered, %{name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{code: :fire_door_installer, valid_until: "2027-06-30"})
    command(:assign_installer)

    expect(:installer_assigned, %{
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })
  end

  scenario "no crew before the window is confirmed" do
    given(:order_accepted, @accepted)
    given(:installer_registered, %{name: "Dan Okafor", region: :north})
    given(:qualification_recorded, %{code: :fire_door_installer, valid_until: "2027-06-30"})
    command(:assign_installer)
    rejected(:crew_for_a_confirmed_window)
  end

  scenario "nobody joins a crew unregistered" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    command(:assign_installer)
    rejected(:installer_on_the_roster)
  end

  scenario "a fire door certificate that expires in December keeps its holder off a January job" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:installer_registered, %{name: "Sam Whitfield", region: :north})
    given(:qualification_recorded, %{code: :fire_door_installer, valid_until: "2026-12-04"})
    command(:assign_installer)
    rejected(:holds_every_qualification)
  end

  scenario "an installer on leave in the window is not booked" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:installer_registered, %{name: "Dan Okafor", region: :north})
    given(:qualification_recorded, %{code: :fire_door_installer, valid_until: "2027-06-30"})

    given(:unavailability_recorded, %{
      unavailable_from: "2027-01-13",
      unavailable_to: "2027-01-15"
    })

    command(:assign_installer)
    rejected(:available_in_the_window)
  end

  scenario "leave on the weekend inside a window keeps nobody off the crew" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-15", window_to: "2027-01-18"})
    given(:installer_registered, %{name: "Dan Okafor", region: :north})
    given(:qualification_recorded, %{code: :fire_door_installer, valid_until: "2027-06-30"})

    given(:unavailability_recorded, %{
      unavailable_from: "2027-01-16",
      unavailable_to: "2027-01-17"
    })

    command(:assign_installer)
    expect(:installer_assigned, %{window_from: "2027-01-15", window_to: "2027-01-18"})
  end

  scenario "an installer booked on another order in the window is not booked twice" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-elsewhere",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-12"
    })

    command(:assign_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    rejected(:free_in_the_window)
  end

  scenario "an installer whose other order was installed early is free on its later days" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-13",
      window_to: "2027-01-14"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-elsewhere",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-15"
    })

    given(:booking_ended, %{
      order_id: "order-elsewhere",
      installer_id: "inst-dan",
      last_day: "2027-01-12"
    })

    command(:assign_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    expect(:installer_assigned, %{window_from: "2027-01-13", window_to: "2027-01-14"})
  end

  scenario "a crew member still free through the rescheduled window is kept for it" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:window_rescheduled, %{
      order_id: "order-1",
      window_from: "2027-01-13",
      window_to: "2027-01-14",
      reason: :customer_request
    })

    command(:rebook_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    expect(:installer_assigned, %{window_from: "2027-01-13", window_to: "2027-01-14"})
  end

  scenario "a crew member booked elsewhere in the rescheduled window is released" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_assigned, %{
      order_id: "order-elsewhere",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-19",
      window_to: "2027-01-20"
    })

    given(:window_rescheduled, %{
      order_id: "order-1",
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    command(:rebook_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    expect(:installer_released, %{installer_id: "inst-dan", reason: :window_rescheduled})
  end

  scenario "only a crew member is kept or released for a rescheduled window" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_rescheduled, %{
      order_id: "order-1",
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    command(:rebook_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    rejected(:only_a_crew_member_is_released)
  end

  scenario "a day off recorded after a booking flags it" do
    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-15",
      required_qualifications: [:fire_door_installer]
    })

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:unavailability_recorded, %{
      installer_id: "inst-dan",
      unavailable_from: "2027-01-13",
      unavailable_to: "2027-01-13"
    })

    command(:check_bookings, %{installer_id: "inst-dan"})
    expect(:booking_flagged, %{order_id: "order-1", reason: :unavailable})
  end

  scenario "a certificate cut short after a booking flags it" do
    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-15",
      required_qualifications: [:fire_door_installer]
    })

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-01-12"
    })

    command(:check_bookings, %{installer_id: "inst-dan"})
    expect(:booking_flagged, %{order_id: "order-1", reason: :qualification_expires})
  end

  scenario "a change that breaks no booking is refused" do
    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-15",
      required_qualifications: [:fire_door_installer]
    })

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:unavailability_recorded, %{
      installer_id: "inst-dan",
      unavailable_from: "2027-01-16",
      unavailable_to: "2027-01-17"
    })

    command(:check_bookings, %{installer_id: "inst-dan"})
    rejected(:breaks_a_booking)
  end

  scenario "a day off recorded for an installer checks their bookings" do
    target(:flag_broken_bookings)

    on(:unavailability_recorded, %{
      installer_id: "inst-dan",
      unavailable_from: "2027-01-13",
      unavailable_to: "2027-01-13"
    })

    issues(:check_bookings, %{installer_id: "inst-dan"})
  end

  scenario "a crew member reports the crew on site, on a day of the booking",
    actor: :installer,
    as: "person-dan" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-12T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-12T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-12T07:30:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2027-01-12T08:00:00Z"
    )

    command(:report_from_site, %{order_id: "order-1", installer_id: "inst-dan", report: :on_site})
    expect(:site_reported, %{report: :on_site})
  end

  scenario "a report from site comes only from the installer it names",
    actor: :installer,
    as: "person-ana" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-12T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-12T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-12T07:30:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2027-01-12T08:00:00Z"
    )

    command(:report_from_site, %{order_id: "order-1", installer_id: "inst-dan", report: :on_site})
    rejected(:reported_by_the_installer)
  end

  scenario "an installer not booked on the order does not report from its site",
    actor: :installer,
    as: "person-dan" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-12T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-12T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-12T07:30:00Z"
    )

    command(:report_from_site, %{order_id: "order-1", installer_id: "inst-dan", report: :on_site})
    rejected(:reported_by_the_crew)
  end

  scenario "a report from site comes on a day of the booking",
    actor: :installer,
    as: "person-dan" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-10T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-10T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-10T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-10T07:30:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2027-01-10T08:00:00Z"
    )

    command(:report_from_site, %{order_id: "order-1", installer_id: "inst-dan", report: :on_site})
    rejected(:reported_on_a_day_of_the_booking)
  end

  scenario "an order is reported installed only once the crew is on site",
    actor: :installer,
    as: "person-dan" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-12T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-12T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-12T07:30:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2027-01-12T08:00:00Z"
    )

    command(:report_from_site, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      report: :installed
    })

    rejected(:reported_as_the_site_stands)
  end

  scenario "a site found not ready takes no report until its window moves",
    actor: :installer,
    as: "person-dan" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-12T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-12T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-12T07:30:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2027-01-12T08:00:00Z"
    )

    given(:site_found_not_ready, %{order_id: "order-1", problem: :no_access},
      at: "2027-01-12T08:30:00Z"
    )

    command(:report_from_site, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      report: :on_site
    })

    rejected(:reported_as_the_site_stands)
  end

  scenario "a crew member reports the order installed once on site",
    actor: :installer,
    as: "person-dan" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2027-01-12T07:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2027-01-12T07:10:00Z"
    )

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north},
      at: "2027-01-12T07:20:00Z"
    )

    given(:person_linked, %{installer_id: "inst-dan", person_id: "person-dan"},
      at: "2027-01-12T07:30:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2027-01-12T08:00:00Z"
    )

    given(:crew_arrived_on_site, %{order_id: "order-1"}, at: "2027-01-12T08:30:00Z")

    command(:report_from_site, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      report: :installed
    })

    expect(:site_reported, %{report: :installed})
  end

  scenario "a crew member's report from site is recorded on the order" do
    target(:relay_site_reports)

    on(:site_reported, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      report: :not_ready,
      problem: :no_power
    })

    issues(:report_site_not_ready, %{order_id: "order-1", problem: :no_power})
  end

  scenario "an installed order takes no crew" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})
    given(:order_installed, %{order_id: "order-1"})
    command(:assign_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    rejected(:no_crew_once_installed)
  end

  scenario "an installed order ends its crew member's booking on the day it was installed" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-23T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-11", window_to: "2027-01-15"},
      at: "2026-11-23T10:00:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-11",
        window_to: "2027-01-15"
      },
      at: "2026-11-23T10:05:00Z"
    )

    given(:order_installed, %{order_id: "order-1"}, at: "2027-01-12T15:30:00Z")
    command(:end_booking, %{order_id: "order-1", installer_id: "inst-dan"})
    expect(:booking_ended, %{last_day: "2027-01-12"})
  end

  scenario "a booking does not end before its order is installed" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-15"
    })

    command(:end_booking, %{order_id: "order-1", installer_id: "inst-dan"})
    rejected(:bookings_end_on_installation)
  end

  scenario "an installed order ends every booking of its crew",
    illustrates: :installation_frees_the_crew do
    target(:installation_window)

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-11",
      window_to: "2027-01-15"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-15"
    })

    on(:order_installed, %{order_id: "order-1"})
    issues(:end_booking, %{installer_id: "inst-dan"})
    ended(true)
  end

  scenario "an installer released from another order is free again" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-elsewhere",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-12"
    })

    given(:installer_released, %{
      order_id: "order-elsewhere",
      installer_id: "inst-dan",
      reason: :window_rescheduled
    })

    command(:assign_installer, %{order_id: "order-1", installer_id: "inst-dan"})
    expect(:installer_assigned, %{order_id: "order-1"})
  end

  scenario "an installer is on a crew once" do
    given(:order_accepted, @accepted)
    given(:window_confirmed, %{window_from: "2027-01-12", window_to: "2027-01-13"})
    given(:installer_registered, %{name: "Dan Okafor", region: :north})
    given(:qualification_recorded, %{code: :fire_door_installer, valid_until: "2027-06-30"})

    given(:installer_assigned, %{
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    command(:assign_installer)
    rejected(:on_the_crew_once)
  end

  scenario "a planner releases an installer from the crew" do
    given(:installer_assigned, %{
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    command(:release_installer, %{reason: :planner_decision})
    expect(:installer_released, %{reason: :planner_decision})
  end

  scenario "a rescheduled window releases a booking made for the old one" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:window_rescheduled, %{
      order_id: "order-1",
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    command(:release_installer, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      reason: :window_rescheduled
    })

    expect(:installer_released, %{reason: :window_rescheduled})
  end

  scenario "a release for the old window keeps a booking made for the new one" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:window_rescheduled, %{
      order_id: "order-1",
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    given(:installer_released, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      reason: :planner_decision
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-19",
      window_to: "2027-01-20"
    })

    command(:release_installer, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      reason: :window_rescheduled
    })

    rejected(:rescheduling_keeps_the_new_bookings)
  end

  scenario "nobody off the crew is released" do
    command(:release_installer, %{reason: :planner_decision})
    rejected(:only_a_crew_member_is_released)
  end

  scenario "a confirmed window sets its opening" do
    target(:installation_window)

    on(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    sets(:window_opens)
    state(%{opens_at: "2027-01-12T00:00:00Z"})
  end

  scenario "the window's first day opens it" do
    target(:installation_window)

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    on(:window_opens)
    issues(:open_window, %{order_id: "order-1"})
  end

  # With no given, an order is handed over at 09:00 on 1 January 2026, New Year's Day.
  scenario "an order handed over on a bank holiday is due four hours into the next working day",
    illustrates: :answered_within_four_working_hours do
    target(:answer_clock)
    on(:order_accepted, Map.put(@accepted, :order_id, "order-1"))
    sets(:answer_due)
    state(%{answer_due_at: "2026-01-02T13:00:00Z"})
  end

  scenario "an order handed over at 15:00 with no answer is overdue at 11:00 the next working day",
    illustrates: :answered_within_four_working_hours do
    target(:answer_clock)
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-24T15:00:00Z")
    on(:answer_due)
    issues(:record_answer_overdue, %{order_id: "order-1", due_at: "2026-11-25T11:00:00Z"})
  end

  scenario "another window proposed answers the order, and stops its clock" do
    target(:answer_clock)
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    on(:window_proposed, %{
      order_id: "order-1",
      window_from: "2027-01-25",
      window_to: "2027-01-26"
    })

    cancels(:answer_due)
  end

  scenario "a confirmed window ends the wait for an answer" do
    target(:answer_clock)
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    on(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    ended(true)
  end

  scenario "an order with no answer at its due time is recorded overdue" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-24T15:00:00Z")
    command(:record_answer_overdue, %{order_id: "order-1", due_at: "2026-11-25T11:00:00Z"})
    expect(:answer_overdue, %{due_at: "2026-11-25T11:00:00Z"})
  end

  scenario "an order answered is never recorded overdue" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-24T15:00:00Z")

    given(
      :window_proposed,
      %{order_id: "order-1", window_from: "2027-01-25", window_to: "2027-01-26"},
      at: "2026-11-24T16:00:00Z"
    )

    command(:record_answer_overdue, %{order_id: "order-1", due_at: "2026-11-25T11:00:00Z"})
    rejected(:overdue_only_unanswered)
  end

  scenario "rescheduling asks to keep each crew member booked for the old window",
    illustrates: :rescheduling_keeps_who_it_can do
    target(:installation_window)

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_assigned, %{
      order_id: "order-1",
      installer_id: "inst-ana",
      installer_name: "Ana Kowal",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_released, %{
      order_id: "order-1",
      installer_id: "inst-ana",
      reason: :planner_decision
    })

    on(:window_rescheduled, %{
      order_id: "order-1",
      window_from: "2027-01-19",
      window_to: "2027-01-20",
      reason: :customer_request
    })

    issues(:rebook_installer, %{installer_id: "inst-dan"})
    sets(:window_opens)
    state(%{crew: ["inst-dan"], opens_at: "2027-01-19T00:00:00Z"})
  end

  scenario "Sales reads an order whose window is confirmed and whose kit is on order" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-23T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-23T10:30:00Z"
    )

    given(
      :line_ordered,
      %{
        order_id: "order-1",
        sku: "KD-FD60-LEAF",
        expected_on: "2026-12-09",
        kit_status: :on_order,
        kit_ready_by: "2026-12-09"
      },
      at: "2026-11-23T11:00:00Z"
    )

    query(:order_status, %{order_id: "order-1"})

    answers(%{
      order_reference: nil,
      region: :north,
      stage: :kitting,
      confirmed_from: "2027-01-12",
      confirmed_to: "2027-01-13",
      kit_status: :on_order,
      crew_assigned: false,
      received_at: "2026-11-23T09:00:00.000000Z",
      window_confirmed_at: "2026-11-23T10:30:00.000000Z",
      kitting_at: "2026-11-23T11:00:00.000000Z",
      installed_at: nil
    })
  end

  scenario "Sales reads the reference field service gave an order" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:order_numbered, %{
      series: "KO",
      order_id: "order-1",
      number: 93,
      order_reference: "KO-0093"
    })

    query(:order_status, %{order_id: "order-1"})
    answers(%{order_reference: "KO-0093", quote_reference: "Q-2026-0412", stage: :received})
  end

  scenario "a direct order's status names no quote" do
    given(
      :order_accepted,
      @accepted |> Map.delete(:quote_reference) |> Map.put(:order_id, "order-1")
    )

    query(:order_status, %{order_id: "order-1"})
    answers(%{quote_reference: nil, status: :received})
  end

  scenario "a rescheduled window keeps what the timeline planned before" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-23T09:00:00Z")

    given(:order_numbered, %{
      series: "KO",
      order_id: "order-1",
      number: 84,
      order_reference: "KO-0084"
    })

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-23T10:30:00Z"
    )

    given(
      :window_rescheduled,
      %{
        order_id: "order-1",
        window_from: "2027-01-19",
        window_to: "2027-01-20",
        reason: :customer_request
      },
      at: "2026-11-24T10:30:00Z"
    )

    query(:order_timeline, %{order_id: "order-1"})

    answers([
      %{stage: :received, order_reference: "KO-0084", previous_planned_at: nil},
      %{stage: :window_confirmed, previous_planned_at: nil},
      %{stage: :kitting, previous_planned_at: nil},
      %{stage: :kitted, previous_planned_at: nil},
      %{
        stage: :scheduled,
        planned_at: "2027-01-18T00:00:00.000000Z",
        previous_planned_at: "2027-01-11T00:00:00.000000Z"
      },
      %{
        stage: :on_site,
        planned_at: "2027-01-19T00:00:00.000000Z",
        previous_planned_at: "2027-01-12T00:00:00.000000Z"
      },
      %{
        stage: :installed,
        planned_at: "2027-01-21T00:00:00.000000Z",
        previous_planned_at: "2027-01-14T00:00:00.000000Z"
      }
    ])
  end

  scenario "a crew for a Monday window is planned by the Friday before" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-23T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-18", window_to: "2027-01-19"},
      at: "2026-11-23T10:30:00Z"
    )

    query(:order_timeline, %{order_id: "order-1"})

    answers([
      %{stage: :received},
      %{stage: :window_confirmed},
      %{stage: :kitting},
      %{stage: :kitted},
      %{stage: :scheduled, planned_at: "2027-01-15T00:00:00.000000Z"},
      %{stage: :on_site, planned_at: "2027-01-18T00:00:00.000000Z"},
      %{stage: :installed, planned_at: "2027-01-20T00:00:00.000000Z"}
    ])
  end

  scenario "the planner reads an order's lines" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))
    query(:order_lines, %{order_id: "order-1"})

    answers([
      %{
        position: 1,
        line_id: "line-1",
        product_label: "FD60 fire doorset, double leaf",
        quantity: 4,
        required_qualifications: [:fire_door_installer],
        install_minutes_per_unit: 240,
        install_minutes: 960
      }
    ])
  end

  scenario "an order's history says what each change replaced", illustrates: :what_changed do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-23T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-23T10:00:00Z"
    )

    given(
      :installer_assigned,
      %{
        order_id: "order-1",
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        window_from: "2027-01-12",
        window_to: "2027-01-13"
      },
      at: "2026-11-23T10:05:00Z"
    )

    given(:site_found_not_ready, %{order_id: "order-1", problem: :openings_not_ready},
      at: "2027-01-12T08:00:00Z"
    )

    given(
      :window_rescheduled,
      %{
        order_id: "order-1",
        window_from: "2027-01-26",
        window_to: "2027-01-27",
        reason: :site_not_ready
      },
      at: "2027-01-12T10:00:00Z"
    )

    given(
      :installer_released,
      %{order_id: "order-1", installer_id: "inst-dan", reason: :window_rescheduled},
      at: "2027-01-12T10:00:01Z"
    )

    query(:order_history, %{order_id: "order-1"})

    answers([
      %{fact: :received, position: 1, occurred_at: "2026-11-23T09:00:00.000000Z"},
      %{fact: :window_confirmed, window_from: "2027-01-12", window_to: "2027-01-13"},
      %{fact: :installer_assigned, installer_id: "inst-dan", installer_name: "Dan Okafor"},
      %{fact: :site_not_ready, site_problem: :openings_not_ready},
      %{
        fact: :window_rescheduled,
        window_from: "2027-01-26",
        window_to: "2027-01-27",
        replaced_from: "2027-01-12",
        replaced_to: "2027-01-13",
        reschedule_reason: :site_not_ready
      },
      %{
        fact: :installer_released,
        installer_id: "inst-dan",
        installer_name: "Dan Okafor",
        release_reason: :window_rescheduled
      }
    ])
  end

  scenario "an order Sales never handed over has no status" do
    query(:order_status, %{order_id: "order-unknown"})
    answers(nil)
  end

  scenario "the board leaves out an order installed before `from`",
    illustrates: :bounded_by_from do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-done"),
      at: "2026-01-05T09:00:00Z"
    )

    given(:order_installed, %{order_id: "order-done"}, at: "2026-02-02T15:00:00Z")

    given(:order_accepted, Map.put(@accepted, :order_id, "order-open"),
      at: "2026-03-02T09:00:00Z"
    )

    query(:schedule_board, %{from: "2026-03-01"})
    answers([%{order_id: "order-open"}])
  end

  scenario "the timeline of every order leaves out one installed before `from`",
    illustrates: :bounded_by_from do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-done"),
      at: "2026-01-05T09:00:00Z"
    )

    given(:order_installed, %{order_id: "order-done"}, at: "2026-02-02T15:00:00Z")

    given(:order_accepted, Map.put(@accepted, :order_id, "order-open"),
      at: "2026-03-02T09:00:00Z"
    )

    query(:order_timeline, %{from: "2026-03-01"})

    answers(
      for stage <- [
            :received,
            :window_confirmed,
            :kitting,
            :kitted,
            :scheduled,
            :on_site,
            :installed
          ],
          do: %{order_id: "order-open", stage: stage}
    )
  end

  scenario "the board shows the crew and puts the earliest window first",
    illustrates: :open_orders_by_window do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-late"))

    given(:window_confirmed, %{
      order_id: "order-late",
      window_from: "2027-01-19",
      window_to: "2027-01-20"
    })

    given(:order_accepted, Map.put(@accepted, :order_id, "order-early"))

    given(:window_confirmed, %{
      order_id: "order-early",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_assigned, %{
      order_id: "order-early",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:order_accepted, Map.put(@accepted, :order_id, "order-new"))
    query(:schedule_board)

    answers([
      %{
        order_id: "order-early",
        stage: :scheduled,
        crew: [
          %{
            installer_id: "inst-dan",
            name: "Dan Okafor",
            window_from: "2027-01-12",
            window_to: "2027-01-13"
          }
        ]
      },
      %{order_id: "order-late", stage: :window_confirmed, crew: []},
      %{order_id: "order-new", stage: :received, status: :received}
    ])
  end

  scenario "the timeline plans each stage, and marks those reached" do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"), at: "2026-11-23T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-23T10:30:00Z"
    )

    query(:order_timeline, %{order_id: "order-1"})

    answers([
      %{
        stage: :received,
        position: 1,
        planned_at: "2026-11-23T09:00:00.000000Z",
        reached_at: "2026-11-23T09:00:00.000000Z"
      },
      %{
        stage: :window_confirmed,
        position: 2,
        planned_at: "2026-11-23T13:00:00.000000Z",
        reached_at: "2026-11-23T10:30:00.000000Z"
      },
      %{stage: :kitting, position: 3, planned_at: "2026-11-23T10:30:00.000000Z", reached_at: nil},
      %{stage: :kitted, position: 4, planned_at: nil, reached_at: nil},
      %{
        stage: :scheduled,
        position: 5,
        planned_at: "2027-01-11T00:00:00.000000Z",
        reached_at: nil
      },
      %{stage: :on_site, position: 6, planned_at: "2027-01-12T00:00:00.000000Z", reached_at: nil},
      %{
        stage: :installed,
        position: 7,
        planned_at: "2027-01-14T00:00:00.000000Z",
        reached_at: nil
      }
    ])
  end

  scenario "parts decide the start when a qualified crew is free",
    illustrates: [:a_qualified_crew_of_two, :parts_or_crew] do
    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-ana",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    query(:estimate_installation_window, %{
      required_qualifications: "fire_door_installer",
      install_hours: 20,
      parts_lead_days: 15,
      requested_from: "2026-12-01",
      postcode: "LS11 5QR",
      as_of: "2026-11-23"
    })

    answers(%{
      earliest_start: "2026-12-08",
      estimated_end: "2026-12-09",
      limited_by: :parts,
      qualified_installers: 2
    })
  end

  scenario "a certificate expiring in December leaves no crew of two for January until renewed",
    illustrates: [:a_qualified_crew_of_two, :parts_or_crew] do
    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_registered, %{
      installer_id: "inst-sam",
      name: "Sam Whitfield",
      region: :north
    })

    given(:qualification_recorded, %{
      installer_id: "inst-sam",
      code: :fire_door_installer,
      valid_until: "2026-12-04"
    })

    given(:installer_registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-ana",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-other",
      installer_id: "inst-ana",
      installer_name: "Ana Kowal",
      window_from: "2027-01-11",
      window_to: "2027-01-15"
    })

    query(:estimate_installation_window, %{
      required_qualifications: "fire_door_installer",
      install_hours: 20,
      parts_lead_days: 5,
      requested_from: "2027-01-11",
      postcode: "LS11 5QR",
      as_of: "2026-11-23"
    })

    answers(%{
      earliest_start: "2027-01-18",
      estimated_end: "2027-01-19",
      limited_by: :crew,
      qualified_installers: 2
    })
  end

  scenario "a window confirmed with no crew yet keeps the region's only pair from the estimate",
    illustrates: [:promised_days_held, :parts_or_crew] do
    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-ana",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    # Four FD60 doorsets for Leeds, confirmed for 11–13 January, with no crew booked.
    given(:order_accepted, Map.put(@accepted, :order_id, "order-promised"))

    given(:window_confirmed, %{
      order_id: "order-promised",
      window_from: "2027-01-11",
      window_to: "2027-01-13"
    })

    query(:estimate_installation_window, %{
      required_qualifications: "fire_door_installer",
      install_hours: 20,
      parts_lead_days: 5,
      requested_from: "2027-01-11",
      postcode: "LS11 5QR",
      as_of: "2026-11-23"
    })

    answers(%{
      earliest_start: "2027-01-14",
      estimated_end: "2027-01-15",
      limited_by: :crew,
      qualified_installers: 2
    })
  end

  scenario "a job two would take three weeks over is planned for three installers",
    illustrates: [:a_larger_crew_for_a_long_job, :parts_or_crew] do
    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_registered, %{installer_id: "inst-ana", name: "Ana Kowal", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-ana",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_registered, %{
      installer_id: "inst-joe",
      name: "Joe Barraclough",
      region: :north
    })

    given(:qualification_recorded, %{
      installer_id: "inst-joe",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    # 200 crew hours: 13 working days for two, 9 for three.
    query(:estimate_installation_window, %{
      required_qualifications: "fire_door_installer",
      install_hours: 200,
      parts_lead_days: 5,
      requested_from: "2027-01-11",
      postcode: "LS11 5QR",
      as_of: "2026-11-23"
    })

    answers(%{
      earliest_start: "2027-01-11",
      estimated_end: "2027-01-21",
      limited_by: :parts,
      qualified_installers: 3,
      crew_size: 3
    })
  end

  scenario "a job too big for four in a window is limited by its size",
    illustrates: :parts_or_crew do
    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    query(:estimate_installation_window, %{
      required_qualifications: "fire_door_installer",
      install_hours: 400,
      parts_lead_days: 5,
      requested_from: "2027-01-11",
      postcode: "LS11 5QR",
      as_of: "2026-11-23"
    })

    answers(%{earliest_start: nil, limited_by: :size, crew_size: nil})
  end

  scenario "an installer booked elsewhere names the order in the way",
    illustrates: :each_check_and_the_conflict do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:order_accepted, Map.put(@accepted, :order_id, "order-other"))

    given(:order_numbered, %{
      series: "KO",
      order_id: "order-other",
      number: 90,
      order_reference: "KO-0090"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_assigned, %{
      order_id: "order-other",
      installer_id: "inst-dan",
      installer_name: "Dan Okafor",
      window_from: "2027-01-11",
      window_to: "2027-01-12"
    })

    query(:suggest_crew, %{order_id: "order-1"})

    answers([
      %{
        installer_id: "inst-dan",
        fit: :booked,
        holds_qualifications: true,
        valid_through_window: true,
        available: true,
        free: false,
        conflict_order_id: "order-other",
        conflict_order_reference: "KO-0090",
        conflict_from: "2027-01-11",
        conflict_to: "2027-01-12"
      }
    ])
  end

  scenario "the planner sees who fits the crew, and what keeps the others off it",
    illustrates: :suitable_first do
    given(:order_accepted, Map.put(@accepted, :order_id, "order-1"))

    given(:window_confirmed, %{
      order_id: "order-1",
      window_from: "2027-01-12",
      window_to: "2027-01-13"
    })

    given(:installer_registered, %{installer_id: "inst-dan", name: "Dan Okafor", region: :north})

    given(:qualification_recorded, %{
      installer_id: "inst-dan",
      code: :fire_door_installer,
      valid_until: "2027-06-30"
    })

    given(:installer_registered, %{
      installer_id: "inst-sam",
      name: "Sam Whitfield",
      region: :north
    })

    given(:qualification_recorded, %{
      installer_id: "inst-sam",
      code: :fire_door_installer,
      valid_until: "2026-12-04"
    })

    given(:installer_registered, %{installer_id: "inst-raj", name: "Raj Patel", region: :midlands})

    given(:qualification_recorded, %{
      installer_id: "inst-raj",
      code: :fire_door_installer,
      valid_until: "2028-01-31"
    })

    given(:installer_registered, %{installer_id: "inst-eve", name: "Eve Marsh", region: :north})
    query(:suggest_crew, %{order_id: "order-1"})

    answers([
      %{installer_id: "inst-dan", fit: :suitable, in_region: true},
      %{installer_id: "inst-raj", fit: :suitable, in_region: false},
      %{installer_id: "inst-sam", fit: :qualification_expires, valid_until: "2026-12-04"},
      %{installer_id: "inst-eve", fit: :missing_qualification}
    ])
  end

  # What an AI assistant sees of orders: three queries it finds when it searches, none of whose
  # answers names a customer, a site or a person. Where an order stands, the schedule, an order's history
  # and the crew suggestions stay hidden, since they do; so does every command, each a decision
  # towards the customer or about a crew.
  @behaviour EhosContract.Assistant

  alias EhosContract.Assistant.Capability

  @impl EhosContract.Assistant
  def exposure(%Capability{name: name})
      when name in [:order_lines, :order_timeline, :estimate_installation_window],
      do: :listed

  def exposure(%Capability{}), do: :hidden

  @impl EhosContract.Assistant
  def guidance(%Capability{name: :order_lines}),
    do:
      "An order's lines as accepted: products, configuration, quantities, components and crew " <>
        "minutes. It needs the order id; kit_lines shows it beside the order's reference."

  def guidance(%Capability{name: :order_timeline}),
    do:
      "Each order's stages, with when each was planned and when it was reached. Use it to say " <>
        "whether an order is on plan; after a change of plan it also keeps the plan it replaced."

  def guidance(%Capability{name: :estimate_installation_window}),
    do:
      "Estimates the earliest start a qualified crew could make for a job. Ask the person for " <>
        "the qualification codes, the crew hours, the days until the parts are in, the " <>
        "requested start date and the site's postcode; do not invent them. It is an estimate, " <>
        "not a booking."

  def guidance(%Capability{}), do: nil
end
