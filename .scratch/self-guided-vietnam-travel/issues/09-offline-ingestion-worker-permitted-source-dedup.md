# 09: Separate offline ingestion worker + permitted source + dedup

**What to build:** background worker, periodic refresh, permitted source/API only/no ToS scraping, clean text, dedup `Place`/links, normalize `Destination`, classify `Place`/`BudgetTier`, extract cost/food tips, source + attribution, update pre-indexed `Place`/`ReviewChunk`, never block `/generate`, no pgvector default, tests.

**Blocked by:** 04 `Review` + `ReviewChunk` evidence + source/attribution

**Status:** ready-for-agent

- [ ] separate background worker; periodic refresh; permitted sources/APIs only; no raw scrape; no ToS violation; no realtime ingestion in `/api/itineraries/generate`; clean text; dedup `Place`/links; normalize `Destination`; classify `Place`/`BudgetTier`; extract cost/food tips; source + attribution; update pre-indexed `Place`/`ReviewChunk`; no blocking core; no pgvector/Redis default; tests.

## Comments
