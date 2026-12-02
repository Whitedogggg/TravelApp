# 09: Seed data clearly marked as sample data

**What to build:** Existing seed `Review`s and invented lodging `Place`s become obviously synthetic dev data (fake-looking handles and links), carry a sample-data flag on the wire, and the app labels them "Dữ liệu mẫu" and hides "Mở video gốc"/copy-link actions for them. Cross-tab adapters omit unknown duration, price and review count instead of filling placeholders.

**Blocked by:** 02

**Status:** ready-for-agent

- [ ] No seed migration contains real-looking TikTok/YouTube URLs or creator handles; sample links use an obviously fake domain/handle
- [ ] Rust API seam: itinerary, destination places and review feed responses expose the sample-data flag for seed records
- [ ] Flutter seam: sample items show "Dữ liệu mẫu" and no external-link actions; real items unaffected
- [ ] Flutter seam: a `Place` opened from the `Video` tab without DB summary shows no duration/price/review-count values
- [ ] `tool/smoke.ps1 -Fast` passes

## Comments