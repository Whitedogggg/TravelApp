# 09: Seed data clearly marked as sample data

**What to build:** Existing seed `Review`s and invented lodging `Place`s become obviously synthetic dev data (fake-looking handles and links), carry a sample-data flag on the wire, and the app labels them "Dữ liệu mẫu" and hides "Mở video gốc"/copy-link actions for them. Cross-tab adapters omit unknown duration, price and review count instead of filling placeholders.

**Blocked by:** 02

**Status:** done

- [x] No seed migration contains real-looking TikTok/YouTube URLs or creator handles; sample links use an obviously fake domain/handle
- [x] Rust API seam: itinerary, destination places and review feed responses expose the sample-data flag for seed records
- [x] Flutter seam: sample items show "Dữ liệu mẫu" and no external-link actions; real items unaffected
- [x] Flutter seam: a `Place` opened from the `Video` tab without DB summary shows no duration/price/review-count values
- [x] `tool/smoke.ps1 -Fast` passes

## Comments

Migration `0006_sample_data_flag.sql` adds `is_sample` to `places`/`reviews`, flags all seed rows, rewrites seed review links/handles to `https://example.com/du-lieu-mau/<id>` + `@du_lieu_mau`, and renames seed lodging to "Chỗ ở mẫu …".
`is_sample` is on itinerary items, destination places and both review feeds; the app shows a "Dữ liệu mẫu" pill and hides open/copy-link actions for sample items.
`ReviewFeedItem.resolvePlaceSummary` no longer fills duration/price/review counts; `PlaceSummary`/`FavoritePlace` hold them as nullable and the UI omits unknown values.
