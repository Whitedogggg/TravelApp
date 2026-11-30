# Coding Standards

Judgement-call rules for `/code-review` and implementation across `backend/` and `app/`. Mechanical checks (formatting, clippy, analyzer, SQLx migration LF endings, `GLOSSARY.md` `_Avoid_` scan) run deterministically in `tool/smoke.ps1`.

- **Minimal wire contract**: Include only fields in Rust `serde` responses and Dart models that the Flutter UI actually consumes. Defer speculative fields and `_`-prefixed future hooks until the ticket that wires them.
- **Keep `BudgetMode` and `BudgetTier` distinct (ADR-0004)**: Express `BudgetMode` priorities (`saving` vs `comfort`) through scoring and tie-breakers (cost vs duration/rest quality) so cross-tier `Place`s remain reachable when `preferences` strongly favor them, rather than hard-excluding `BudgetTier`s.
- **Explicit estimate attribution**: Label computed `est_cost` totals and movement estimates clearly as reference estimates covering both DB `Place` data and distance-based estimates, never as guaranteed prices.
- **Domain types over primitives**: Model closed wire concepts (`BudgetMode`, `BudgetTier`, `PlaceType`, `MovementMode`) as Rust and Dart `enum`s; bundle repeating planning parameters into a small context struct instead of passing parameter clumps.
- **Honest verification defaults**: Mark synthetic or placeholder seed data as `unverified` (`is_verified = FALSE`); only mark `verified` when backed by real permitted ingestion.
- **Scope assertions to implemented behavior**: In ticket tests, assert invariants of implemented behavior and explicit omission rules (such as a `Place` with zero DB `Review`s), not the absence of unimplemented future-ticket fields.
