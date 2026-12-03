# The demo's data

The UI design's demo data is a story told as commands: Kestrow & Sons' field service from
19 October to 25 November 2026, sixteen orders KO-0080 to KO-0095, eight installers, and the
people who plan, kit and fit them. `KestrowFieldService.Seed.Story` is the story, and its moduledoc
says what happens in it.

**The seed is the one way it goes into an installation**: in an ephemeral environment of EHOS,
which is where the demonstration runs, and in development (`mix ecto.reset`). Production
(`kestrow`) holds no demo data, and no page holds any: the pages read the log alone, so the
demonstration's history is the story's, from 19 October (docs/planning.md, "No imported history").

**The load**, `mix kestrow_field_service.load`, sends the same steps through `/api` as the people
the story names, but it can no longer replay the story: `/api` stamps the day a step is sent, and
the story's dates are past ("The load", below). Its test still sends each step at its story time,
which holds the seed and the load to the same board
(`test/kestrow_field_service/seed/load_test.exs`).

## The seed

`EHOS_SEED_PROFILE` chooses how much of the story it records:

- `small`, the default and the demonstration's: the story to its present, 08:40 on 25 November,
  which is Sales' own present. Nothing Sales has not handed over in its own seed is here, so the
  order Sales hands over live takes the next number, KO-0093, as the sequence gives it.
- `full`: the whole story, to 15:30, for the design's screens and the pages' tests.

**Times move with the day it runs**, as Sales' seed moves its own: each fact is stamped its time
in the story plus how far the present is from now (`Story.shift/2`), so the two apps' histories
meet, and an answer due "in 4 h" is due four working hours after its handover, today. The business dates
stay the design's: windows, days off, certificates, expected deliveries. Two things keep them
apart:

- A window opens at midnight of its first day, as `installation_window` opens it, whatever the
  move.
- The move stops where a site report would leave its window. That is from 00:59 on 25 November
  (KO-0087's crew reached site at 07:41 on its window's first day) to 00:35 on 28 November
  (its site-not-ready, two days before its window ended). A seed run earlier or later is moved
  to the nearest end, so its history starts some hours in the future, or ends some days in the
  past.

So the demonstration's environment is best seeded on its day, after 01:00. The seed records every
fact as `:sample_data`, as the template's seed does, so the history names no person: only a
credential can, and only a test builds one.

## The load

**It cannot replay the story's past dates.** `/api` stamps the moment a step is sent, and the
rules about who acts hold for the people the load sends as, as for any planner or installer:

- a window that starts before the day it is sent is refused, and so is an order whose requested
  window is already over (`window_not_in_the_past`, `requested_window_not_over`, from F6);
- a report from site comes only on a day of the installer's booking
  (`reported_on_a_day_of_the_booking`, from F5).

The story runs from 19 October to 25 November 2026, so a load sent after its first requested
window ended stops at that order, on this machine (`--dev`) as at another address (`--remote`).
What follows is how it sends the story, which its test does at the story's own times.

It sends each step as the person the story names, with that person's credential, and waits for
what the installation's own reactions do (a kit opened, a window opened, a rescheduled crew
released) before the next step.

| Person | Role in EHOS (`kestrow-field-service.…`) | What they send |
| --- | --- | --- |
| Rachel Hirst | `planner` | the first order number (80); the installers, their qualifications and days off, and the person each signs in as; the direct orders KO-0080, KO-0084, KO-0092; every window, crew and reschedule |
| Ruth Ellison | `sales_coordinator` | the orders Sales hands over |
| Andy Kaye | `warehouse` | the stock counts, and each kit line in stock, ordered or received |
| Kasia Nowak | `installer` | KO-0087: crew on site, site not ready |
| Tom Ashworth | `installer` | KO-0089: crew on site |

Rachel's credential also reads what the reactions did, so the load always needs it. A report
from site is taken only from the person linked to the installer, so the load links Kasia and Tom
to the subject of the credential it has for each, and the others to the story's own people.

```bash
export KESTROW_LOAD_URL=https://<the application's address>
export KESTROW_LOAD_TOKEN_RACHEL=…   # or KESTROW_LOAD_TOKEN_PLANNER
export KESTROW_LOAD_TOKEN_RUTH=…     # or KESTROW_LOAD_TOKEN_SALES_COORDINATOR
export KESTROW_LOAD_TOKEN_ANDY=…     # or KESTROW_LOAD_TOKEN_WAREHOUSE
export KESTROW_LOAD_TOKEN_KASIA=…    # or KESTROW_LOAD_TOKEN_INSTALLER, for both installers
export KESTROW_LOAD_TOKEN_TOM=…
mix kestrow_field_service.load --remote                  # the story to 08:40 on 25 November
mix kestrow_field_service.load --remote --profile full   # the whole story
mix kestrow_field_service.load --dev --until 2026-11-25T10:13:00Z   # the inbox at 10:14
```

- **A credential** is `ehosctl credential kestrow-field-service`, for the person signed in to
  `ehosctl`, holding the role. It lives ten minutes, and the load takes about two, so take them
  just before. One person who holds all four roles may give the same credential to every
  variable; the history then names that person for every step.
- **Into a fresh installation**: the order numbers start at 80 once, and an order already there
  keeps its number. A load stopped halfway is run again as it was: each step goes under the same
  idempotency key on every run, so a second run adds only what is missing.
- `--remote` is what lets it send to an address other than this machine's.

**What differs from the seed**: the installation stamps the time the load runs, not the story's.
So the history and the promise verdicts are today's; a kit's ready-by date counts from today; a
window whose first day has passed opens as soon as it is confirmed; and the history names the
people whose credentials sent each step, where the seed has `sample_data`.

**On this machine**, against a `mix phx.server` with an empty log (`EHOS_SEED_PROFILE=empty mix
ecto.reset` first), `--dev` signs in as each person through the development sign-in, under the ids
`Story.people/0` gives, which `config/dev.exs` names:

```bash
export KESTROW_LOAD_URL=http://localhost:4100
export EHOS_CONTRACT_DEV_TOKEN=…   # the token in the address cat _build/dev/ehos_contract_auth/dev_sign_in shows
MIX_ENV=test mix kestrow_field_service.load --dev
```

`MIX_ENV=test` builds the task in its own directory: in `_build/dev` it holds the build lock that
the server's code reloader waits for, and the two wait on each other. To sign in to the pages as
Rachel Hirst, open the address the server printed and give her id and `planner`.

## Names

A credential names a person by an id. Their name is EHOS's: `KestrowFieldService.People` asks
EHOS's people (`needs.people: read` in `ehos.yaml`) when a page or `order_history` is read, and
keeps none. In development the people are the story's, listed in `config/dev.exs`. A person EHOS
does not name, and everyone while EHOS refuses, has no name, and a page shows their role.

## Before the demonstration

- Someone who manages people in EHOS agrees to `people: read` for the demo environment, or every
  page shows roles where the design shows names.

## Decisions

- **The demo's data comes from the seed alone** (Michał, 24 November 2026): the rules about who
  acts (F5, F6) hold for every person, so `/api` refuses the story's past dates, and the seed
  stamps the story's own times as `:sample_data`. Rejected: exempting the load from those rules,
  which would let any credential write the past; and loading production the day before, which
  the same rules refuse.
- **One story, two ways in.** The seed and the load share `Story.steps/1`, so the demo's data is
  written once and the load is the seed's own steps. Rejected: a fixture file the load reads,
  which the seed would not follow.
- **The seed moves the story to now** (`EhosContract.Clock.at/2`), as Sales' does, so the apps'
  histories meet and nothing is in the future. It is bounded so that no site report leaves its
  window. Rejected: the story's own times, which put the history in the future when seeded before
  25 November. Also rejected: an unbounded move, which seeded a day early puts KO-0089's crew on
  site on the Sunday before its window. The load cannot move anything: `/api` stamps the present.
- **The default is Sales' present**, so the demonstration needs nobody to remember a profile, and
  the next number is the sequence's. `full` keeps the design's later screens.
- **The load waits for reactions, never sends their commands**: a running installation's
  `open_kit` and `installation_window` take them, and a person may not.
