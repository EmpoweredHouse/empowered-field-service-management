defmodule KestrowFieldService.Processes.OrderToInstallation do
  @moduledoc """
  An order, from the moment Sales hands it over to the moment the crew reports it installed: the
  stages it goes through across `Orders` and `Kitting`, and the two promises fulfilment makes
  about each one.

  A promise's window is a fixed time from the event that opens it, so "installed by the end of
  the window" counts from the window's first day, and a window spans at most 14 days
  (`window_at_most_two_weeks`). docs/platform-issues.md says what changes once a promise can end
  at a time an event names.

  The answer is due four working hours after the handover (09:00 to 17:00 in London, Monday to
  Friday but bank holidays), which no fixed time is: an order handed over on the Thursday evening
  before Easter is due at 13:00 on the Tuesday. So `window_answered_within_four_hours` counts the
  longest that can take, five days, and is never broken where the business is not; `Orders`'
  `answer_clock` records `answer_overdue` at the hour itself, and
  `KestrowFieldService.Planning` judges the promise by that hour
  (`KestrowFieldService.Fulfilment.WorkingHours`).
  """

  use EhosContract.Process,
    id: "kestrow-field-service.order_to_installation",
    domain: KestrowFieldService.Domain,
    label: "An order, from its handover by Sales to installed on site",
    accountable: :planner

  alias KestrowFieldService.Contracts.{Kitting, Orders}

  correlate(:order_id)

  @order %{
    order_id: "order-1",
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
        configuration: [],
        quantity: 4,
        components: [],
        required_qualifications: [:fire_door_installer],
        install_minutes_per_unit: 240
      }
    ]
  }

  # The order is numbered as it is accepted, and the kit's lines open with it; the warehouse works
  # on them once it is answered.
  stage(:received, "Received",
    include: [{Orders, [:order_accepted, :order_numbered]}, {Kitting, :line_opened}]
  )

  stage(:window_confirmed, "Window confirmed",
    include: [{Orders, [:window_proposed, :window_confirmed, :window_rescheduled]}]
  )

  stage(:kitting, "Kitting",
    include: [{Kitting, [:line_confirmed_in_stock, :line_ordered, :line_received]}]
  )

  stage(:kitted, "Kitted", include: [{Kitting, :kitting_completed}])
  stage(:scheduled, "Scheduled", include: [{Orders, [:installer_assigned, :installer_released]}])

  stage(:on_site, "On site",
    include: [{Orders, [:window_opened, :crew_arrived_on_site, :site_found_not_ready]}]
  )

  stage(:installed, "Installed", include: [{Orders, :order_installed}])

  ends_on(:order_installed)

  promise :window_answered_within_four_hours do
    from(:order_accepted)
    eventually(:window_confirmed)
    or_else(:window_proposed)
    within({5, :day})

    source(
      "Fulfilment's answer to Sales within four working hours: a confirmed window, or another " <>
        "one proposed"
    )
  end

  promise :installed_within_the_window do
    from(:window_opened)
    eventually(:order_installed)
    or_else(:window_rescheduled)
    within({14, :day})
    source("A confirmed window is kept: the order is installed in it, or rescheduled")
  end

  scenario "a window confirmed two hours after the order — kept",
    verdict: :satisfied,
    via: :eventually do
    given(:order_accepted, @order, at: "2026-11-24T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-24T11:00:00Z"
    )

    promise(:window_answered_within_four_hours, at: "2026-11-24T18:00:00Z")
  end

  scenario "another window proposed within the hour — kept the other way",
    verdict: :satisfied,
    via: :or_else do
    given(:order_accepted, @order, at: "2026-11-24T09:00:00Z")

    given(
      :window_proposed,
      %{order_id: "order-1", window_from: "2027-01-25", window_to: "2027-01-26"},
      at: "2026-11-24T09:40:00Z"
    )

    promise(:window_answered_within_four_hours, at: "2026-11-24T18:00:00Z")
  end

  scenario "an order left unanswered all week — broken", verdict: :violated do
    given(:order_accepted, @order, at: "2026-11-24T12:00:00Z")
    promise(:window_answered_within_four_hours, at: "2026-11-30T12:00:00Z")
  end

  scenario "an order accepted an hour ago — still in progress", verdict: :pending do
    given(:order_accepted, @order, at: "2026-11-24T12:00:00Z")
    promise(:window_answered_within_four_hours, at: "2026-11-24T13:00:00Z")
  end

  scenario "installed on the window's second day — kept", verdict: :satisfied, via: :eventually do
    given(:order_accepted, @order, at: "2026-11-24T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-24T11:00:00Z"
    )

    given(:window_opened, %{order_id: "order-1"}, at: "2027-01-12T00:00:00Z")
    given(:crew_arrived_on_site, %{order_id: "order-1"}, at: "2027-01-12T07:30:00Z")
    given(:order_installed, %{order_id: "order-1"}, at: "2027-01-13T15:00:00Z")
    promise(:installed_within_the_window, at: "2027-01-31T00:00:00Z")
  end

  scenario "a site not ready, rescheduled — kept the other way",
    verdict: :satisfied,
    via: :or_else do
    given(:order_accepted, @order, at: "2026-11-24T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-24T11:00:00Z"
    )

    given(:window_opened, %{order_id: "order-1"}, at: "2027-01-12T00:00:00Z")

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

    promise(:installed_within_the_window, at: "2027-01-31T00:00:00Z")
  end

  scenario "a window that passed with nothing installed and nothing rescheduled — broken",
    verdict: :violated do
    given(:order_accepted, @order, at: "2026-11-24T09:00:00Z")

    given(
      :window_confirmed,
      %{order_id: "order-1", window_from: "2027-01-12", window_to: "2027-01-13"},
      at: "2026-11-24T11:00:00Z"
    )

    given(:window_opened, %{order_id: "order-1"}, at: "2027-01-12T00:00:00Z")
    promise(:installed_within_the_window, at: "2027-01-27T00:00:00Z")
  end
end
