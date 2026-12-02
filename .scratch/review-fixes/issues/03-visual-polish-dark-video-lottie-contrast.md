# 03: Visual polish: always-dark Video tab, working Lottie, readable CTA, no clipped text

**What to build:** The `Video` tab renders fully dark (app bar, feed and floating menu bar) even when the device is in Light mode. Lottie empty/loading/saved-offline animations actually animate. The primary "Tạo lịch trình" button is readable with a clearly distinct disabled state. Key buttons and chips stay on one line and important text is not truncated. The floating menu bar never covers the last item of a scrolled list.

**Blocked by:** 02 (touches the same screens; sequenced to avoid conflicts)

**Status:** done

- [x] Widget test: with platform brightness Light, the `Video` tab's app bar, background and menu bar use the dark theme scope and menu labels meet `>= 4.5:1` contrast
- [x] Lottie assets are valid animations with more than one frame; reduced-motion still renders a static frame
- [x] Primary CTA enabled vs disabled states differ visibly (colour/opacity) and text contrast `>= 4.5:1` in both themes
- [x] At 375x812 the review-sheet copy button, `BudgetMode` toggle and cost chips do not wrap mid-label; source/tip lines are not ellipsised away
- [x] Last list item on Trang chủ, Khám phá and Đã lưu is fully visible above the floating menu bar
- [x] Reduced-motion and dark-mode behaviour from the previous spec unchanged; `tool/smoke.ps1 -Fast` passes

## Comments

Implemented on rf/03-visual-polish: Video tab wrapped in a fixed Night Obsidian theme scope (opaque dark scaffold + dark menu bar while active); `empty`/`saved_offline` Lottie rebuilt (lottie ignores fill-colour alpha, so translucency now uses `o`; pin no longer hidden; eased multi-frame motion), empty state still plays once because a looping ambient Lottie breaks `pumpAndSettle` across the suite.
Light CTA is orange-700 + white (5.2:1), disabled CTA is opaque surfaceContainerHighest/onSurfaceVariant (>= 5.7:1 both themes); BudgetMode toggle drops the tick icon, review-sheet buttons use `Wrap` (copy label `Sao chép nguồn`), overlay source/tip lines allow 2 lines.
Covered by `app/test/visual_polish_test.dart` at the `TravelApp` seam; the bottom-inset check passed before changes (regression guard only).
