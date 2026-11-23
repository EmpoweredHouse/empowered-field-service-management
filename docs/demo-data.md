# The demo's data

The UI design's demo data is a story told as commands: Kestrow & Sons' field service from
19 October to 25 November 2026, sixteen orders KO-0080 to KO-0095, eight installers, and the
people who plan, kit and fit them. `KestrowFieldService.Seed.Story` is the story, and its moduledoc
says what happens in it. Two things put it into an installation:

- **the seed**, in an ephemeral environment and in development (`mix ecto.reset`);
- **the load**, `mix kestrow_field_service.load`, through `/api`, into an installation the seed
  never runs in.

Both send the same steps, in the same order, and give the same orders, windows, crews and kits
(`test/kestrow_field_service/seed/load_test.exs` holds them to the same board).

## The seed

`EHOS_SEED_PROFILE` chooses how much of the story it records: `small`, the default, to 15:30 on
25 November; `demo`, the story until Sales hands KQ-0147 over at 10:12, for a demonstration in
which Sales hands it over live and it becomes KO-0093. It stamps each fact with its time in the
story, so the history, the promise verdicts and the kits' dates are the design's on whatever day it
runs. It records every fact as `:sample_data`, as the template's seed does, so the history names
no person: only a credential can, and only a test builds one.

## The load

It sends each step as the person the story names, with that person's credential, and waits for
what the installation's own reactions do (a kit opened, a window opened, a rescheduled crew
released) before the next step.

| Person | Role in EHOS (`kestrow-field-service.…`) | What they send |
| --- | --- | --- |
| Rachel Hirst | `planner` | the first order number (80); the installers, their qualifications and days off; the direct orders KO-0080, KO-0084, KO-0092; every window, crew and reschedule |
| Ruth Ellison | `sales_coordinator` | the orders Sales hands over |
| Andy Kaye | `warehouse` | the stock counts, and each kit line in stock, ordered or received |
| Kasia Nowak | `installer` | KO-0087: crew on site, site not ready |
| Tom Ashworth | `installer` | KO-0089: crew on site |

Rachel's credential also reads what the reactions did, so the load always needs it.

```bash
export KESTROW_LOAD_URL=https://<the application's address>
export KESTROW_LOAD_TOKEN_RACHEL=…   # or KESTROW_LOAD_TOKEN_PLANNER
export KESTROW_LOAD_TOKEN_RUTH=…     # or KESTROW_LOAD_TOKEN_SALES_COORDINATOR
export KESTROW_LOAD_TOKEN_ANDY=…     # or KESTROW_LOAD_TOKEN_WAREHOUSE
export KESTROW_LOAD_TOKEN_KASIA=…    # or KESTROW_LOAD_TOKEN_INSTALLER, for both installers
export KESTROW_LOAD_TOKEN_TOM=…
mix kestrow_field_service.load --remote                    # the whole story
mix kestrow_field_service.load --remote --until handover   # stop before KQ-0147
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

**On this machine**, against `mix phx.server`: `mix eh_os_contract.dev.credential --actor
kestrow-field-service.<role> --subject <id> --url http://localhost:4100` gives each credential,
with the ids `Story.people/0` gives. Run the load as `MIX_ENV=test mix kestrow_field_service.load`,
so it builds in its own directory: in `_build/dev` it holds the build lock that the server's code
reloader waits for, and the two wait on each other.

## Decisions

- **One story, two ways in.** The seed and the load share `Story.steps/0`, so the demo's data is
  written once and the load is the seed's own steps. Rejected: a fixture file the load reads,
  which the seed would not follow.
- **The seed stamps the story's times** (`EhOsContract.Clock.at/2`), so a page shows the design's
  times and dates. The load cannot: `/api` stamps the present.
- **The load waits for reactions, never sends their commands**: a running installation's
  `open_kit` and `installation_window` take them, and a person may not.
