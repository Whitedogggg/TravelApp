# 06: Structured-output LLM + AI guardrail + safe non-AI fallback + no PII

**What to build:** fixed JSON Schema, LLM only selects/orders existing `place_id`s, Rust `serde` validate/retry/recompute, no provider PII, no sensitive cache, fallback, tests. Provider choice waits on `/research`; no unverified provider hardcoded.

**Blocked by:** 02 Core `POST /api/itineraries/generate` MVP slice for one `Destination`

**Status:** done

- [x] fixed JSON Schema/Structured Output; cheap provider abstraction; LLM only selects/orders existing `place_id`s + known data; no invented names/coordinates/`place_id`s/`Review`/prices; Rust `serde` validate/retry; recompute `est_cost`; no PII sent unnecessarily; no per-user sensitive cache; safe fallback to non-AI ordering/filtering; `saving` vs `comfort` differ; provider/pricing not unverified; tests incl no hallucination + no PII.

## Comments

- Implemented `backend/src/llm.rs` (`LlmPlannerClient`, `itinerary_selection_json_schema()`, `OpenAiStructuredClient` defaulting to `gpt-4.1-nano`, `GeminiStructuredClient` paid-tier adapter defaulting to `gemini-2.5-flash-lite`, `NoopFallbackLlmClient`, PII stripping/anonymization, `BudgetMode`-specific instructions preserving `BudgetTier` separation, strict `serde` + DB candidate validation, single retry on invalid/malformed output, and deterministic fallback to `build_grounded_itinerary`).
- Extracted `hydrate_selected_itinerary` in `backend/src/domain.rs` so both LLM-selected and deterministic fallback itineraries share identical PostgreSQL hydration, distance/movement estimation, `Review` summarization, and server-side `est_cost` / `CostBreakdown` recomputation.
- Wired `build_router_with_llm` into `backend/src/lib.rs` (keeping `build_router` unchanged for existing callers) and verified with 5 integration tests in `backend/tests/llm_guardrail_test.rs`.
