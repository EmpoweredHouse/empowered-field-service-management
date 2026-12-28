# Field Service

Field Service helps planners deliver each accepted order within the promised installation
window with a crew qualified for the job.

## The demo

> On a Monday morning in January, the planner opens the board. Harrow Build's four fire doorsets
> in Leeds are confirmed for Tuesday and Wednesday, the leaves arrived from the supplier on
> Friday, and the kit is ready. She asks for a crew: Dan is booked in Manchester, and Sam's fire
> door certificate ran out in December, so the application will not put him on the job and says
> why. She books Ana, and Raj from the Midlands. Sales, quoting a hospital in the meantime, asked
> for an estimate and got the end of the month, limited by the crew. Nobody phoned anybody.

The demo follows an example manufacturer that makes and fits fire and security doorsets.
Sales configures the doorsets and quotes the work. Once a customer accepts, the order comes here. Field service answers it with a window (the only date it
commits to), gathers the kit from stock or the supplier, books a crew whose qualifications are
valid on every day of the window, and hears from site when the crew arrives, when a site is not
ready, and when the order is installed.

What it adds is that these rules hold by construction and are measured. A crew member without a
valid certificate cannot be booked, nor one booked elsewhere or on leave. Every order is answered
within four working hours, and its window, once open, ends installed or rescheduled; the conformance
report says how often that held. Sales sees the same stages the planner does, with their timestamps,
instead of asking.

<!-- ehos_app:vision -->
## Where this application sits

FieldService is one part of a company's operating system built on
[EHOS](https://github.com/EmpoweredHouse/eh-os). EHOS turns business processes into applications
with explicit rules, controlled access and a traceable history of every action, around one
question: **does the deployed software still do what the company agreed it should do?** Tests say a
module works, and monitoring says a server is up. Neither notices an invoice that should have gone
out and did not, because code that never ran raises no error.

`ehos_app`, the template the application was generated from, writes this section, and an upgrade
of the template rewrites it. The vision of this application is the rest of the file.

What that asks of an EHOS application:

- **It owns one part of the business**: its process, its words, its rules and its data. No other
  application reads its data, and it reads no other's.
- **Its process is an agreement written as code**: a domain and a contract per process, in
  `lib/field_service/contracts/`, with the commands, the events they may emit, the rules that must
  hold, and the promises made to the person who owns the process ("within three days of a case
  being opened, it is filed or flagged for review"). That person approves the contract.
- **What happens is recorded in the same words**, and compared with the agreement for as long as
  the application runs: which declared steps never ran, what happened that nobody declared, which
  promises were broken.
- **People, other applications and AI agents use the same commands**, each within the authority
  EHOS gave them, and a fact another application needs leaves this one as an event it publishes.

The principles it inherits, from
[EHOS's vision](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/VISION.md#platform-principles),
which its own principles below may narrow and never contradict:

1. A business outcome, not a technical action, is what counts as done.
2. This application owns its meaning, its rules and its authoritative data.
3. It cooperates through explicit contracts, and a change to one accounts for whoever depends on it.
4. People, applications and agents use the same governed commands, within their authority.
5. Automation stays within explicit boundaries; a defined exception needs a human decision.
6. Actions, decisions and outcomes are traceable to who made them, and why.
<!-- /ehos_app:vision -->

## The process it owns

"Order to installation" (`lib/field_service/processes/order_to_installation.ex`): from the
moment Sales hands an order over to the moment the crew reports it installed, through received,
window confirmed, kitting, kitted, scheduled, on site and installed. The head of installation
owns it and approves its contracts, `workforce`, `orders` and `kitting` in
`lib/field_service/contracts/`. A run starts with `order_accepted` and ends with
`order_installed`.

## Who it is for

- **Planners** answer each order within four working hours, book a qualified crew for each confirmed
  window, keep the roster, and reschedule when a site is not ready. The board, the timeline and
  the crew suggestions tell them it worked: no order unanswered, no window without a crew.
- **The warehouse** marks each kit line in stock, ordered or received. A kit shown ready before
  the window opens tells it the work is done.
- **Installers** report from site: on site, the site not ready (and why), installed.
- **Sales** hands orders over as an event it publishes, and reads where they stand as
  `sales_coordinator` ([docs/integration.md](docs/integration.md)). An estimate before the quote,
  and a stage after, without a phone call.

## Principles

1. **Only a planner commits to a date.** An estimate and a requested window are answers, never
   promises; a confirmed window is the one date fulfilment owes the customer, so Sales is never
   told a date nobody will keep.
2. **A rule about who may go to site is a refusal, not a warning.** Qualifications, leave and
   other bookings are checked where the crew is booked, in one consistency boundary, so the board
   cannot show a crew the business would not send.
3. **Field service learns the products from each order.** SKUs, quantities, lead times, required
   qualifications and fitting time come with the order; there is no copy of Sales' catalogue to
   fall out of step.
4. **The stages are facts with timestamps.** Every stage an order reaches is an event, and the
   timeline keeps when it was planned and when reached, so a Gantt view, a report and Sales all
   read the same history.
5. **Personal data is kept to a name.** An installer is a name, a region and certificates; no
   contact details, and no reason for an unavailable day.

## What it will not do

- Quote, configure or price: that is Sales', in `kestrow-sales`.
- Plan routes, pay installers, or keep HR records: an installer's employment lives elsewhere.
- Notify customers or crews: nothing here sends a message yet.
- Reserve stock: a count tells the planner what is likely in stock, and the warehouse confirms it.

## Where it is heading

- **Pages** for the planner (board, timeline as a Gantt view, crew suggestions), the warehouse
  and installers; the contracts already expose what they read.
- **An installer reports only their own jobs**, once an installer is linked to the person signed
  in, with the contract's `actor_is`.
- **A warning before a certificate expires**, as an event, not only a query.
- **The promise to install within the window** counts from its first day for at most 14 days,
  since a promise cannot yet end at a time an event names ([docs/platform-issues.md](docs/platform-issues.md)).
- **Sales calls as itself**, once EHOS issues an application a credential of its own, for the
  estimate and the order's progress it still asks as the person signed in there.
