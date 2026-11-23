# Platform issues

What this application asked of the platform it runs on (`AGENTS.md`, "The platform is ours"), and
what changes here once each is fixed. `/ehos-app:retro` keeps it. It holds what an issue means
here, not its state: `gh issue view <link>` says that.

A row that ends with one of this repository's pull requests, in italics, names a workaround that
pull request brings: true once it merges.

## Open

| Issue | What is wrong | What changes here when it is fixed |
| --- | --- | --- |
| eh-os-contract, not filed yet | A promise's `within` is a fixed time from its `from`, so "installed by the end of the confirmed window" cannot end at the day an event names. The workaround: `installation_window` opens the window on its first day (`window_opened`), the promise `installed_within_the_window` counts 14 days from it, and `window_at_most_two_weeks` caps a window at 14 days. | The promise counts from `window_confirmed` to the end of the window it names; `window_opened`, its timer and the cap can go, after saying what happens to their stored events. |
| eh-os-contract, not filed yet | A query's scenario compares a timestamp with its precision: a table answers microseconds, so `"2026-11-23T09:00:00Z"` does not match what was written as it. The workaround: the answers of `orders.ex`'s scenarios write timestamps as `…:00.000000Z`. | The answers write `…:00Z`. |
| eh-os-contract, not filed yet | A query answers its read model's rows only, so a query that computes its answer (`estimate_installation_window`, `suggest_crew`) needs a read model of the answer's shape that keeps the data in tables of its own. The workaround: `installation_estimate` and `crew_suggestions` declare no table and keep their calendars through `KestrowFieldService.Fulfilment.CrewCalendar`. | The two queries read one calendar read model, and `CrewCalendar`'s tables go. |
| eh-os-contract, not filed yet | A field cannot hold a map of free keys, so an order line's configuration, attribute to value, is a list of `{attribute, value}` pairs (docs/integration.md, "Decisions"). | `configuration` may become a map, as a new version of `order_accepted`. |
| ehos-app, not filed yet | A new policy or process manager takes the seeded events as history, so in a fresh ephemeral environment `open_kit` opens no kit and `installation_window` opens no window for the seed's orders. The workaround: `open_kit_line` and `open_window` name `:sample_data` in `by:`, and `KestrowFieldService.Seed.Story` issues them. | Their `by:` loses `:sample_data`, and the story stops issuing them. |

## Done

| Issue | What changed here |
| --- | --- |
