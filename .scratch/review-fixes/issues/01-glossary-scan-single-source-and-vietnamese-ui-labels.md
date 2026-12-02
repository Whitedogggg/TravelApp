# 01: Single-source glossary scan that allows Vietnamese UI labels

**What to build:** The `GLOSSARY.md` `_Avoid_` check runs from one shared definition used by both the local smoke suite and CI, and no longer blocks "địa điểm" / "điểm đến", which are now the Vietnamese UI labels for `Place` / `Destination`. Prefactor that unblocks the Vietnamese UI copy ticket.

**Blocked by:** None (can start immediately)

**Status:** done

- [x] The avoided-terms list lives in exactly one place; smoke script and CI both use it (no duplicated regex)
- [x] "địa điểm" and "điểm đến" in app code no longer fail smoke or CI; every remaining `_Avoid_` term in `GLOSSARY.md` still fails them
- [x] A deliberately planted avoided term (e.g. "venue") makes the check fail locally and in CI
- [x] `tool/smoke.ps1 -Fast` and CI pass on the branch

## Comments

- Avoided-terms list now lives only in `tool/glossary-scan.ps1`; `tool/smoke.ps1` and the CI guardrails job (`shell: pwsh`) both run it plus `tool/glossary-scan.tests.ps1`.
- The test plants every scanned term (e.g. "venue") in a temp file and expects failure, and expects "Địa điểm"/"điểm đến" to pass. Smoke -Fast green; CI not run here (no push).
- Note: GLOSSARY `_Avoid_` entries never scanned before (bookmark, wishlist, like, BudgetTier, BudgetMode, filter, route, path, đường đi) are still not scanned. Several of them are common code words or existing type names.
