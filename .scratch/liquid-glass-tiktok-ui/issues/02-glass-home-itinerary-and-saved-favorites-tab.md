# 02: Glassmorphism `Trang chủ` (`Itinerary` + Lottie states) & `Đã lưu` (offline snapshots + local favorite `Place`s)

**What to build:** Refresh `Trang chủ` with Glassmorphism `Itinerary` input/result cards, staggered card entrances (`< 500ms`), and Lottie `loading` / `saved_offline` / `empty` visual states while preserving `BudgetMode`, `BudgetTier`, `CostBreakdown`, `est_cost` estimate disclaimers, and `Chưa kiểm chứng` badges; upgrade `Đã lưu` to include a local `FavoritePlacesStore` (`SharedPreferences`-backed, zero account sync) alongside offline saved `Itinerary` snapshots so `Traveler` can bookmark/unbookmark `Place`s locally and access them offline.

**Blocked by:** 01 Liquid Glass + Aurora/Night theme primitives, `lottie` motion tokens & 5-tab stateful shell

**Status:** ready-for-agent

- [ ] `Trang chủ` renders Glassmorphism cards over `AuroraBackdrop`, staggered day/item reveals (`< 500ms`, `disableAnimations`-safe), and Lottie loading/saved confirmation feedback while keeping honest pre-indexed copy.
- [ ] All existing `BudgetMode` vs `BudgetTier`, `preferences`, `CostBreakdown`, `est_cost` disclaimer, and `Review` evidence summaries remain intact.
- [ ] `FavoritePlacesStore` persists bookmarked `Place` summaries locally on-device (`SharedPreferences`, zero server sync or auth) and allows removing favorites cleanly.
- [ ] `Đã lưu` tab displays both offline saved `Itinerary` snapshots and locally saved favorite `Place`s with clear offline-scope boundary copy (`Video` / live data require network).
- [ ] `TravelApp` root-seam tests verify staggered/reduced-motion rendering, Lottie state transitions, local favorite persistence across reloads, and offline snapshot reopening with zero API calls.

## Comments
