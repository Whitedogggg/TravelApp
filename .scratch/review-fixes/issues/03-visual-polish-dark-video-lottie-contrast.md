# 03: Visual polish: always-dark Video tab, working Lottie, readable CTA, no clipped text

**What to build:** The `Video` tab renders fully dark (app bar, feed and floating menu bar) even when the device is in Light mode. Lottie empty/loading/saved-offline animations actually animate. The primary "Tạo lịch trình" button is readable with a clearly distinct disabled state. Key buttons and chips stay on one line and important text is not truncated. The floating menu bar never covers the last item of a scrolled list.

**Blocked by:** 02 (touches the same screens; sequenced to avoid conflicts)

**Status:** ready-for-agent

- [ ] Widget test: with platform brightness Light, the `Video` tab's app bar, background and menu bar use the dark theme scope and menu labels meet `>= 4.5:1` contrast
- [ ] Lottie assets are valid animations with more than one frame; reduced-motion still renders a static frame
- [ ] Primary CTA enabled vs disabled states differ visibly (colour/opacity) and text contrast `>= 4.5:1` in both themes
- [ ] At 375x812 the review-sheet copy button, `BudgetMode` toggle and cost chips do not wrap mid-label; source/tip lines are not ellipsised away
- [ ] Last list item on Trang chủ, Khám phá and Đã lưu is fully visible above the floating menu bar
- [ ] Reduced-motion and dark-mode behaviour from the previous spec unchanged; `tool/smoke.ps1 -Fast` passes

## Comments