<!-- ehos_app:contracts -->
# Contracts

A contract in this directory is the agreement between the business and this application, written
as code: the person who owns the process approves it, and the engine checks the running
application against it. One contract per process, and each is its own specification, so read the
contract rather than a summary of it.

This section is the installer's (`ehos_app`), between its two markers: an upgrade of the template
rewrites it. Write this application's own rules below it.

A change starts here, before the code that implements it: find what it does to the contract,
change the contract and its scenarios, check it, then implement
([DEVELOPMENT.md](../../../DEVELOPMENT.md), "The cycle: contract first"). Each of those steps
that has an `ehos_contract` skill is done with it, as the table there says.

Before writing or changing one, read, at the version this application pins:

- `deps/ehos_contract/packages/ehos_contract/docs/getting-started.md`: the whole loop, from a contract to a command
  dispatched through it;
- `deps/ehos_contract/packages/ehos_contract/docs/contract.md`: how to write a domain and a contract;
- `deps/ehos_contract/packages/ehos_contract/docs/refusals.md`: what will not compile, each refusal by its code;
- `deps/ehos_contract/packages/ehos_contract/docs/rules.md`: what `mix ehos_contract.check` reports, each finding by name;
- `deps/ehos_contract/packages/ehos_contract/docs/authorization.md`: how `by:` becomes the capabilities EHOS grants;
- `deps/ehos_contract/packages/ehos_contract/docs/dsl/contract-dsl.md` and `dsl/domain-dsl.md` beside it: every key of both
  DSLs.

The rules:

- **Every contract names its id** on its `use`: the domain's name, then dotted snake_case
  segments, unversioned and unique in the application (`id: "<domain>.entries"`). The id types
  every event the contract records, so renaming it, or moving an event to another contract, leaves
  the log's earlier rows unread as those events.
- **A business fact is an event.** Nothing records one but an event the contract declares,
  emitted by the implementation of a command whose `emits:` names it. `emit` refuses anything else.
- **A command is a capability.** Its `by:` names the actors the process allows, and no wider: the
  command becomes the capability `<domain>.<command>` that EHOS grants, and a `:human` actor the
  role `<domain>.<actor>`.
- **What leaves the application is a publication.** The library names it from the domain's name,
  the publication and its `version:` (`<domain>.entry_recorded.v1`). Whoever consumes it depends
  on it, so a field removed or changed raises `version:`, never a change in place.
- **What an AI assistant sees is the domain's default** (`EhosContract.Assistant`), unless a
  contract answers for itself in its own module, to open, hide, feature or give guidance; only a
  contract features a capability. A domain that does not implement it keeps every capability
  hidden, and opening them is the team's decision. The domain `ehos_app` writes with `--example`
  lists each command, query and recorded event, and the person confirms each command and
  recording. A query is never confirmed: hide, in its contract, a query whose answer the person
  should not give to an assistant. `mix ehos_contract.assistant` writes what is open. Opening a
  capability does not authorize it: the credential still decides each call.
- **Every command has a test** that dispatches it with a credential (`EhosContract.Auth.Testing`),
  and every invariant a `rejected` scenario.
- **A deployed contract has history**: every stored event is read again with today's
  declaration. Renaming or removing an event or one of its fields, changing a field's type, a
  unit's `identity` or the contract's `id:` leaves stored events unreadable; adding an optional
  field does not. A change that does the first says so in its pull request, and what becomes of
  the stored events.
- **`ehos_contract.lock` records the fields of every event and publication**, and
  `mix ehos_contract.schema --check` fails on a change old rows would not read, and on a field a
  publication removes or changes at the same `version:`. A change to an event raises its
  `schema_version` and adds its `upcast` step; a change to a publication raises its `version:`.
  Then `mix ehos_contract.schema` records it, and the lock is committed with the change.
- **`mix ehos_contract.check` passes with no finding**, except the notice
  `capabilities-without-assistant` while the team keeps its capabilities hidden. It runs in
  `mix precommit`, beside the schema check.
<!-- /ehos_app:contracts -->

## This application's contracts

One process, "Order to installation" (`lib/kestrow_field_service/processes/order_to_installation.ex`),
across three contracts. Kestrow's head of installation owns it and approves them.

| Contract | Context | What it decides |
| --- | --- | --- |
| `workforce.ex` | workforce | installers, the qualifications they hold, their unavailable days |
| `orders.ex` | fulfilment | an order from Sales to installed: its window, its crew (`crew_booking`), reports from site; the estimate |
| `kitting.ex` | fulfilment | stock counts, and a kit line per SKU of each order |

- **Nothing is published; one event is taken.** `orders` subscribes to Sales' hand-over,
  `kestrow-sales.order_handed_over.v1`, and its policy `accept_handed_over_orders` issues
  `accept_order` with the event's fields. Sales calls `sales_coordinator`'s two queries, and the
  role keeps `accept_order` too ([docs/integration.md](../../../docs/integration.md)). A change to
  the fields the subscription reads, to `accept_order`'s, to `estimate_installation_window`'s or
  `order_status`'s params or rows, or to that role's `by:` is a change to that interface, agreed
  with Sales first; keep the subscription's `as:`, which names its inbox on the bus.
- **Workforce is upstream of fulfilment** (`customer_supplier`): `orders` consumes its events and
  reads them `:at_least_once`; nothing in workforce knows of orders.
- **`orders` and `kitting` consume each other**, in the same context: kitting opens a kit from
  `order_accepted`, and the order's read models take each kit line's event, which carries the
  kit's status.
- **A command only a reaction issues names `:sample_data` too** (`open_kit_line`, `open_window`),
  so the seed can do what a new policy or process manager would not do for history
  ([docs/platform-issues.md](../../../docs/platform-issues.md)).
- **Personal data is a name.** No field is `personal:` yet, since the installation gives no
  master key: an installer's name and a customer's company stay in the log as written.

### Decisions

- **An AI assistant gets the stock, the kits and three order queries, and nothing that names
  a person** (`EhosContract.Assistant`). The domain hides every capability and confirms every
  command and recording; `kitting` features `stock_levels` and `record_stock` and lists
  `kit_lines` and the three marks of a kit line; `orders` lists `order_lines`, `order_timeline`
  and `estimate_installation_window`. The user accepted each one on 5 December 2026, and
  `test/kestrow_field_service/assistant_test.exs` holds them. Rejected: opening `order_status`,
  `schedule_board`, `order_history` and `suggest_crew`, whose answers name the customer, the site
  or a person; the workforce queries, which give installers' names, qualifications and
  unavailable days; and the window and crew commands, each a decision towards the customer or
  about a crew.
- **The crew rule is a `dcb`, not an aggregate.** It reads the order and the installer, both of
  which other commands change; an aggregate per installer would serialise every booking of theirs
  and still not see the order's window. Rejected: checking a read model before booking, which two
  planners could both pass.
- **A booking keeps the window it was made for, and a rescheduled window keeps who still fits
  it** (`installation_window` issues `rebook_installer` for each member; `crew_booking` books them
  for the new days if they are free, available and qualified on every one, and releases them if
  not). An installed order ends its crew's bookings that day (`end_booking`). Rejected:
  releasing the whole crew on any reschedule, which freed a crew already on site for a window
  extended by a day; and consulting every reschedule from the boundary, which
  `consults-without-match` warns reads every order's.
- **A report from site is the crew member's own, decided where the crew is known**
  (`crew_booking`'s `report_from_site`): the credential's subject is the person linked to the
  installer (`link_person`, checked by `actor_is`), who is booked on the order, on a day of the
  booking in London, and the report is one the order's lifecycle takes next. `relay_site_reports`
  records it on the order in the same transaction, so the three `report_*` commands are the
  policy's. Rejected: the `installation` aggregate checking the crew, which it cannot consult; and
  the installer's role alone, which let any installer report on any order on any day.
- **The kit's status is decided with each line's event**, from every line of the order and the
  latest count of its SKU, so no read model recomputes it. Rejected: a read model joining lines
  with stock, which every consumer of the status would repeat.
- **An order's reference comes from one aggregate per series** (`order_numbers`, "KO"), which
  `number_each_order` asks in the transaction that accepts the order, so the numbers follow
  acceptance with no gap and `order_status` has one as soon as `accept_order` answers. The first
  number is a command in the log (`start_order_numbers`), which the demo's data issues with 80.
  Rejected: a boundary consulting every `order_accepted` (`consults-without-match`), and a first
  number from configuration, which the log would not show.
- **A direct order is a planner's `accept_order` with no `quote_reference`**: the process owner
  agreed on 23 November 2026 that a planner takes in the security orders. `order_history` names
  the planner for an order with no quote and Sales for one with a quote, since the log keeps the
  person's subject and not their role. Rejected: a command of its own, which would record the
  same fact.
- **The answer counts four working hours, beside the engine's promise** (`answer_clock`,
  `Fulfilment.WorkingHours`): 09:00 to 17:00 in London on working days, from the next opening.
  The timer records `answer_overdue` at the due time, `Planning` judges the promise by it, and the
  engine's promise counts five days, the longest four working hours take (the Thursday evening
  before Easter to 13:00 on the Tuesday), so it never breaks where the business does not.
  Rejected: the engine's fixed four hours, which broke every answer given the next morning to an
  order handed over after 13:00.
- **The promise to install counts 14 days from the window's first day**, with windows capped at
  14 days: a promise cannot end at a day an event names.
