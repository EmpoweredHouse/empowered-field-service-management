# The pages

What the planner and the warehouse see, drawn one to one from the UI design (the Claude Design
canvas "Kestrow Field Service — UI design", v14: its screens, `kfs.css` and the build notes). The
canvas governs the layout. The shared sidebar identifies the application as Field Service.

## Who sees what

A page names who may open it (`on_mount {FieldServiceWeb.SignedIn, :planner}`, or
`:kitting` for the planner and the warehouse); anyone else goes to their own first page. The
role is read from the person's capabilities (`FieldService.People.role/1`): a planner
confirms windows, the warehouse marks kit lines. The contracts refuse the others all the same.

| Route | Screen | Who |
| --- | --- | --- |
| `/inbox` | Orders to answer, with the live countdown to each answer's due time | planner |
| `/orders/:reference` | One order: stages, window and crew, lines and kit, history | planner |
| `/orders/:reference/timeline` | One order's stages, planned against reached | planner |
| `/crews` | Book crews: the orders waiting for a crew, the earliest window first | planner |
| `/orders/:reference/crew` | Booking a crew, and where the order stands among those waiting | planner |
| `/schedule` | Every open order on one time axis | planner |
| `/load`, `/load/capacity`, `/load/region` | Crew load: by installer, capacity, region and risk | planner |
| `/operations` | The operations dashboard | planner |
| `/kitting` | Kits against their crews' first days, and the marks | warehouse; the planner reads it |
| `/stock` | Stock counts | warehouse; the planner reads it |

## How a page is built

- **One context call per read**, as the person signed in: `Inbox`, `OrderView`, `Kits`, `Crews`,
  `Schedule`, `Load`, `Operations`, which ask the contracts' queries and `Planning`'s views
  through `FieldService.Ask`. The copy (sentences, dates, "1 day late") is the web
  layer's, in each page's `*Components` module and `FieldServiceWeb.Format`.
- **A command** goes through the context to `EhosContract.call/3` with the actor
  `EhosContract.Auth.Session.actor/2` gives on that event, the form's params as sent and a fresh
  idempotency key per form. `FieldService.Ask.command/5` stamps it at the time
  `FieldService.Clock` gives, the one the page chose its dates by. A refusal is said in one sentence where the action was.
  A window's first or last day on a weekend or one of England's bank holidays is refused in the
  form as it is chosen (`FieldServiceWeb.Orders.off_day/1`), and never sent.
- **The design's layer** is `assets/css/field_service.css`, the canvas's `kfs.css` ported under `.field-service`,
  outside every layer so it wins over daisyUI's classes of the same names. The tokens the canvas
  adds or changes are set at the end of `app.css` (docs/platform-issues.md).
- **Motion** is the canvas's keyframes on the system's durations; all of it stops under
  `prefers-reduced-motion`, and none of it carries information the page does not also show. A
  moment plays once, where it happens: the sidebar's Inbox count glows only when it rose on the
  open inbox, and the confirm's disc, check and sealed bar only for the answer given on that page;
  chosen again, or opened later, they are drawn still.
- **An order Sales hands over reaches the inbox at once**: `order_progress` announces each order
  it takes (`FieldService.Arrivals`, on Phoenix.PubSub), from inside the transaction that
  accepts it, so the inbox looks again every 100 ms until it can read it, and it drops in at the
  top. Nothing else tells a page that something changed: the inbox also asks again every five
  seconds, and the crew page a moment after a booking, when `crew_suggestions` has caught up.

- **Every figure of past weeks is the log's**: the inbox's answers in four hours and the
  dashboard's figures (`FieldService.Record`), and its chart
  (`Planning.utilisation_by_week/3`). A week with nothing in the log shows the page's empty state;
  a demonstration's history is the seed's, never a page's (docs/planning.md, "No imported
  history").
- **The answer's countdown runs in working hours** to the due time `Inbox` gives
  (`WorkingDays.answer_due/1`): the ring, the clock, the rows' due time and the time to spare stand
  still at night, over a weekend and on a bank holiday. The page ticks it from the working periods
  it is given (`data-periods`); past the due time, it counts how late on the clock.

## Data the contracts do not keep

- **Home towns and drive times** are `FieldService.Geography`, a fixture of the region
  view, until workforce keeps a base town.
- **Site not ready** on the dashboard counts no visit yet: the board keeps no time a site was
  found not ready, so `FieldService.Record` cannot place one in a week.
- **Site check-calls** tick in the page only: `record_site_check` is proposed, not a command.

## Decisions

- **A page's command is stamped at the application's clock** (`Ask.command/5`), the one the
  page reads "today" from, so the contract judges a window the page offered against the same
  day. In production that clock is the real time, so nothing changes there; in a test it is the
  time the test fixed (TESTING.md), so a page test that confirms the story's windows passes on
  any day. Rejected: `ClockImpl` reading `EhosContract.Clock.now/0`, as Sales' does, since the
  production seed runs inside `EhosContract.Clock.at/2` and the application would then decide by
  the story's time at seed time; and page tests choosing dates from the real day, which would
  leave the pages' story drawn at a moving today.
- **The way out is in the shell's sidebar**, a menu on the person (their access, sign out),
  since the design draws no bar above the pages; the root layout leaves its own out where the
  page sets `shell`. Rejected: the root layout's bar above the shell, which the design has not.
- **Copy is generated from the data**, never pinned to the demo's words, and names people by
  name, never by a pronoun. Rejected: canned sentences per order.
- **Every schedule row links to its order's timeline**, underlined on hover. Rejected: links on
  the two rows the design draws, which would leave the others unreachable.
- **A time axis moves two weeks a step, and back to today** (Michał, 24 Nov): the schedule and
  the crew load by installer take `?from=`, the Monday their axis starts on, which a reload or a
  link keeps, and the region keeps it too. What is tied to today stays today's: the Today line, the
  firm two weeks and the firm share; off the axis, the line is hidden and the band cut at its edge.
  A bar that runs off the axis is cut square there (`Axis.clip/4`), and one wholly off is not
  drawn. Capacity, region and risk, and the dashboard keep their fixed weeks: what they decide or
  count is the weeks from today. Rejected: a longer fixed axis, which would squeeze a day below
  14 px, and a date picker, which the design does not draw.
- **"Book crews" lists the orders waiting for a crew** (Michał, 24 Nov), with their count in
  the sidebar as the inbox has its own, and each booking page says where its order stands among
  them. After booking, the page shows the assigned pair. It shows the no-pair message only
  when it has no pair to display. Rejected: `/crews` opening the first of them, which left the planner on one order
  without saying why that one, or that others waited.
- **A day is chosen in `FieldComponents.date_field/1` alone**: a transparent date input opens no calendar
  on a click in Chrome, so the field's hook asks for it. `date_field_test.exs` refuses a date
  input drawn another way.
- **A window proposed in the inbox is agreed at once, for now** (Michał, 24 Nov): the customer
  side is not built, so `Inbox.propose` sends `propose_window` and then `confirm_window` for the
  same dates as the same planner, under the proposal's key with `:agreed` after it, and Sales
  sees the window confirmed by that planner. A proposal sent another way (`/api`) still waits;
  the inbox lists it under "Waiting for the customer", and the planner confirms it there once
  the customer agreed. Rejected: leaving it proposed, which Sales shows as no answer at all.
