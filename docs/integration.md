# Integration with Sales

What `kestrow-sales` hands over here, what it may call, and what it gets back. Field service owns
this interface: the code that serves it is `lib/kestrow_field_service/contracts/orders.ex`;
`test/kestrow_field_service_web/sales_handover_test.exs` takes the hand-over as Sales publishes
it, and `test/kestrow_field_service_web/sales_api_test.exs` makes the calls the way Sales does.

## How an order reaches field service

Once the customer accepts a quote, Sales publishes the order as an integration event,
`kestrow-sales.order_handed_over.v1`, through its bus proxy, and field service subscribes to it.
The orders contract takes it into its inbox, whose policy `accept_handed_over_orders` issues
`accept_order` with the event's fields as they are: the order taken from the event is the order
Sales' call made (below, "`accept_order`"), numbered and kitted the same way. Sales needs nothing
back: `order_status`, by its own `order_id`, says when field service has taken the order.

- **The fields are `accept_order`'s**, by the same names and values: `order_id`,
  `quote_reference`, `customer_name`, `site_address`, `postcode`, `requested_from`,
  `requested_to` and `lines`. Field service reads all of them; Sales' publication carries them on
  every hand-over.
- **One order, however often it comes.** Sales keys the message on `order_id`, so the inbox drops
  a delivery it took; past the inbox, the installation accepts the same order again with no
  event.
- **A refusal is an answer.** An order `accept_order` refuses (below) is taken off the bus and
  recorded nowhere; `order_status` keeps answering `{"row": null}`, which Sales shows as not yet
  taken.
- **A message whose fields do not fit**, a qualification code field service does not know say,
  or a component's `sku` empty or longer than 255 bytes (an id here), is not taken, and the bus
  delivers it again until its limit. So a new code is agreed here first, as a change to this
  interface.
- **Only what Sales publishes after the subscription is in force arrives**: an order Sales
  handed over before it was deployed is not sent again.
- **Field service needs from EHOS** the grant of `kestrow-sales.order_handed_over.subscribe`, in
  each environment, which the manifest asks for (`needs.subscribes`), and `EHOS_BUS_URL`, the
  address of its bus proxy, which `config/runtime.exs` reads.

## How Sales calls

No application on EHOS calls another as itself yet. So Sales calls as the person signed in there,
with the credential EHOS issues for this application (`EhosContract.Auth.Session.credential/3` on
Sales' side), and that person holds the role `kestrow-field-service.sales_coordinator`. Sales calls
two capabilities:

| Capability | Kind | What for |
| --- | --- | --- |
| `kestrow-field-service.estimate_installation_window` | query | before the customer accepts a quote |
| `kestrow-field-service.order_status` | query | after, to show where the order stands |

The role still grants `kestrow-field-service.accept_order`, which Sales called before the
hand-over was an event, and which a planner calls for a direct order: its `by:` is part of this
interface, so it changes only once Sales agrees.

- **A command** is `POST /api/commands/<capability>`, with `content-type: application/json` and
  its fields as a JSON object. `x-correlation-id`, a UUID, follows one piece of work across both
  applications' logs.
- **`idempotency-key`** names one request, to retry it unchanged: a fresh UUID for each send. A
  call under a key already used answers the first call's receipt, `"duplicate": true`, whatever
  its body, and runs nothing; so a changed order is never sent under the key of the first.
- **A query** is `GET /api/queries/<capability>?<param>=<value>&…`.
- **Every call** carries `authorization: Bearer <credential>`.
- Dates are ISO 8601 days, `"2027-01-11"`, and a business day is London's (today included);
  timestamps are ISO 8601 in UTC; ids are UUIDs.

| Answer | Status | Body |
| --- | --- | --- |
| a command accepted | 200 | the receipt: `events`, each with its `type` and `position`, `identity`, `duplicate` |
| a query answered | 200 | `{"row": {…}}`, or `{"row": null}` |
| refused on a rule | 422 | `{"rejected": "<rule>"}` |
| fields that do not fit | 422 | `{"invalid": {"<field>": "<reason>"}}`, e.g. `"required"` |
| the capability not granted | 403 | |
| no credential | 401 | |
| a conflict, or an idempotency key reused for another command | 409 | |

## `accept_order`

Hands an order over once the customer accepted the quote: issued by the hand-over's policy with
the event's fields, and called by a planner for a direct order. The order is then field service's;
the dates in it are the customer's request, not a commitment.

| Field | Type | |
| --- | --- | --- |
| `order_id` | UUID | Sales' own id of the order, which identifies it here too |
| `quote_reference` | string, optional | the quote the customer accepted, `KQ-0147`; field service's direct orders have none |
| `customer_name` | string | |
| `site_address` | string | |
| `postcode` | string | decides the region, below |
| `requested_from`, `requested_to` | date | the window the customer asked for, `to` on or after `from` |
| `lines` | list of lines | at least one |

Each line:

| Field | Type | |
| --- | --- | --- |
| `line_id` | id | Sales' id of the quote line |
| `product_label` | string | |
| `configuration` | list of `{"attribute": string, "value": string}` | the configured choices, in Sales' words |
| `quantity` | integer | at least 1 |
| `components` | list of components | what the kit needs for one unit of the line |
| `required_qualifications` | list of codes | `fire_door_installer`, `security_door_installer`, `electrician` |
| `install_minutes_per_unit` | integer | crew minutes to fit one unit |

Each component: `sku` (the warehouse's code), `label`, `quantity` (per unit of the line, at least
1) and `lead_days` (days from ordering it to having it). The kit needs `line quantity × component
quantity` of each SKU, summed over the order's lines.

```json
{
  "order_id": "0b6f4d5e-6c1d-4a59-9a4e-3f0a7e2c1d01",
  "quote_reference": "Q-2026-0412",
  "customer_name": "Harrow Build Ltd",
  "site_address": "Unit 4, Canal Wharf, Leeds",
  "postcode": "LS11 5QR",
  "requested_from": "2027-01-11",
  "requested_to": "2027-01-22",
  "lines": [{
    "line_id": "4d6c9b8a-1f2e-4a3b-8c7d-6e5f4a3b2c01",
    "product_label": "FD60 fire doorset, double leaf",
    "configuration": [{"attribute": "fire_rating", "value": "FD60"}],
    "quantity": 4,
    "components": [
      {"sku": "KD-FD60-LEAF", "label": "FD60 door leaf", "quantity": 2, "lead_days": 15},
      {"sku": "KD-HINGE-SS", "label": "Stainless hinge", "quantity": 6, "lead_days": 2}
    ],
    "required_qualifications": ["fire_door_installer"],
    "install_minutes_per_unit": 240
  }]
}
```

- **Field service numbers the order** as it accepts it, in acceptance order: `KO-0093`. The
  receipt does not carry it; `order_status` does, as `order_reference`, from the moment the order
  is accepted. Sales shows that number, never one of its own.
- **Idempotent on `order_id`.** The same order sent again under a new key, or handed over again,
  field for field, is accepted with no event (`"events": []`). Another order under an `order_id` already accepted is
  refused, `accepted_order_unchanged`: an order changes here, not by sending it again.
- **Refused** `order_has_lines` with no line, `quantities_at_least_one` for a line or a component
  of quantity 0, `figures_within_reason` for more than 1,000 units of a line or a component, a
  lead time outside 0 to 365 days or crew minutes a unit outside 0 to 2,400, `order_within_size`
  for more than 100 lines or more than 50 components on a line, `lines_name_their_components` for
  a line with no component, `window_in_order` when `requested_to` is before `requested_from`, and
  `requested_window_not_over` when `requested_to` is before today in London.
- Within four working hours a planner confirms a window or proposes another (the process's
  promise): 09:00 to 17:00 in London, Monday to Friday but bank holidays, counted from the next
  opening for an order handed over outside them. `order_status` shows which.

## `estimate_installation_window`

An estimate for a quote not yet accepted: the earliest a qualified crew could start. It books
nothing and promises nothing; only a planner confirming a window does.

| Param | Type | |
| --- | --- | --- |
| `required_qualifications` | string | codes, comma-separated: `fire_door_installer,electrician` |
| `install_hours` | integer | crew hours for the whole job |
| `parts_lead_days` | integer | days until the parts are in |
| `requested_from` | date | the earliest the customer wants |
| `postcode` | string | the site's |
| `as_of` | date, optional | the day to estimate from; today when left out |

It answers one row: `earliest_start` and `estimated_end` (dates), `limited_by` (`"parts"`,
`"crew"` or `"size"`), `qualified_installers` (integer) and `crew_size` (2 to 4, or `null`).

- **The start** is the first working day on or after the later of `as_of + parts_lead_days` and
  `requested_from`, on which two installers, each holding every required qualification valid
  through the job, are free (no unavailable day, no booking) on each of the job's working days,
  as the planner's booking of a crew requires.
  The job takes `install_hours / 16` working days, rounded up: two installers, eight hours each.
  A negative `parts_lead_days` counts as 0.
- **A long job gets a larger crew.** A job two installers would take more than 14 days over
  (more than ten working days) is planned for the smallest crew of three or four, 8 hours a day
  each, whose working days fit a window of 14 days, and `crew_size` says which. When none does,
  or the region has too few qualified installers for it, there is no start and `limited_by` is
  `"size"`: Sales shows that the job is too big for one window.
- **Promised days are held.** A window a planner has confirmed but not crewed yet holds the
  installers it still needs (two, or one when one is booked), of its region and needing the same
  qualifications, on its working days: on each day of the job, the free qualified installers must
  leave that many over the two. So the estimate never offers days field service has promised to
  another customer (KQ-0142 in the demo: from Thu 17 Dec, after KO-0088's 14–16 Dec).
- **Working days** are Monday to Friday, except England's bank holidays.
- **The region**: a postcode in the Midlands (`B`, `CV`, `DE`, `NG`, …) or the North (`LS`, `M`,
  `S`, `HX`, …) counts only the installers of that region; a postcode in neither counts every
  installer. `KestrowFieldService.Fulfilment.Regions` lists the areas.
- **`limited_by`** is `"parts"` when the start is the first working day the two dates allow (the
  parts or the requested date decided), `"crew"` when no qualified crew was free then and the
  start moved later, and `"size"` when no crew of up to four fits the job in a window.
- **`qualified_installers`** counts the region's installers holding every required qualification
  valid through the estimated end.
- With no crew free within 366 days of the first possible start, or a code nobody holds,
  `earliest_start`, `estimated_end` and `crew_size` are `null`, `limited_by` is `"crew"` (or
  `"size"`, above), and `qualified_installers` counts through the end of a job from that first
  start, at most 366 days ahead.

## `order_status`

Param `order_id`. Answers `{"row": null}` for an order never handed over, and otherwise:

| Field | |
| --- | --- |
| `order_reference` | field service's number of the order, `KO-0093` |
| `quote_reference` | the quote it came from, or `null` for a direct order |
| `stage` | the furthest stage reached: `received`, `window_confirmed`, `kitting`, `kitted`, `scheduled`, `on_site`, `installed` |
| `status` | `received`, `window_proposed`, `window_confirmed`, `on_site`, `site_not_ready`, `installed` |
| `confirmed_from`, `confirmed_to` | the confirmed window, `null` until a planner confirms one |
| `proposed_from`, `proposed_to` | another window proposed to the customer, or `null` |
| `kit_status` | `to_order`, `on_order`, `to_pick`, `ready`, or `null` before the kit opens |
| `kit_ready_by` | the day the kit will be ready: its latest line's, where a line still open counts from today (to pick, today; to order, today plus its lead days) |
| `crew_assigned` | `true` while an installer is booked for the confirmed window |
| `received_at`, `window_confirmed_at`, `kitting_at`, `kitted_at`, `scheduled_at`, `on_site_at`, `installed_at` | when each stage was first reached, `null` until then |
| `window_confirmed_by` | the EHOS id of the person who confirmed the window at `window_confirmed_at`; `null` before, and for the demo's sample data |
| `window_confirmed_by_name` | their name, as EHOS's people give it when Sales asks; `null` when EHOS gives none, and Sales then shows "a planner" |

The row holds more (the order as accepted, the crew's names, the requested window), which the
planner's board reads; Sales may ignore it. Each crew member carries the window they were booked
for: a window rescheduled to other days keeps them in `crew`, with the old window and
`crew_assigned: false`, until field service books them for the new days or releases them. Each
also carries `flagged`, `"unavailable"` or `"qualification_expires"`, when a day off or a
shortened certificate recorded after the booking broke it (field service flags it and never
refuses the change), and `null` otherwise. A stage that no longer holds falls
back, and its timestamp stays.

## Decisions

- **The hand-over is an event; the estimate and the order's progress stay calls** (the user, 3
  December 2026, eh-os#2072). Sales publishes the order it hands over and needs nothing back:
  `order_status` gives the number and where the order stands. The subscription's policy issues
  the same `accept_order`, so the event and a call make one order and the order has one decision.
  Keeping `order_status` a query departs from VISION.md's rule that a fact another application
  needs leaves as an event, until Sales asks for the stages as events.
  Rejected: an event of its own on the order (`order_handed_over` in field service's log), which
  would record the same fact twice; and publishing the order's stages back to Sales, which waits
  for Sales to want it.
- **One `accept_order` with typed lines**, not a header, a command per line and a submit: the
  contract types a list of structured values (`{:list, :order_line}`), each line and its
  components checked when the order arrives, so an order is accepted whole or not at all.
- **`configuration` is a list of `{attribute, value}` pairs**, not an object of attribute to
  value: the contract has no type for a map of free keys. This is the one change to the interface
  first agreed with Sales.
- **`limited_by` keeps two values.** When the customer's requested date, not the parts, decides
  the start, it says `"parts"`, meaning the dates. A third value, `"requested"`, would say it
  exactly; it waits for Sales to want it, since Sales built against two.
- **The estimate's optional `as_of`** lets a test or a demo fix "today"; Sales leaves it out.
- **Field service numbers orders, not Sales** (Michał, 23 Nov 2026): one series for Sales'
  orders and the direct ones, so the numbers follow acceptance with no gap. Rejected: Sales
  sending its own order number, which a direct order would not have.
- **A direct order has no `quote_reference`**, rather than a word such as `"direct"` in it: the
  field holds a quote's reference or nothing, and a page shows "direct order" where it is
  `null`. Security doorsets are direct orders, since Sales sells fire doors only.
