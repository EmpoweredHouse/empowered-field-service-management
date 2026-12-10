# Empowered Field Service Management

Field Service handles installation orders in a company’s operating system. It runs on EHOS
alongside applications such as Sales, which hands over each accepted order. The demo shows
how this works for a company that supplies and fits fire and security doorsets.
The planner commits to an installation window, the warehouse prepares the kit, and the crew
reports from site when the doors are fitted or the site is not ready.

The demo turns field service experts’ knowledge into executable business contracts. For
example, a planner can book an installer only if their qualifications cover the whole
installation window and they are available throughout it. You can try that decision with
[sample orders and crews](docs/demo-data.md).

Use the demo as a starting point for modelling your own operation. Walk an order through
with your planners and installers, identify where their decisions differ, and adapt the
contracts and application to match. See the [contract-first development guide](DEVELOPMENT.md#the-cycle-contract-first).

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
