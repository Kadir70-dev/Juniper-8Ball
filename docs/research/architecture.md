# Architecture map (G3)

```
                 ┌───────────────────────── client/ (Godot 4.7.2, GDScript) ─────────────────────────┐
 touch / mouse → │ Table.gd  (table, HUD, input, offline 8-ball rules, 9-ball glue, CPU, shot clock)  │
                 │   ├─ nine.gd        9-ball rules (port of server/game/nine.go)                     │
                 │   ├─ aimguide.gd    aim line geometry (presentation only)                          │
                 │   ├─ menu.gd / profile.gd   home, venues, shop, settings, XP, coins (virtual)      │
                 │   ├─ sfx.gd / fx.gd sound + feedback (no effect on physics or rules)               │
                 │   └─ online_ui.gd / online.gd / pb.gd   WebSocket + protobuf client                │
                 └───────────────┬────────────────────────────────────────────────┬─────────────────┘
                                 │ Engine.get_meta("pool_native") callable           │ ws(s)://…/ws, /queue
                 ┌───────────────▼─────────────┐                    ┌──────────────▼──────────────────────┐
                 │ physics/adapter.cpp (GDExt)  │                    │ server/ (Go)                        │
                 │ physics/pool.cpp  C ABI      │◄── cgo, same file ─┤ engine/  cgo wrapper of pool.cpp    │
                 │ deterministic, sim v10       │                    │ game/    8-ball + 9-ball rules      │
                 └──────────────────────────────┘                    │ room/    rooms, clock, quick match  │
                                                                     │ api/     /auth /me /leaderboard     │
                                                                     │ account/ ids, tokens, ledger, Elo   │
                                                                     │          → PostgreSQL (migrations)  │
                                                                     └─────────────────────────────────────┘
```

- **One physics implementation** (`physics/pool.cpp`) is compiled into the Godot extension (desktop g++, Android NDK
  or the new Zig route) and into the Go server through cgo. `-ffp-contract=off` everywhere; replay digest
  `9385aa2e0f1c1817` (sim v10) checked by native tests, the extension and CI on x86-64 and ARM64.
- **Rules exist twice** (Go for online authority, GDScript for offline), pinned together by shared vectors:
  `tests/rules_vectors.json` (8-ball, 42 cases) and `tests/nine_vectors.json` (9-ball, 22 cases, new).
- **Engine C ABI ops used by the client** (adapter op codes): 0 rack, 1 step, 2 strike, 3 read, 4 place,
  5 respot 8, 6 set ball, 7 remove ball, 8–10 replay, 11 CPU shot power. 9-ball racks with ops 6/7 only.
- **Wire protocol**: protobuf over binary WebSocket (and JSON lines over TCP for the headless regression);
  golden vectors in `tests/proto_vectors.json`.

## REA audit of Juniper's own binaries (2026-12-06)

Tool: REA `rea-agents@7.0.0` (upstream commit 134873789e1b, MIT), provider Ghidra 12.2 (Apache-2.0,
`ghidra_12.2_PUBLIC_20261016.zip`, sha256 2c2cd776…be67) on OpenJDK 26. Targets: Juniper only.

| Target | REA command | Result | Evidence |
| --- | --- | --- | --- |
| desktop `libpool.so` (x86-64, g++ -O2) | `rea analyze` | ELF inventory via Ghidra: `.text` 11,462 bytes, image base 0x100000, exported entry `pool_init`; analysis complete | `docs/research/rea/libpool-analyze.json` |
| desktop `libpool.so` | `rea audit-release-exposure` | no debug companions, no extractable payload | `docs/research/rea/libpool-exposure.json` |
| `juniper-debug.apk` (this cycle) | `rea audit-release-exposure` | no debug companions, no extractable payload; manifest and credential scans **not assessed** (apktool not configured, 169 members skipped) | `docs/research/rea/apk-exposure.json` |

Cross-check without REA: `readelf` on the Android `libpool.so` shows NEEDED = libc.so, libm.so only; imports
abort, fmod, free, malloc; exports `pool_init`; tag `JUNIPER_SIM_VERSION=10`.

No third-party binary was analysed. Miniclip research used public documentation only (feature-matrix.md).

## Gap summary (implemented / partial / missing / unverified)

- Implemented: deterministic physics with spin, 8-ball rules, 9-ball (offline), CPU 4 levels, aim guide, venues,
  XP, daily ladder, cosmetics shop, shot clocks, online rooms, quick match, resign/rematch/reconnect, accounts,
  Elo, leaderboard API, ledger, TLS flags.
- Partial: 9-ball online, tournaments (offline only), friends (room codes only), leaderboard (no client screen),
  login (no client UI), controls (no pull-back power, no aiming wheel).
- Missing: missions, free season track, quick chat, clubs, Redis matchmaking, anti-cheat replay verification,
  sandbox ads, iOS project.
- Unverified on a device: every Android build so far, haptics, touch feel, frame rate.
