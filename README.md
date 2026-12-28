# Empowered Field Service Management

**Can you send a qualified crew with the right parts on the day you promised?**

Field Service helps planners schedule installations, warehouse teams prepare the kit
and installers report what happened on site. It runs on [EmpoweredHouse OS](https://github.com/EmpoweredHouse/eh-os)
alongside [Empowered CPQ](https://github.com/EmpoweredHouse/empowered-cpq).

[Product tour](#who-can-take-the-job) · [Try it locally](#try-it-locally) · [Quick start](#quick-start) · [Adapt the demo](#adapt-the-demo)

![Schedule of open orders showing installation windows, a missing crew and late parts](docs/screenshots/schedule.png)

## Who can take the job?

An example manufacturer has promised to fit 10 fire doors at Lune Street Offices in Preston
from 14 to 16 December. The job takes 40 crew hours. Eight installers are on the roster.
Only three can take the job.

Priya is free all three days, but her fire door certificate expires on 4 December.
Kasia and Sam are already booked on another order. Field Service checks the whole
installation window and suggests two qualified pairs.

![Crew options for Lune Street Offices, with Priya’s certificate ending before the installation window](docs/screenshots/crew.png)

## What could delay installation?

**A late delivery.** On order **KO-0090** at Arden Quarter, the crew starts on Monday
7 December. The supplier expects to deliver 22 door leaves on Tuesday 8 December.
The warehouse can see which part is late and ask the supplier for an earlier delivery
or alert the planner.

![Kitting flags the Arden Quarter delivery one day after the crew starts](docs/screenshots/kitting.png)

**A site that isn’t ready.** At Meadow Lane Flats, the crew arrived before the door openings
were ready. Open **KO-0087** to see the site report, the original dates and the new window
of 1 to 3 December. Kasia and Sam were free for the new dates, so they kept the job.

![Meadow Lane Flats order history showing the crew’s site report and the rescheduled installation](docs/screenshots/site.png)

## Try it locally

The screenshots show the running app with its default sample data. The three orders in
this walkthrough have installation windows in **December 2026**. You can explore them
without running CPQ or connecting to an EHOS installation.

1. Follow the [quick start](#quick-start). Open the sign-in link printed by the server,
   select **field-service.planner** under **Actors** and choose **Sign in**.
2. Open the [sample schedule](http://localhost:4100/schedule?from=2026-11-09).
   If you use another port, open **Schedule** and move back to November 2026. Look for **KO-0088** marked **No crew**.
3. Open **Book crews** and select **KO-0088**. Compare the suggested pairs and check why
   Priya cannot take the job.
4. Choose **Assign Dan and Joe**. Look for **Crew booked**, then open
   [the local order](http://localhost:4100/orders/KO-0088) to see both names under **Window and crew**.
5. Open **Kitting** and select **KO-0090** to see the late delivery. On
   [the Meadow Lane order](http://localhost:4100/orders/KO-0087), choose **From site** to isolate the crew’s reports.

Already booked the pair? The order leaves **Book crews**. You can still open its
[crew page](http://localhost:4100/orders/KO-0088/crew) to inspect the booking.

## Adapt the demo

Walk through a recent installation with a planner, a warehouse lead and an installer.
Compare the decisions they made with the rules in the demo.

| Decision | Where to start |
| --- | --- |
| How soon must we answer sales? | The [installation process](lib/field_service/processes/order_to_installation.ex) gives the planner four working hours to confirm a window or propose another. |
| Who can take the job? | The [workforce contract](lib/field_service/contracts/workforce.ex) records qualifications and time off. The [orders contract](lib/field_service/contracts/orders.ex) checks bookings. |
| When is the kit ready? | The [kitting contract](lib/field_service/contracts/kitting.ex) tracks parts from stock or a supplier. |

See the [sample data](docs/demo-data.md), [sales integration](docs/integration.md)
and [contract-first development guide](DEVELOPMENT.md#the-cycle-contract-first).

---

<!-- ehos_app:readme -->
This application runs on [EHOS](https://github.com/EmpoweredHouse/eh-os), a platform for the
software a company runs its business on. Its business rules are written as contracts, in
`lib/field_service/contracts/`. EHOS deploys it from what `ehos.yaml` declares, and every action
taken through it is authorised and recorded. [VISION.md](VISION.md) says what that means for this
application.

`ehos_app`, the template the application was generated from, writes this section, and an upgrade
of the template rewrites it. The rest of the file is the application's.

## Quick start

You need [mise](https://mise.jdx.dev), Docker, which runs PostgreSQL from `compose.yaml`, and
`ehosctl`, the command-line tool for EHOS:

```sh
mise use -g github:EmpoweredHouse/ehos-tools   # ehosctl
mise install                                    # the Erlang and Elixir .tool-versions pins
mix setup                                       # dependencies, the database, the assets
mix phx.server
```

The application answers at [localhost:4100](http://localhost:4100), and
its health checks at `localhost:4101/health/ready`. People sign in through EHOS;
locally, at the `/dev/sign-in` address the terminal prints ([DEVELOPMENT.md](DEVELOPMENT.md)), and
the tests sign in with a test credential.

## Everyday commands

| What | Command |
| --- | --- |
| Run the tests | `mix test` |
| Check everything before a commit | `mix precommit` |
| Check what CI checks, and have EHOS check `ehos.yaml` and the manifest | `ehosctl verify` |
| See the domain and its contracts as a tree | `mix ehos_contract.view --details` |
| Deploy a build | `ehosctl deploy field-service --env <env> --image <image> --manifest <file> [--graph <file>]…` |
| See whether the template, the engine or EHOS has a newer release | `ehosctl versions` |

How a change is made, built and deployed, step by step: [DEVELOPMENT.md](DEVELOPMENT.md).

## Read next

| Doc | What it holds |
| --- | --- |
| [VISION.md](VISION.md) | What the application is for, and what EHOS asks of it |
| [DEVELOPMENT.md](DEVELOPMENT.md) | The development cycle, contract first; running, building, deploying, upgrading |
| [ARCHITECTURE.md](ARCHITECTURE.md) | How a request flows, what starts in what order, what EHOS gives the application |
| [TESTING.md](TESTING.md) | How tests are run and written |
| [AGENTS.md](AGENTS.md) | The rules for coding agents, which hold for people too |

## What it is built on

| Part | What it is | Its docs |
| --- | --- | --- |
| [EHOS](https://github.com/EmpoweredHouse/eh-os) | The platform: identity, deployment, governance | Its [vision](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/VISION.md), [architecture](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/ARCHITECTURE.md) and [`ehos.yaml`](https://github.com/EmpoweredHouse/eh-os/blob/main/docs/ehos-yaml.md) |
| [`ehosctl`](https://github.com/EmpoweredHouse/ehos-tools/blob/main/packages/ehosctl/README.md) | The command-line tool: verify, deploy, call, upgrade | `ehosctl help <command>` |
| [`ehos_contract`](https://github.com/EmpoweredHouse/ehos_contract) | The contract engine: the domain and contract DSLs, dispatch, the event log | `deps/ehos_contract/packages/ehos_contract/docs/contract.md`, and the rest of `docs/` beside it |
| `ehos_contract_auth` | Verifies the credentials EHOS issues, and signs people in | `deps/ehos_contract_auth/packages/ehos_contract_auth/README.md` |
| `ehos_design` | The EmpoweredHouse design system, the default look | `deps/ehos_design/packages/ehos_design/README.md` |
| [`ehos_app`](https://github.com/EmpoweredHouse/ehos-tools) | The template, kept as a dependency so it can be upgraded | `deps/ehos_app/packages/ehos_app/README.md` |

The paths are under `deps/`, at the versions `mix.lock` holds, once `mix deps.get` has run.
<!-- /ehos_app:readme -->

## License

See [LICENSE](LICENSE).
