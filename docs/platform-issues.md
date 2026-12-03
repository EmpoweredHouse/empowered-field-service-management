# Platform issues

What this application asked of the platform it runs on (`AGENTS.md`, "The platform is ours"), and
what changes here once each is fixed. `/ehos-app:retro` keeps it. It holds what an issue means
here, not its state: `gh issue view <link>` says that.

A row that ends with one of this repository's pull requests, in italics, names a workaround that
pull request brings: true once it merges.

## Open

| Issue | What is wrong | What changes here when it is fixed |
| --- | --- | --- |
| ehos_contract, not filed yet | A promise's `within` is a fixed time from its `from`, so "installed by the end of the confirmed window" cannot end at the day an event names. The workaround: `installation_window` opens the window on its first day (`window_opened`), the promise `installed_within_the_window` counts 14 days from it, and `window_at_most_two_weeks` caps a window at 14 days. | The promise counts from `window_confirmed` to the end of the window it names; `window_opened`, its timer and the cap can go, after saying what happens to their stored events. |
| ehos_contract, not filed yet | A promise's `within` is a fixed time, so "four working hours" (09:00 to 17:00 on a calendar's working days) cannot be stated. The workaround: `answer_clock` computes the due time (`Fulfilment.WorkingHours`) and records `answer_overdue` then, `Planning` judges `window_answered_within_four_hours` by it, and the engine's promise counts five days, the longest four working hours take, so the conformance report counts an answer late by less than that as kept. | The promise counts four working hours of a calendar the contract declares; the verdict in `Planning`, the five days and `answer_clock` go, after saying what happens to the stored `answer_overdue` events. |
| ehos_contract, not filed yet | A query's scenario compares a timestamp with its precision: a table answers microseconds, so `"2026-11-23T09:00:00Z"` does not match what was written as it. The workaround: the answers of `orders.ex`'s scenarios write timestamps as `…:00.000000Z`. | The answers write `…:00Z`. |
| ehos_contract, not filed yet | A query answers its read model's rows only, so a query that computes its answer (`estimate_installation_window`, `suggest_crew`) needs a read model of the answer's shape that keeps the data in tables of its own. The workaround: `installation_estimate` and `crew_suggestions` declare no table and keep their calendars through `KestrowFieldService.Fulfilment.CrewCalendar`. | The two queries read one calendar read model, and `CrewCalendar`'s tables go. |
| ehos_contract, not filed yet | A field cannot hold a map of free keys, so an order line's configuration, attribute to value, is a list of `{attribute, value}` pairs (docs/integration.md, "Decisions"). | `configuration` may become a map, as a new version of `order_accepted`. |
| ehos_contract, not filed yet | A promise's window opens at the first `from` of a run, so `installed_within_the_window` judges an order's first opened window only: a window rescheduled keeps it (`or_else`), and the next one is not measured. | Each opened window is judged, and a run that misses a later window is breached. |
| eh-os, not filed yet | No application calls another as itself. The workaround: Sales asks `estimate_installation_window` and `order_status` as the signed-in person, holding `sales_coordinator`. | Sales calls as itself, with a credential of its own, and the role `sales_coordinator` goes after Sales agrees. |
| ehos_contract, not filed yet | No public function hands a message to an inbox in a test, and no inbox listens in the tests, where no subscription runs. The workaround: `test/kestrow_field_service_web/sales_handover_test.exs` calls `EhosContract.Inbox.take/2` and finds the inbox in `EhosContract.Implementations.inboxes/0`, both `@doc false`. | The test delivers through `EhosContract.Testing`. |
| eh-os, not filed yet | The installation gives no master key, so no field is `personal:`. Installers' names stay in the log as written (`registered`, `installer_assigned`), in the board and calendars, and in what Sales reads; an erasure would not reach them. | The name fields become `personal:` as new versions of those events, the read models that keep a name get `forget/2`, and Sales reads no crew names. |
| ehos_contract, not filed yet | `EhosContract.Trace.evaluate/3` names one run by its key (`instance:`), which no documented function gives: the engine builds it with `EhosContract.Key.join/1`, `@doc false`. The workaround: `KestrowFieldService.Planning` builds an order's run key with that function, and maps verdicts back through it. | `Planning` names a run through the engine's public function, or by its correlation values. |
| ehos-app, not filed yet | The template's own sections of `TESTING.md`, `docs/elixir.md` and the web layer's `AGENTS.md` name its example, which this application removed; they now name this application's code. | An upgrade of the template rewrites those sections without the example, and this row goes. |
| ehos-app, not filed yet | A new policy or process manager takes the seeded events as history, so in a fresh ephemeral environment `open_kit` opens no kit and `installation_window` opens no window for the seed's orders. The workaround: `open_kit_line` and `open_window` name `:sample_data` in `by:`, and `KestrowFieldService.Seed.Story` issues them. | Their `by:` loses `:sample_data`, and the story stops issuing them. |
| ehos-tools (ehos_design), not filed yet | ehos_design's tokens predate the EmpoweredHouse design system [FINAL] the pages are drawn on: no `--accent-mark` (lime as a mark: bars, lines, rings), light `--lime-deep` #4A7314 where the design has #5A8A1A, and light `--accent-ink` lime-deep where the design has the text's ink. The workaround: `assets/css/app.css` sets them, with the design's data-viz ramp `--load-1…4`, in the four places the tokens set a theme. | A release of ehos_design with the [FINAL] tokens; the overrides in `app.css` go, and `--load-1…4` stays unless the design system takes the ramp. |

## Done

| Issue | What changed here |
| --- | --- |
