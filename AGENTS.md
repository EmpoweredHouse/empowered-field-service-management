<!-- ehos_app:agents -->
# EHOS application

This application runs on [EHOS](https://github.com/EmpoweredHouse/eh-os), a platform built around
one question: does deployed software still do what the company agreed? The engine checks it against the application's contracts.
[VISION.md](VISION.md) says what that means here.
`ehos_app`, the template, writes this section and an upgrade rewrites it: change the rest instead.

## Essentials

- **The toolchain** is the Erlang and Elixir `.tool-versions` pins (`mise install`), and
  PostgreSQL, which `mix setup` starts in Docker. `mix setup` once; `mix phx.server` serves it (DEVELOPMENT.md, "Running and trying it").
- **While working**, `mix test <file>:<line>`; **before every commit**, `mix precommit`;
  `ehosctl verify` runs what CI runs.
- **Skills** are the `ehos-app` and `ehos-contract` plugins' (DEVELOPMENT.md's table names each step's): use the native loader, or read the exact `SKILL.md` and references with a filesystem tool; never recall them.
  Codex loads the same names from marketplace plugins. Trust this project, then run `mix ehos_app.codex.setup` and restart Codex.
  A missing Claude Skill tool is not a missing skill: use the installed path supplied by Codex, including for nested instructions.
  In Codex, these rules override Claude-specific skill directions. Keep `ship` and `review` user-invoked; append `--harness codex` to review `record` and `check` commands.

## Before you change anything

1. Read [VISION.md](VISION.md), then [DEVELOPMENT.md](DEVELOPMENT.md), then
   [ARCHITECTURE.md](ARCHITECTURE.md), and [TESTING.md](TESTING.md) before writing a test. The
   code says what the application is today; the vision says what it is becoming, and the EHOS
   principles it may not contradict. A change that is correct locally can still work against the
   vision: name the conflict, don't work around it.
2. Read the nested `AGENTS.md` of every directory you touch, and the topic doc for the area (both
   are listed below this section). [ARCHITECTURE.md](ARCHITECTURE.md), "Where the platform
   documents itself", lists the engine's, the verifier's, the template's and EHOS's own.

## How a change is made: contract first

[DEVELOPMENT.md](DEVELOPMENT.md) has the cycle step by step, and the skill each step is done with.
In short:

1. **Find what the change does to the contract** (`mix ehos_contract.view --details`). Not every
   change touches one; one that adds a business fact, rule, actor, command, query or promise does.
2. **Change the contract first** (`/ehos-contract:add-event`, `/ehos-contract:change-contract`),
   with a scenario for every new command and a `rejected` one for every new invariant. A deployed
   contract has history: never rename or remove an event or a field without saying what it does to
   stored events. A change to a command's name, fields or `by:`, to a publication, or to a promise,
   waits for the process owner's agreement.
3. **Check it before writing code**: `mix compile --warnings-as-errors`,
   `mix ehos_contract.check`, and the scenarios.
4. **Then implement** (`/ehos-contract:write-decider`, `/ehos-contract:write-reaction`,
   `/ehos-app:elixir`), test each command on `/api` with a credential, and build what serves it.
5. **`mix precommit`, then `ehosctl verify`**, then the review (`/ehos-app:pre-pr-review`), then
   the pull request, which says what changed in the contract.

## EHOS's rules come first

- **A business fact is an event declared in a contract.** The domain is `lib/*/domain.ex`, and the
  contracts that use it live in `lib/*/contracts/`, whose `AGENTS.md` has the rules for writing
  one; the engine's reference is `deps/ehos_contract/packages/ehos_contract/docs/contract.md`. `emit` refuses anything a contract
  does not declare.
- **`ehos.yaml` states what the application needs, never how it is provided:** a database, the
  ports it listens on, where it is probed, the utility services it calls. Nothing in it changes when
  the database is outside the installation, for example on Cloud SQL or RDS. EHOS defines the
  format, and the comment at the top of the file names its schema; the application's name and
  capabilities come from the contracts. The endpoints listen on the ports it declares.

## Safety

What a mistake here costs someone outside this repository.

- **A deployed contract is production.** Other applications read its publications, and its log
  holds every event it recorded: never rename or remove an event or a field without saying what
  it does to stored events, and change a publication only as a new version.
- **Every command arrives with a credential EHOS issued.** `EhosContract.Auth.Plug` verifies it in
  front of `EhosContract.Plug`, and a page issues a command with `EhosContract.call/3` and the
  actor `EhosContract.Auth.Session.actor/2` gives; never add a way to a command that skips both.
- **No secret in the code, `ehos.yaml`, a log or a chat.** EHOS gives the application its secrets
  as variables, which `config/runtime.exs` reads. Log ids and kinds, never content: an event's or
  a request's id, never its payload, a person's details or a parameter's value
  (`LogRedaction` keeps a crashed process's state out of its report).
- **Never read another application's data.** A fact another application needs leaves this one as
  an event a contract publishes.
- **No DDL while the application runs, and no hand on an environment's data.** Only the
  migrations, run before the new release starts, change a table, so a column is dropped in two
  deploys; data changes through a command or a migration, never a console.

## How Elixir is written

Load `/ehos-app:elixir` and read [docs/elixir.md](docs/elixir.md) before writing Elixir or a test.
In short: a collaborator a test replaces is a behaviour, mocked with Hammox, and a contract's part
gets none; a page or controller makes one context call and renders
(`lib/kestrow_field_service_web/AGENTS.md`); no `case` or `with` inside another.

## Execution discipline

- **Beyond a small fix, a plan in phases** before any code (`/ehos-app:plan`, in gitignored
  `.plans/`, never committed), and a stop after each phase for the user's go or no-go.
- **A commit after every finished step**, each green under `mix precommit`, each small enough to
  review on its own.
- **Before changing an established pattern, read the `git log` of the files it lives in.** The
  design is often deliberate, and the commits say why.

## Docs rules

Docs are present-tense contracts: intent, contracts between apps, invariants, gotchas, decisions
with the alternative rejected. No lists you could regenerate from the code (modules, endpoints,
trees): name the file that is the source. One fact lives in one place; the rest links to it.

- A change in behaviour, or a shipped plan (history), updates the area's topic doc in its PR.
- There are no ADRs. A decision is a short entry under **Decisions** in the doc it governs: what
  we chose, why, what we rejected. The long argument belongs in the PR description.
- A rule that can be a check becomes a check, and the doc names the check.

## The gate and pull requests

- **`mix precommit` before every commit.** It audits `mix.lock` (TESTING.md, "Dependency
  advisories"), compiles with warnings as errors, runs the contract's checks, formats, and runs
  the tests, warnings as errors; `test/harness_test.exs` among them keeps these docs honest.
- **Review before every pull request.** `/ehos-app:pre-pr-review` reviews the change, settles
  what it finds and records the commit with `MIX_ENV=dev mix ehos_app.review record`; a hook in
  `.claude/settings.json` refuses `gh pr create` from a commit it has not recorded, and the
  `review` workflow fails a pull request whose description has no `## Review` section.
  Its last step opens a draft (`/ehos-app:pull-request`); a human makes it ready after a test, or a read for documentation alone.
- **The UI follows the EmpoweredHouse design system** by default, from the `ehos_design`
  dependency (`deps/ehos_design/packages/ehos_design/README.md`). It is the application's to change.

## The platform is ours

The engine, the template, EHOS and the design system are EmpoweredHouse's: when one gets in the
way, fix it at its source, and have any workaround here name its issue, which `/ehos-app:retro`
drafts after a pull request and lists in [docs/platform-issues.md](docs/platform-issues.md).
<!-- /ehos_app:agents -->

# KestrowFieldService

<!-- One paragraph: what this application does and for whom, in the words of VISION.md. -->

This part of the file is the application's own. The installer wrote it once and never rewrites it.

## Repo structure

| Path | What |
| --- | --- |
| `lib/kestrow_field_service/` | the domain (`domain.ex`), the contracts in `contracts/`, their implementations, and the contexts |
| `lib/kestrow_field_service_web/` | the web layer: the router, the controllers and components, the health plug |
| `priv/repo/migrations/` | Oban's migration, then the engine's and the verifier's, then the application's own |
| `config/runtime.exs` | the configuration in production, from the variables EHOS gives the application |
| `ehos.yaml` | what the application needs from EHOS, in the format EHOS defines |
| `test/` | the tests; `test/harness_test.exs` checks the docs |
| `docs/` | topic docs, one per area |
| `.claude/settings.json` | Claude Code's settings, which enable the `ehos-app` and `eh-os-contract` plugins and their skills |

## Where to read

| Area | Doc |
| --- | --- |
| What EHOS is, and what this application is for | [VISION.md](VISION.md) |
| The development cycle, running, building, deploying, upgrading | [DEVELOPMENT.md](DEVELOPMENT.md) |
| How a request flows, supervision, configuration, the image, decisions | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Running and writing tests | [TESTING.md](TESTING.md) |
| Writing Elixir and its tests | [docs/elixir.md](docs/elixir.md) |
| What this application asked of the platform, and what changes here once it is fixed | [docs/platform-issues.md](docs/platform-issues.md) |
| Writing a domain or a contract | [lib/kestrow_field_service/contracts/AGENTS.md](lib/kestrow_field_service/contracts/AGENTS.md) |
| The web layer | [lib/kestrow_field_service_web/AGENTS.md](lib/kestrow_field_service_web/AGENTS.md), and Phoenix's rules in [docs/phoenix.md](docs/phoenix.md) |
| What Sales calls, and what it gets back | [docs/integration.md](docs/integration.md) |
| The planner's views of crews and promises, and their rules | [docs/planning.md](docs/planning.md) |
| The pages: who sees what, how each is built, the data they draw that the contracts do not keep | [docs/pages.md](docs/pages.md) |
| The demo's data: the seed and the load through `/api` | [docs/demo-data.md](docs/demo-data.md) |

A new topic doc goes in `docs/`, and gets a row here.

## Nested AGENTS.md files

- [lib/kestrow_field_service/contracts/AGENTS.md](lib/kestrow_field_service/contracts/AGENTS.md): writing a contract.
- [lib/kestrow_field_service_web/AGENTS.md](lib/kestrow_field_service_web/AGENTS.md): the web layer.

Each has a `CLAUDE.md` beside it that loads it, since Claude Code reads a nested `AGENTS.md`
only through one; a new nested `AGENTS.md` gets its `CLAUDE.md`, and a line here.

## Boundaries

<!-- What holds across the whole application, beyond EHOS's rules above, so that breaking it is a
design change rather than an implementation detail. -->

## Key patterns

- **A command** is declared in a contract, decided by its implementation, and dispatched by the
  engine, which appends it to the log: `accept_order` (`contracts/orders.ex`), decided by
  `fulfilment/installation.ex`. A rule across units is a `dcb`, `crew_booking`.
- **Configuration** that differs between environments comes from the variables EHOS gives the
  application, read in `config/runtime.exs`, never from a value written into the code.

## Gotchas

- A migration runs before the new release starts, so the old release must survive it: a drop
  ships in two deploys.
- `mix precommit` formats files and unlocks unused dependencies, so it is not a read-only check.

## Review-proven rules

<!-- Empty until this application has a review history. Distil them from the `## Review`
sections and review threads of its merged PRs: the defects reviews found again and again, and
authors agreed with on sight. `/ehos-app:pre-pr-review` proposes one when a finding repeats, and
looks for every rule here on purpose. Each rule is one bold sentence, then how to apply it, then
the PRs it came from. Not style. -->
