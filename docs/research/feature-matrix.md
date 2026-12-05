# Feature matrix — Juniper vs. the publicly documented Miniclip 8 Ball Pool feature set (G1)

Date: 2026-12-06. Method: public documentation only (Miniclip help-centre articles, app-store listings, Wikipedia,
press). No Miniclip binary, network traffic, account or live match was touched; nothing here was measured on the
reference game. Each Miniclip row says where the claim comes from. "Juniper" states what exists in this repository
and the test that proves it.

Status keys: **done** (implemented and tested here), **partial**, **missing**, **out** (deliberately not built:
money, wagering or third-party IP), **unverified** (built, but no evidence on a device).

Sources (accessed 2026-12-06):
- [S1] Miniclip help, "Welcome to 8 Ball Pool" — modes overview: https://support.miniclip.com/hc/en-us/articles/360020665798
- [S2] Miniclip help, 9 Ball mode: https://support.miniclip.com/hc/en-us/articles/360010436313
- [S3] Miniclip help, Settings guideline: https://support.miniclip.com/hc/en-us/articles/6630561650833
- [S4] Miniclip help, Basic controls: https://support.miniclip.com/hc/en-us/articles/35451942766865
- [S5] Miniclip help, Spins: https://support.miniclip.com/hc/en-us/articles/35451960569361
- [S6] Miniclip help, Pool Pass: https://support.miniclip.com/hc/en-us/articles/360036840073
- [S7] Miniclip help, Cue Collection Power / cue stats: https://support.miniclip.com/hc/en-us/articles/360011839377
- [S8] Wikipedia, 8 Ball Pool: https://en.wikipedia.org/wiki/8_Ball_Pool
- [S9] Miniclip help section index (clubs, leagues, piggy bank): https://support.miniclip.com/hc/en-us/sections/4404458935697

## Game modes

| Feature (reference) | Source | Juniper | Status | Evidence |
| --- | --- | --- | --- | --- |
| 1-on-1 8-ball online | S1 | Private rooms, quick match, authoritative Go server | done | `scripts/quickmatch-proof.sh` PASS (2026-12-06), `go test -race ./room` |
| 9-ball (lowest ball first, 9 wins) | S1, S2 | Offline (vs computer, two players) and authoritative online incl. quick match | done | `tests/nine_vectors.json` 22 cases; `room/nine_test.go`; PROOF_GAME=9 quickmatch-proof PASS |
| 9-ball called pocket | S2 | Not modelled (house rule: no call) | missing (deliberate) | `server/game/nine.go` header |
| No Guidelines tables | S1, S8 | Settings → Aim guide Off (per player, not per table) | partial | `menu_test.gd` guide cycle |
| Tournaments | S1 | 3-round knockout vs computer, free entry, coin prize | partial (offline only) | `menu_test.gd`, `profile_test.gd` |
| Lucky Shot / mini-games (spin wheel, scratch cards) | S1, S8 | Not built | out (chance-based prize mechanics; not wanted in a no-gambling game) | — |
| Practice / offline | S3 ("offline mode") | Practice mode, two players on one device, vs computer 4 levels | done | `cpu_test.gd`, `match_test.gd` |
| Play with friends / challenges | S3 | Private room codes only; no friend list | partial | `online_flow_test.gd` |
| 10-ball / short rack (special tiers) | app-store listing | Not built | missing | — |

## Shot controls

| Feature (reference) | Source | Juniper | Status | Evidence |
| --- | --- | --- | --- | --- |
| Drag to aim | S4 | Drag on the cloth aims from the cue ball | done | `client/Table.gd` adjust("aim") |
| Aiming wheel / fine tune | S3, S4 | ‹ › fine-aim buttons (tap and hold), arrow keys | partial (buttons, not a wheel) | `spin_test.gd`, manual |
| Cue sensitivity slow/normal/fast | S3 | Aim sensitivity setting (this cycle) | done | `menu_test.gd` sensitivity checks |
| Pull-back power bar | S4 | Horizontal power slider, warming colour | partial (no pull-back gesture, no left/right/vertical placement) | `fx_test.gd` |
| Tap to shoot / power bar location & orientation | S3 | Not built | missing | — |
| Spin by placing a dot on the cue-ball icon | S5 | Spin pad: side spin x, top/back y | done | `spin_test.gd`, native fixtures |
| Spin effect scales with power | S5 | Engine: spin velocity scales with strike speed | done | `tests/physics.cpp` draw/follow table |
| Spin effect scales with cue stats | S5, S7 | No cue stats; cues are cosmetic | out (stat-selling cues are pay-to-win) | `profile.gd` CUES are colours only |
| Aim guide incl. object-ball path | S8 (guide), app-store copy | Ghost ball, object path, cue tangent, one cushion bounce; Full/Short/Off | done | `aimguide_test.gd` |
| Ball in hand drag | general | Tap then drag to slide | done | `Table.gd` "replace" |
| Shot timer | S2, S7 ("Time" stat) | 30 s offline venue clock, 45 s online server clock, timeout = ball in hand | done | `room/clock_test.go`, `menu_test.gd` |

## Progression, economy and social

| Feature (reference) | Source | Juniper | Status | Evidence |
| --- | --- | --- | --- | --- |
| XP and levels | S8 | XP, levels, rank titles | done | `profile_test.gd` |
| Coins with table entry fees | S1, S2 ("how betting works") | Free entry, virtual prize only, no fee | out (fees on a win/lose table are wagering) | every coin screen says "virtual, no cash value" |
| Cue shop (cosmetic) | S7 | Cue and cloth cosmetics bought with earned coins | done | `profile_test.gd` |
| Cue stats Force/Aim/Spin/Time, Collection Power | S7 | Not built | out (pay-to-win) | — |
| Daily rewards | S1 ("free rewards") | 7-day ladder | done | `profile_test.gd` |
| Daily missions | S1, S6 | Three a day, virtual rewards | done | `profile_test.gd` missions checks |
| Season pass (free + premium lanes) | S6 | Not built | missing (a free lane is acceptable; premium needs approval) | backlog B6 |
| Leagues / weekly leaderboards | S9, S8 | Global and regional Elo leaderboards with a client screen (no weekly leagues) | partial | account-proof |
| Clubs, chat, gifts | S9 | Not built | missing | backlog B8 |
| Quick chat phrases in match | S3 | Six fixed phrases, server rate limit, mute setting | done | `room/chat_test.go`, `chat_test.gd`, PROOF_CHAT=1 |
| Friends, online status, challenge permissions | S3 | Friend codes, requests, presence, invitations to private 8/9-ball rooms (no permission settings) | done | friends API test, account-proof |
| Accounts (guest + linked login) | S3 | Device-secret accounts with client UI, logout revocation (no third-party login) | done | account-proof |
| Ads, targeted-ads consent | S3 | Test provider only (debug, off by default, personalisation off) | test mode | monetize_test.gd |
| Piggy bank, surprise boxes, random items | S9, app-store | Not built | out (random paid items) | — |

## Settings (reference list S3 vs Juniper)

Language ✔, sound ✔ (plus volume), vibration ✔, guideline toggle ✔ (Full/Short/Off, all modes), cue sensitivity ✔
(this cycle), tutorial replay ✔ (Settings → Replay tutorial), power bar location /
orientation / type ✗, tap to aim ✗, tap to shoot ✗, aiming wheel ✗, chat on/off ✔ (no chat order setting), friend permissions ✗
(no friends), reduced motion ✔ (Juniper only).

## Rules differences recorded on purpose

- 8-ball: Juniper's casual house rules (README) — 8 on the break is respotted, groups open through the break.
- 9-ball: no called pocket, no push out, no three-foul loss; the 9 on a legal break wins.
