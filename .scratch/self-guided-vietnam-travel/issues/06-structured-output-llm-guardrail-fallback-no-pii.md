# 06: Structured-output LLM + AI guardrail + safe non-AI fallback + no PII

**What to build:** fixed JSON Schema, LLM only selects/orders existing `place_id`s, Rust `serde` validate/retry/recompute, no provider PII, no sensitive cache, fallback, tests. Provider choice waits on `/research`; no unverified provider hardcoded.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** ready-for-agent

- [ ] fixed JSON Schema/Structured Output; cheap provider abstraction; LLM only selects/orders existing `place_id`s + known data; no invented names/coordinates/`place_id`s/`Review`/prices; Rust `serde` validate/retry; recompute `est_cost`; no PII sent unnecessarily; no per-user sensitive cache; safe fallback to non-AI ordering/filtering; `saving` vs `comfort` differ; provider/pricing not unverified; tests incl no hallucination + no PII.

## Comments
