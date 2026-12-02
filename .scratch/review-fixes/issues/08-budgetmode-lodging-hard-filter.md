# 08: Lodging hard-filtered by BudgetMode; deterministic planner is primary

**What to build:** `saving` never picks `comfort`-tier lodging and `comfort` never picks `saving`-tier lodging, guaranteed both on the deterministic planner and on any LLM output (validator rejects a wrong-tier lodging and falls back). Other `PlaceType`s keep scoring. The app works fully without any LLM key (ADR-0004 amended).

**Blocked by:** 05 (same cost/lodging code; sequenced to avoid conflicts)

**Status:** ready-for-agent

- [ ] Rust API seam: for every seeded `Destination`, `saving` lodging tier is never `comfort` and `comfort` lodging tier is never `saving`
- [ ] With a fake LLM proposing wrong-tier lodging, the response falls back to a valid plan and never contains that lodging
- [ ] With no LLM key configured, generation succeeds through the deterministic planner
- [ ] A `Destination` lacking any allowed-tier lodging returns a clear message instead of a wrong-tier pick
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments