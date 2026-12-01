# 03: Dedicated `Bản đồ` & `Khám phá` tabs with cross-tab `Destination`/`Place` coordination

**What to build:** Promote `Bản đồ` and `Khám phá` into first-class Glassmorphism tabs inside the 5-tab shell: `Bản đồ` shows the active `Itinerary` ordered route (or the selected `Destination`'s grounded DB `Place`s with a quick CTA to generate an `Itinerary` when none exists yet), PostGIS radius/type/`BudgetTier` filters, and focused-`Place` highlighting; `Khám phá` renders paginated Vietnam-wide `Destination` and `Place` browsing with `PlaceType`/`BudgetTier` filters, honest verification status, and quick jumps to `Bản đồ` or `Video` for any chosen `Place`.

**Blocked by:** 01 Liquid Glass + Aurora/Night theme primitives, `lottie` motion tokens & 5-tab stateful shell

**Status:** ready-for-agent

- [ ] `Bản đồ` tab works immediately even before an `Itinerary` is generated (showing selected `Destination` `Place`s + quick generate CTA) and updates automatically when an `Itinerary` is generated or a `Place` is focused.
- [ ] `Bản đồ` preserves ordered markers per day (`1..N`), route polylines, `avg_duration_mins`, known DB coordinates only, and Glassmorphism filter controls.
- [ ] `Khám phá` tab provides paginated `Destination` and `Place` discovery (`hasMore` paging, `PlaceType` and `BudgetTier` filters, `source_quality_note` and `Chưa kiểm chứng` indicators).
- [ ] `Khám phá` lets `Traveler` jump directly to `Bản đồ` focused on a `Place` or open `Video` filtered to that `Place`.
- [ ] `TravelApp` root-seam tests verify `Bản đồ` empty/populated/focused states, `Khám phá` pagination/filtering, and cross-tab coordination without losing `Trang chủ` state.

## Comments
