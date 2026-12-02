# 04: "Xem Video Review" on an Itinerary stop switches to the Video tab

**What to build:** Tapping "Xem Video Review" on a `Place` in the `Itinerary` switches the shell to the `Video` tab in single-`Place` mode with the reset chip back to the whole `Destination`, exactly like opening from Khám phá, instead of pushing a separate page.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Widget test at the `TravelApp` seam: tapping "Xem Video Review" on a stop selects the `Video` tab, filters to that `Place`, and shows the reset-to-`Destination` chip
- [ ] No separate route is pushed; the bottom menu bar stays visible
- [ ] Offline reopened snapshot: tapping it shows the network-needed state inside the `Video` tab without losing the snapshot
- [ ] The two legacy tests asserting the pushed route/`Navigator.pop()` are migrated to the new behaviour
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments