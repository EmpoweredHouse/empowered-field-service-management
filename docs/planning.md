# The planner's views of crews and promises

What the pages read about crews' time and the process's promises, and the rules each figure
follows. The code is `KestrowFieldService.Planning`, the pages' door, and
`KestrowFieldService.Fulfilment.Plan`, which computes; `test/kestrow_field_service/fulfilment/plan_test.exs`
holds the rules.

## Where they come from

None of these is a query of a contract. Each is computed for a page from queries that are:

| View | `Planning.` | Reads, as the person signed in |
| --- | --- | --- |
| Free qualified pairs each working day, and what blocks the rest | `crew_availability/5` | `installers`, `schedule_board` |
| Each installer's weekdays: state, hours, order | `installer_load/3` | `installers`, `schedule_board` |
| Capacity by week and qualification set | `crew_capacity/3` | `installers`, `schedule_board` |
| Booked, soft and roster hours by week | `utilisation_by_week/3` | `installers`, `schedule_board` |
| One order's promise verdicts | `promise_status/2` | `order_status`, then the engine's verdicts |
| Every promise's verdicts in a period | `promise_outcomes/3` | `schedule_board`, then the engine's verdicts |

So a person sees a view only when they may ask the queries it reads: the crew views are the
planner's, since only a planner may read the roster. A person without them gets
`{:error, :missing_capability}`.

Every figure is computed from the log as it stands, history included: there is no imported
history. A view reads the board from its own first day (`schedule_board`'s `from`): the board
answers every order not yet installed and those installed since then, so the views do not grow
with the log. `order_timeline` and `kit_lines` without an order are bounded the same way, four
weeks back by default. The roster comes a page at a time (`installers`: by name, 200 a page at
most, after the installer `after` names), and `Ask.roster/1` reads every page. A week before the
log began shows nothing booked.

## The rules

- **Working days** are `installation_calendar`'s: Monday to Friday, except England's bank
  holidays. A view lists weekdays and marks a bank holiday; weekends are left out.
- **An installer's hours on a booking.** The order's crew minutes are shared equally by the crew
  booked for the same window. Each member works their share 8 hours a working day from the
  window's first, the last day taking what is left; the window's later days are *held*, booked at
  0 hours. A share longer than 8 hours on every working day of the window is spread evenly over
  them instead (the design's KO-0086: 34.5 h over 4 days, 8.6 h a day).
- **A change never undoes a booking; it flags it.** A day off or a certificate recorded for an
  installer checks their bookings (`flag_broken_bookings`), and each one it broke carries
  `flagged` on the board until the planner books the crew again or releases them.
- **A booking ends with its order**: once the order is installed, `installation_window` ends each
  crew member's booking on that day (`booking_ended`), so the window's later days are free, and an
  installed order takes no crew.
- **A day's state**, first that holds: `bank_holiday`; `unavailable` (with the order, when a day
  off falls inside a booking: a conflict); `booked`; `held`; `unbookable`, no qualification valid
  that day; `free`.
- **Soft work** is an order with no crew booked for its window: received, proposed, or confirmed
  and waiting for a crew. It is placed as a crew of two would work it, 16 crew hours a working
  day, from the confirmed window's first day, else the proposed window's, else the requested
  window's.
- **Free pairs** on a day count the installers who hold every required qualification valid that
  day, are not unavailable and are booked on no order that day, in the postcode's region (every
  installer when it has none) and overall, two to a pair, less the installers a confirmed window
  with no crew of two yet still needs that day (`held`, by order), as the estimate holds them
  (docs/integration.md): KO-0088's 14–16 December leave the North no fire door pair. Each of the
  others says why: `missing_qualification`, `qualification_expired`, `unavailable` or `booked`
  (with the order).
- **Capacity** of a qualification set, in crew-days: on each working day, the installers holding
  every qualification of the set valid that day and not unavailable, two to a pair. Bookings do
  not reduce it. `held` counts the working days of confirmed windows of orders needing exactly
  that set; `soft` the days orders not yet confirmed would take. `capacity_if_renewed` counts
  every qualification an installer holds as valid. The sets are those the board's orders need,
  and each single qualification of them.
- **Utilisation** is booked hours over the roster's hours, 8 a working day for each installer not
  unavailable that day, whether or not they hold a valid qualification (an installer is paid all
  the same). `soft_share` is soft hours over the same. Both are given to four places, so a page
  that shows a whole percentage rounds once: w/c 30 November is 0.7147, 71 %.

## Promises

The verdicts are the engine's own (`EhOsContract.Trace.evaluate/3`), the ones its conformance
report counts: `pending`, `satisfied` by `eventually` or `or_else`, `violated`, `suspended`. A
period judges each run whose `from` falls in it, on the events of the period only, as the report
does ([conformance.md](../deps/eh_os_contract/packages/eh_os_contract/docs/conformance.md)).

The answer's verdict is the exception. It is due four working hours after the handover
(`Fulfilment.WorkingHours.answer_due/1`), and the engine's window for it is five days, the longest
those take, so the pages judge it by the due time instead. An answer by then keeps it, one after
breaks it, and with none it is pending until then and broken after, as the engine judges a
window. `answer_clock` records `answer_overdue` at that time, which the order's history shows.

## Decisions

- **Every business day is London's** (`KestrowFieldService.Clock`): "today", the day a command
  was sent on, the midnight a window opens at, the days a view lists. The log keeps UTC, and a page
  shows London's time. Rejected: UTC's day, which in British summer time moves a window's opening
  to 01:00 and a late command to the next day.

- **The crew views are a context's, not queries of the contract.** A query answers its read
  model's rows, so each would need a read model of its shape keeping its own copy of the
  calendar (docs/platform-issues.md); four more copies for views only pages read. The context
  asks `installers` and `schedule_board` as the person, so the engine still asks whether they
  may. Rejected: four read models of the views' shapes.
- **The hours rule front-loads**, 8 hours a day, rather than spreading every share evenly: a
  planner reads a crew's last days as the slack of the window. Rejected: spreading each share
  evenly, which the design drew for some jobs until 23 November.
- **No imported history, and none in the pages** (Michał, 24 November 2026). The record of past
  weeks (`KestrowFieldService.Record`) and the utilisation are the log's alone: a week the log
  holds nothing of counts nothing, and the page shows its empty state, never a figure: "–" and
  "0 of 0" on the inbox, "–", no line and "No answers", "No windows ended" or "No starts in this
  range" on the dashboard. Production records through `/api`, which stamps the present, so a demonstration's
  history is what the seed records in an ephemeral environment (docs/demo-data.md). Rejected: the
  design's twelve weeks before 23 November as a fixture of the pages, labelled as demo data, which
  production showed as its own record on an empty log.
