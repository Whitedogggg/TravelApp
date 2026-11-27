# 03: `BudgetMode=saving|comfort` + preferences + materially different cost output

**What to build:** `saving` vs `comfort` changes filtering/ordering/prompts/results; per-item + total `est_cost`, currency, `BudgetTier` vs `BudgetMode` not conflated; Flutter control + server invariants + tests.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** ready-for-agent

- [ ] `BudgetMode=saving|comfort`; preferences separate; `BudgetTier=saving|moderate|comfort` not conflated; `saving` prioritizes cheap food/lodging/tickets/compact movement/`saving`/`moderate` `Place`s; `comfort` prioritizes comfort/convenience/rest/quality; `saving` vs `comfort` outputs differ materially; per-item + total `est_cost`, currency, `BudgetTier` shown; `est_cost` labeled estimate not guaranteed price; Flutter `BudgetMode` control + server invariants + tests.

## Comments
