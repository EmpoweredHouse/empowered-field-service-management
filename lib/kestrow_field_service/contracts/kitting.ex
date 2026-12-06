defmodule KestrowFieldService.Contracts.Kitting do
  @moduledoc """
  The kit an order needs. When Sales hands an order over, a kit line opens for each SKU its
  components name. A SKU the warehouse counted enough of counts as in stock; one it has no stock
  record of, or too little, counts as to be ordered, ready after its lead days. The warehouse
  then marks each line in stock, ordered from the supplier (with the day it is expected) or
  received. Each line's event carries the kit's status and the day it will be ready, and the mark
  that makes every line ready completes the kit.

  A stock count is not reserved by a kit: two kits may count on the same units until the
  warehouse marks a line in stock.
  """

  # The id types every event this contract records ("kestrow-field-service.kitting.<event>"):
  # renaming it later leaves the log's earlier rows unread as those events.
  use EhosContract.Contract,
    domain: KestrowFieldService.Domain,
    context: :fulfilment,
    id: "kestrow-field-service.kitting"

  consumes(KestrowFieldService.Contracts.Orders, [:order_accepted, :order_numbered])

  aggregate :stock_item, "Stock of a SKU" do
    identity(:sku)

    command :record_stock, "Record a stock count",
      by: [:warehouse, :sample_data],
      emits: :stock_counted,
      rejects: :count_not_negative do
      field(:on_hand, :integer)
      constraint(:count_not_negative, "A stock count is never below zero")
    end

    event :stock_counted, "Stock counted" do
      field(:on_hand, :integer)
    end
  end

  dcb :kit_line, "A line of an order's kit" do
    identity([:order_id, :sku])

    # Every line of the order, to know the kit's status, the latest count of this SKU, and the
    # order's reference, which each line opened carries.
    consults(:order_numbered, match: :order_id)
    consults(:line_opened, match: :order_id)
    consults(:line_confirmed_in_stock, match: :order_id)
    consults(:line_ordered, match: :order_id)
    consults(:line_received, match: :order_id)
    consults(:stock_counted, match: :sku)

    state do
      field(:lines, {:list, :kit_line_view}, default: [])
      field(:on_hand, :integer, optional: true)
      field(:order_reference, :string, optional: true)
    end

    invariant(:line_opened_once, "A kit line is opened once")
    invariant(:only_an_open_line_is_marked, "The warehouse marks only a line the kit has")
    invariant(:a_ready_line_stays_ready, "A line in stock or received is not marked again")

    # Issued by `open_kit`, never by a person; the seed opens its sample orders' kits itself,
    # since a new policy takes what the log already holds as history.
    command :open_kit_line, "Open a kit line for a component",
      by: :sample_data,
      emits: :line_opened,
      rejects: :line_opened_once do
      field(:label, :string)
      field(:quantity, :integer)
      field(:lead_days, :integer)
    end

    command(:mark_in_stock, "Mark the line in stock",
      by: [:warehouse, :sample_data],
      emits: [:line_confirmed_in_stock, :kitting_completed],
      rejects: [:only_an_open_line_is_marked, :a_ready_line_stays_ready]
    )

    command :mark_ordered, "Mark the line ordered from the supplier",
      by: [:warehouse, :sample_data],
      emits: :line_ordered,
      rejects: [:only_an_open_line_is_marked, :a_ready_line_stays_ready] do
      field(:expected_on, :date)
    end

    command(:mark_received, "Mark the line received from the supplier",
      by: [:warehouse, :sample_data],
      emits: [:line_received, :kitting_completed],
      rejects: [:only_an_open_line_is_marked, :a_ready_line_stays_ready]
    )

    event :line_opened, "Kit line opened" do
      field(:order_reference, :string, optional: true)
      field(:label, :string)
      field(:quantity, :integer)
      field(:lead_days, :integer)
      field(:from_stock, :boolean, label: "Counts as in stock")
      field(:ready_by, :date)
      field(:kit_status, :kit_status)
      field(:kit_ready_by, :date)
    end

    event :line_confirmed_in_stock, "Line confirmed in stock" do
      field(:kit_status, :kit_status)
      field(:kit_ready_by, :date)
    end

    event :line_ordered, "Line ordered from the supplier" do
      field(:expected_on, :date)
      field(:kit_status, :kit_status)
      field(:kit_ready_by, :date)
    end

    event :line_received, "Line received from the supplier" do
      field(:kit_status, :kit_status)
      field(:kit_ready_by, :date)
    end

    event(:kitting_completed, "Kit complete")
  end

  policy :open_kit, "An accepted order opens its kit",
    handles: :order_accepted,
    issues: :open_kit_line,
    delivery: :at_least_once,
    idempotency: [key: :event_id, owner: :infrastructure] do
    constraint(
      :one_line_per_sku,
      "One kit line for each SKU: its quantity is each line's quantity times the component's, " <>
        "summed over the order, with the longest lead time"
    )
  end

  read_model :kit_lines, "The lines of each order's kit",
    projects: [:line_opened, :line_confirmed_in_stock, :line_ordered, :line_received],
    table: "kit_lines",
    key: [:order_id, :sku] do
    field(:order_id, :id)
    field(:order_reference, :string, optional: true)
    field(:sku, :id)
    field(:label, :string)
    field(:quantity, :integer)
    field(:lead_days, :integer)
    field(:from_stock, :boolean)
    field(:status, :line_status)
    field(:ready_by, :date)
    field(:expected_on, :date, optional: true)
  end

  read_model :stock_levels, "What the warehouse last counted of each SKU",
    projects: :stock_counted,
    table: "stock_levels",
    key: :sku do
    field(:sku, :id)
    field(:on_hand, :integer)
    field(:counted_at, :timestamp)
  end

  query :kit_lines, "The lines of the kits",
    reads: :kit_lines,
    by: [:warehouse, :planner] do
    param(:order_id, :id, optional: true, label: "One order's kit; every kit when left out")

    param(:from, :date,
      optional: true,
      label:
        "Without an order, lines settled since this day; four weeks before today when left out"
    )

    constraint(
      :bounded_by_from,
      "Without an order, it answers every line still open or ordered, and those in stock or " <>
        "received ready since `from`, so it does not grow with the log"
    )
  end

  query(:stock_levels, "Stock on hand", reads: :stock_levels, by: [:warehouse, :planner])

  scenario "the warehouse counts a SKU" do
    command(:record_stock, %{sku: "KD-HINGE-SS", on_hand: 120})
    expect(:stock_counted, %{on_hand: 120})
  end

  scenario "a count below zero is refused" do
    command(:record_stock, %{sku: "KD-HINGE-SS", on_hand: -1})
    rejected(:count_not_negative)
  end

  scenario "an accepted order opens one line per SKU", illustrates: :one_line_per_sku do
    on(:order_accepted, %{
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
          components: [
            %{sku: "KD-FD60-LEAF", label: "FD60 door leaf", quantity: 2, lead_days: 15},
            %{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 6, lead_days: 2}
          ],
          required_qualifications: [:fire_door_installer],
          install_minutes_per_unit: 240
        },
        %{
          line_id: "line-2",
          product_label: "FD30 fire doorset, single leaf",
          configuration: [],
          quantity: 2,
          components: [
            %{sku: "KD-HINGE-SS", label: "Stainless hinge", quantity: 3, lead_days: 4}
          ],
          required_qualifications: [:fire_door_installer],
          install_minutes_per_unit: 180
        }
      ]
    })

    issues(:open_kit_line, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      quantity: 8,
      lead_days: 15
    })

    issues(:open_kit_line, %{
      order_id: "order-1",
      sku: "KD-HINGE-SS",
      quantity: 30,
      lead_days: 4
    })
  end

  scenario "a SKU counted in stock opens ready to pick" do
    given(:stock_counted, %{sku: "KD-HINGE-SS", on_hand: 120}, at: "2026-11-20T08:00:00Z")

    command(:open_kit_line, %{
      order_id: "order-1",
      sku: "KD-HINGE-SS",
      label: "Stainless hinge",
      quantity: 30,
      lead_days: 4
    })

    expect(:line_opened, %{from_stock: true, kit_status: :to_pick})
  end

  scenario "a kit line carries its order's reference" do
    given(:order_numbered, %{
      series: "KO",
      order_id: "order-1",
      number: 93,
      order_reference: "KO-0093"
    })

    command(:open_kit_line, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15
    })

    expect(:line_opened, %{order_reference: "KO-0093", from_stock: false})
  end

  scenario "a SKU with no stock record opens to be ordered, ready after its lead days" do
    command(:open_kit_line, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15
    })

    expect(:line_opened, %{from_stock: false, kit_status: :to_order})
  end

  scenario "a kit line is opened once" do
    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15,
      from_stock: false,
      ready_by: "2026-12-08",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    command(:open_kit_line, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15
    })

    rejected(:line_opened_once)
  end

  scenario "the warehouse orders the leaves from the supplier" do
    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15,
      from_stock: false,
      ready_by: "2026-12-08",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    command(:mark_ordered, %{order_id: "order-1", sku: "KD-FD60-LEAF", expected_on: "2026-12-04"})

    expect(:line_ordered, %{
      expected_on: "2026-12-04",
      kit_status: :on_order,
      kit_ready_by: "2026-12-04"
    })
  end

  scenario "the last line received completes the kit" do
    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15,
      from_stock: false,
      ready_by: "2026-12-08",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-HINGE-SS",
      label: "Stainless hinge",
      quantity: 30,
      lead_days: 4,
      from_stock: true,
      ready_by: "2026-11-23",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    given(:line_confirmed_in_stock, %{
      order_id: "order-1",
      sku: "KD-HINGE-SS",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    given(:line_ordered, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      expected_on: "2026-12-04",
      kit_status: :on_order,
      kit_ready_by: "2026-12-04"
    })

    command(:mark_received, %{order_id: "order-1", sku: "KD-FD60-LEAF"})
    expect(:line_received, %{kit_status: :ready})
    expect(:kitting_completed)
  end

  scenario "a line in stock while another is still on order leaves the kit on order" do
    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15,
      from_stock: false,
      ready_by: "2026-12-08",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    given(:line_ordered, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      expected_on: "2026-12-04",
      kit_status: :on_order,
      kit_ready_by: "2026-12-04"
    })

    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-HINGE-SS",
      label: "Stainless hinge",
      quantity: 30,
      lead_days: 4,
      from_stock: true,
      ready_by: "2026-11-23",
      kit_status: :on_order,
      kit_ready_by: "2026-12-04"
    })

    command(:mark_in_stock, %{order_id: "order-1", sku: "KD-HINGE-SS"})
    expect(:line_confirmed_in_stock, %{kit_status: :on_order})
  end

  scenario "a line the kit does not have is not marked" do
    command(:mark_in_stock, %{order_id: "order-1", sku: "KD-UNKNOWN"})
    rejected(:only_an_open_line_is_marked)
  end

  scenario "a line received is not ordered again" do
    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15,
      from_stock: false,
      ready_by: "2026-12-08",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    given(:line_received, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      kit_status: :ready,
      kit_ready_by: "2026-12-04"
    })

    command(:mark_ordered, %{order_id: "order-1", sku: "KD-FD60-LEAF", expected_on: "2026-12-10"})
    rejected(:a_ready_line_stays_ready)
  end

  scenario "the warehouse sees an order's kit, line by line" do
    given(:line_opened, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      label: "FD60 door leaf",
      quantity: 8,
      lead_days: 15,
      from_stock: false,
      ready_by: "2026-12-08",
      kit_status: :to_order,
      kit_ready_by: "2026-12-08"
    })

    given(:line_ordered, %{
      order_id: "order-1",
      sku: "KD-FD60-LEAF",
      expected_on: "2026-12-04",
      kit_status: :on_order,
      kit_ready_by: "2026-12-04"
    })

    given(:line_opened, %{
      order_id: "order-2",
      sku: "KD-HINGE-SS",
      label: "Stainless hinge",
      quantity: 30,
      lead_days: 4,
      from_stock: true,
      ready_by: "2026-11-23",
      kit_status: :to_pick,
      kit_ready_by: "2026-11-23"
    })

    query(:kit_lines, %{order_id: "order-1"})

    answers([
      %{sku: "KD-FD60-LEAF", status: :ordered, expected_on: "2026-12-04", quantity: 8}
    ])
  end

  scenario "every kit leaves out a line settled before `from`", illustrates: :bounded_by_from do
    given(
      :line_opened,
      %{
        order_id: "order-2",
        sku: "KD-HINGE-SS",
        label: "Stainless hinge",
        quantity: 30,
        lead_days: 4,
        from_stock: true,
        ready_by: "2026-01-10",
        kit_status: :to_pick,
        kit_ready_by: "2026-01-10"
      },
      at: "2026-01-10T09:00:00Z"
    )

    given(
      :line_confirmed_in_stock,
      %{order_id: "order-2", sku: "KD-HINGE-SS", kit_status: :ready, kit_ready_by: "2026-01-12"},
      at: "2026-01-12T10:00:00Z"
    )

    given(
      :line_opened,
      %{
        order_id: "order-1",
        sku: "KD-FD60-LEAF",
        label: "FD60 door leaf",
        quantity: 8,
        lead_days: 15,
        from_stock: false,
        ready_by: "2026-03-17",
        kit_status: :to_order,
        kit_ready_by: "2026-03-17"
      },
      at: "2026-03-02T09:00:00Z"
    )

    query(:kit_lines, %{from: "2026-03-01"})
    answers([%{order_id: "order-1", sku: "KD-FD60-LEAF", status: :open}])
  end

  scenario "the warehouse sees the last count of each SKU" do
    given(:stock_counted, %{sku: "KD-HINGE-SS", on_hand: 120})
    given(:stock_counted, %{sku: "KD-HINGE-SS", on_hand: 90})
    query(:stock_levels)
    answers([%{sku: "KD-HINGE-SS", on_hand: 90}])
  end

  # What an AI assistant sees of kitting: the stock on hand and a stock count are its own tools,
  # and the kit lines and their marks are found when it searches. None of them names a person or
  # a price. The person confirms each command (the domain says so).
  @behaviour EhosContract.Assistant

  alias EhosContract.Assistant.Capability

  @impl EhosContract.Assistant
  def exposure(%Capability{name: name}) when name in [:stock_levels, :record_stock], do: :featured

  def exposure(%Capability{name: name})
      when name in [:kit_lines, :mark_ordered, :mark_received, :mark_in_stock],
      do: :listed

  def exposure(%Capability{}), do: :hidden

  @impl EhosContract.Assistant
  def guidance(%Capability{name: :stock_levels}),
    do:
      "Use to answer how much of a SKU the warehouse holds. Each row is the last count of one " <>
        "SKU, with when it was counted; a SKU never counted has no row. The figure is the last " <>
        "count recorded, not a live total: tell the person when it was counted."

  def guidance(%Capability{name: :record_stock}),
    do:
      "Use when the person has counted a SKU and gives the number on hand. Ask for the SKU and " <>
        "the number if either is missing; never work the number out from kits or orders. The " <>
        "count replaces the last one; it does not add to it. Show the person the current count " <>
        "from stock_levels before they confirm."

  def guidance(%Capability{name: :kit_lines}),
    do:
      "Lists the components each order's kit needs, with whether each is in stock, ordered or " <>
        "received and when it is expected. Use it to say what an order is still waiting for, " <>
        "and to find the order id and SKU that mark_ordered, mark_received and mark_in_stock need. " <>
        "Without an order id it leaves out lines settled more than four weeks ago; pass from " <>
        "to go further back."

  def guidance(%Capability{name: :mark_ordered}),
    do:
      "Use only when the person says the component was ordered from the supplier. Ask for the " <>
        "expected delivery date; do not guess it from the lead days."

  def guidance(%Capability{name: :mark_received}),
    do:
      "Use when the person says the component for a kit line arrived from the supplier. Take " <>
        "the order id and SKU from kit_lines."

  def guidance(%Capability{name: :mark_in_stock}),
    do:
      "Use when the person confirms the warehouse already holds the component and sets it " <>
        "aside for the kit. It does not change the stock count. Goods that just arrived from a " <>
        "supplier are mark_received instead."

  def guidance(%Capability{}), do: nil
end
