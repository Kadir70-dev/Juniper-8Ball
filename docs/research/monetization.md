# Monetization preparation — test mode only (2026-12-06)

Principles kept: no real-money wagering or entry fees, coins are virtual, non-transferable and never sold, no random
paid items, cosmetics only, nothing pay-to-win.

`client/monetize.gd` is the only monetization code. It links **no** ad or store SDK and makes **no** network calls.
- Provider "test" only, available in debug builds only (`OS.is_debug_build()`), off until the player switches it on in
  Settings → "Test ads (debug)". Personalised ads consent is off by default.
- Rewarded sample ad (`shop_bonus`): grants 25 virtual coins, capped at 5 a day; no ad is fetched or shown.
- Sample purchases: two cosmetic bundles (new original cue "Aurora", cloth "Teal") with receipts marked
  `{"test": true, "provider": "test", "price": "TEST 0.00"}`. There are no coin packs.
- `client/monetize_test.gd` (in `scripts/check-offline.sh`) proves: off by default, no reward or purchase while off,
  cap and daily reset, unknown placements pay nothing, purchases grant only cosmetics, no coin bundles exist.

Before any real provider: owner approval, store developer accounts, a privacy policy and consent flow (GDPR/CCPA,
age rating), server-side receipt validation, and a review that rewards stay cosmetic or virtual.
