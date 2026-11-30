# 10: Vietnam-wide expansion + source quality + scale

**What to build:** Vietnam-wide `Destination` coverage, paging compact payloads, source-quality limits, unverified marking, one-slice → all `Destination`s, safe unknowns, still no fake precision, tests; optional normalized cache only after safe need, no Redis default.

**Blocked by:** 03 `BudgetMode=saving|comfort` + preferences + materially different cost output; 05 PostGIS `Destination`/`Place` filtering + clustering + ordered route map; 06 Structured-output LLM + AI guardrail + safe non-AI fallback + no PII; 09 Separate offline ingestion worker + permitted source + dedup

**Status:** ready-for-agent

- [ ] Vietnam-wide `Destination` coverage; one vertical slice → expand all `Destination`s; paging + compact payloads; source-quality limits visible; unknown facts omitted/marked unverified; no fake precision; no invented `Place`/`Review`/price; normalized cache optional only after safe measured need; no Redis default; no pgvector default; tests.

## Comments
