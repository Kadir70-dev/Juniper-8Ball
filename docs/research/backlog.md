# Prioritised parity backlog (G3 → G4–G7)

Ordered by player value per unit of risk. "Blocked by" names what is needed before the item can be finished honestly.

| ID | Item | Why | Size | Blocked by |
| --- | --- | --- | --- | --- |
| B1 | **done 2026-12-06** — 9-ball online: proto field for game type, room uses `game.ResolveNine`, 9-ball rack on the server | Rules already shared and tested both sides | M | — |
| B2 | Power bar placement (left/right) and pull-back gesture | Reference control; left-handed players | M | phone feel test |
| B3 | Aiming wheel for sub-degree aim | Reference control | S–M | phone feel test |
| B4 | **done** — "Replay tutorial" in settings | Reference setting | S | — |
| B5 | **done** — Daily missions (free, coin/XP rewards) | Retention; no money involved | M | — |
| B6 | Free season track (no premium lane) | Retention | M | premium lane needs approval (spending) |
| B7 | **done** — Quick chat phrases in online matches (fixed phrase list, mute option) | Reference social feature, low moderation risk | M | — |
| B8 | Friends list + challenge permissions | Reference social feature | L | account UI first |
| B9 | Client login + leaderboard screens over the existing `/auth`, `/me`, `/leaderboard` | Server done, client missing | M | — |
| B10 | Redis-backed quick-match queue for >1 server process | Scale | M | deployment decision |
| B11 | Server-side replay verification of reported shots (anti-cheat) | Integrity | M | — |
| B12 | Physics calibration against measured reference video (physics-measurements.md P1–P8) | Feel | M | owner's phone recording |
| B13 | Ball-ball friction (throw, spin transfer) — sim v11 | Realism | L | B12 data |
| B14 | iOS export preset and readiness report | Platform | M | Apple tooling, approval |
| B15 | Sandbox ads / cosmetic purchases (test mode only) | G6 | M | approval |
| B16 | Configure apktool for REA so manifest/credential checks run | Release audit | S | — |
| B17 | Real-device run of the APK (install, rack, online, haptics, frame rate) | Every Android claim is unverified until then | S | a phone |
