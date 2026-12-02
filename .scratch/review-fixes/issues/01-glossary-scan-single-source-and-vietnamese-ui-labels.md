# 01: Single-source glossary scan that allows Vietnamese UI labels

**What to build:** The `GLOSSARY.md` `_Avoid_` check runs from one shared definition used by both the local smoke suite and CI, and no longer blocks "địa điểm" / "điểm đến", which are now the Vietnamese UI labels for `Place` / `Destination`. Prefactor that unblocks the Vietnamese UI copy ticket.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] The avoided-terms list lives in exactly one place; smoke script and CI both use it (no duplicated regex)
- [ ] "địa điểm" and "điểm đến" in app code no longer fail smoke or CI; every remaining `_Avoid_` term in `GLOSSARY.md` still fails them
- [ ] A deliberately planted avoided term (e.g. "venue") makes the check fail locally and in CI
- [ ] `tool/smoke.ps1 -Fast` and CI pass on the branch

## Comments