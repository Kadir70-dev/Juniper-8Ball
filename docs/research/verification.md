# Verification and gate tracker (G7/G8) — cycles 1 and 2 of 2026-12-06

Environment: Anthropic cloud workspace, Linux x86-64, Godot 4.7.2 (sha512-checked), g++ 13, Go 1.27.4 (conda-forge;
go.mod asks for 1.26.0), PostgreSQL 16 (local), Xvfb, Zig 0.17.1 (PyPI ziglang), qemu-aarch64-static 8.2.2,
apksigner 0.9 / aapt / adb (Ubuntu packages). Branch `claude/rea-g0-g8` (local; see blockers).

## Test evidence (commands run, actual output)

| Check | Command | Result |
| --- | --- | --- |
| Native physics (ASan/UBSan, as CI) | `g++ … -fsanitize=address,undefined physics/pool.cpp tests/physics.cpp` | all fixtures pass; `REPLAY sim_version=10 digest=9385aa2e0f1c1817` |
| Offline gate | `GODOT_BIN=… bash scripts/check-offline.sh` | exit 0; every fixture "failures: 0"; 8-ball rack 17 shots (twice, deterministic after the match_test fix); 9-ball rack 14 shots; extension digest == native |
| 9-ball shared rulings | Go `TestNineBallVectors` + `client/nine_test.gd` | 22/22 both sides, also through `Table.resolve_shot` |
| Go server | `bash scripts/check-server.sh` (gofmt, vet, `go test -race ./...`, two-process TCP + WS racks) | exit 0; 15-shot racks, traces identical, tcp == ws |
| Go + PostgreSQL | `JUNIPER_TEST_PG=… go test -race ./account ./api ./room` | all pass incl. `TestRatedRackThroughTheWholeStack`, `TestConcurrentResultsDoNotDeadlock` |
| Two real Godot windows, quick match | `bash scripts/quickmatch-proof.sh` (Xvfb) | RESULT PASS: 15 shots accepted once, both digests match server, no desync |
| Online UI + reconnect | `bash scripts/online-ui-proof.sh` (Xvfb) | RESULT PASS: interrupted shot applied exactly once, rejoin with saved token |
| arm64 determinism | `bash scripts/check-android-zig.sh` | arm64 (qemu) trace == x86-64 trace, 2095 ticks, digest 9385aa2e0f1c1817 |
| Export pack | `bash scripts/check-export-pack.sh` | pass (pack 2,232,572 bytes) |
| Android APK | `scripts/build-android-zig.sh` + Godot `--export-debug "Android debug"` | `apksigner verify`: v2 + v3 true; package com.kadir70dev.juniper8ball, minSdk 24, targetSdk 36; arm64 libpool (tag JUNIPER_SIM_VERSION=10); INTERNET; all scripts incl. nine.gdc; 26 WAVs; lobby, 9-ball and aim-sensitivity strings present |
| Screens | `client/nine_proof.gd` under Xvfb | docs/research/shots/*.png reviewed |

APK artifact: `build/juniper-debug.apk`, 30,049,322 bytes, sha256
`45d4ddfd63abbe7ab0267c0ed143c917e3ecdd19f7f0a1778abded4b70f52502`, built from commit 7c0e145, debug-signed with a
throwaway keystore (not for distribution). Not committed (gitignored); delivered with the session report.

**Not verified:** the APK has not been installed on a phone or emulator (no device; Google emulator images are
unreachable from this workspace). Touch feel, frame rate, haptics and audio balance on a device remain unverified.
The Zig-built library has the same engine object as the qemu-tested one, but Android's loader accepting it is shown
only by ELF inspection, not by a run.

## Cycle 2 evidence (final code, commit 78445b1)

| Check | Result |
| --- | --- |
| Native physics, ASan/UBSan | pass, digest 9385aa2e0f1c1817 |
| `scripts/check-offline.sh` | exit 0; protobuf 23 decoded / 7 encoded; chat, missions, 9-ball fixtures 0 failures; 8-ball rack 17 shots; 9-ball rack 26 shots |
| `scripts/check-server.sh` | exit 0 |
| `go test -race ./...` with PostgreSQL 16 | all packages ok (an earlier run failed only because the local database had stopped: connection refused; restarted and re-run) |
| `quickmatch-proof.sh` (8-ball) | RESULT PASS, 15 shots |
| `PROOF_GAME=9 PROOF_CHAT=1 quickmatch-proof.sh` | RESULT PASS, 14 shots, balls 1–9 potted in order, chat phrase received by both windows |
| `online-ui-proof.sh` | RESULT PASS (11 checks) |
| `scripts/check-android-zig.sh` / `QEMU=1 scripts/measure-physics.sh` | arm64 trace and measurement CSV identical to x86-64 |
| APK | `juniper-debug.apk` 30,069,802 bytes, sha256 `d152f4cda87be127026418ed49765202b2f0b34ceb3fa71d198f8bfe189ea840`, v2+v3 verified, all scripts, 26 WAVs, INTERNET, sim tag 10 |

Gate changes: G4 adds online 9-ball, quick chat, missions, tutorial replay; G2 has a reproducible Juniper harness but
still no reference measurements; G7 multiplayer evidence now includes online 9-ball and chat; G8 push still blocked.

## Cycle 3 evidence (production features; branch tip after b9236c4/fcf184c)

| Check | Result |
| --- | --- |
| Native physics, ASan/UBSan | pass, digest 9385aa2e0f1c1817 (sim v10, unchanged all cycle) |
| `scripts/check-offline.sh` | exit 0, twice in a row (after fixing an unseeded fx_test that had failed on a short rack) |
| `scripts/check-server.sh` | exit 0 |
| `go test -race ./...` with PostgreSQL 16 and Redis 7 | account, api, engine, game, kv, proto, room all ok |
| Replay verification (anti-cheat) | honest 8-ball (85 steps) and 9-ball (53) racks verify; tampered power, digest, winner, seat, timeout, game type rejected; rated rack through the whole stack still rates |
| `scripts/account-proof.sh` (juniperd + Postgres + headless Godot client) | 22/22: register, reload, re-login, /me, leaderboards, WS token rules, friends by code, accept, presence, 9-ball invitation, logout revocation |
| `scripts/redis-proof.sh` | two juniperd processes pair quick match through one Redis (8 and 9-ball), lone player not paired |
| kv concurrency | 40 simultaneous quick-match requests pair exactly two by two on memory and Redis (a race found and fixed) |
| Fuzzing `FuzzUnmarshalPB` | found envelope-body merging; fixed in Go and Godot; 60–90 s runs clean (6.7M execs) |
| Load `cmd/jload` | 100 rooms / 200 clients: 877 shots/s, RTT p50 113 ms, p95 196 ms, 0 errors; 50 9-ball rooms 1259 shots/s |
| Real windows | quickmatch-proof 8-ball PASS; 9-ball + chat PASS; online-ui-proof PASS 2 of 3 runs — one run failed the "pending shot found on relaunch" timing check while the no-duplicate check passed (harness timing flake, recorded B18) |
| REA | juniperd audit: build paths from this workspace's scratch modfile (not repository builds); -trimpath added to check-server |
| iOS | Xcode project exported on Linux (exit 0); arm64 libpool needs macOS |
| APK | `juniper-debug.apk` 30,086,454 bytes, sha256 `eada1245c58dc60b6b94ca0d1cab352bd3cf433e29a3b12074ad6e4541d5f356`, v2+v3, all scripts, no tests packaged |
| Linux ZIP | `juniper-linux-x86_64-fcf184c.zip` (84.9 MB, sha256 e21e92e4…1d3c) from `package-lan-bundle.sh`; `lan-bundle-verify.sh` ran the launcher, server and desktop room creation, then stopped because this workspace has no private LAN address (needs a real network) |

## Gate tracker

| Gate | Status | Evidence | Commit | Blocker | Next action |
| --- | --- | --- | --- | --- | --- |
| G0 reconcile + REA | done locally | PR #13 merges cleanly (merge-tree), merged into branch; REA 7.0.0 pinned, registered for Claude Code, Ghidra 12.2 provider, `rea doctor` healthy | d14e061 | GitHub merge needs auth | merge PR #13 on GitHub |
| G1 public inventory | done | feature-matrix.md, sources S1–S9 | this commit | — | refresh when the reference ships a new season |
| G2 shot measurements | protocol only | physics-measurements.md | this commit | needs owner's phone recording of ordinary play | record P1–P8 |
| G3 Juniper audit | done | architecture.md, REA evidence in docs/research/rea/ | this commit | apktool for full APK audit (B16) | configure apktool |
| G4 implementation | partial | 9-ball offline (4eebe89), aim sensitivity (7c0e145) | 4eebe89, 7c0e145 | — | B1 online 9-ball, B4, B5 |
| G5 multiplayer backend | partial (unchanged this cycle) | Go race + Postgres + real-window proofs pass | — | Redis/deploy decisions | B9, B11 |
| G6 sandbox monetisation | not started | — | — | approval required | — |
| G7 test + package | done except device | table above; APK built and verified | bed673f | no device | B17 phone run |
| G8 docs + release | in progress | this file, CLAUDE.md, milestone.md | this commit | push/PR needs GitHub auth | push branch, open PR |

## Cycle 4 regression (2026-12-06, this laptop, Godot 4.7.2 pinned, Go 1.26 via toolchain download)

| Check | Result |
| --- | --- |
| scripts/check-offline.sh (incl. new bracket_test and tournament fixtures in menu_test) | exit 0, 0 FAIL lines, replay digest 9385aa2e0f1c1817 |
| scripts/check-server.sh (gofmt, vet, go test -race, TCP + WS racks) | exit 0 (run before the client change; server code untouched since) |
| go test -race ./... with real PostgreSQL 16 and Redis | all 7 packages ok, 0 skipped |
| scripts/quickmatch-proof.sh, redis-proof.sh, account-proof.sh | PASS, PASS, 0 failures |
| scripts/online-ui-proof.sh after the B18 driver fix | PASS 8 of 8 runs (flake was intermittent: not proof it is gone) |
| Not run here | x86/ARM64 replay under qemu (no qemu/zig on this laptop; CI covers ARM), APK/AAB build, device tests, REA/Ghidra |

## Rollback

Every change is additive and on one branch. 9-ball is reachable only from two new venue-screen buttons; reverting
4eebe89 removes it without touching 8-ball. The aim-sensitivity default ("normal") is the old speed. The Zig build
scripts are not used by CI. Physics, protocol and replay digest are unchanged, so no data migration or client/server
version bump is involved.

## Release checklist (for the owner)

1. Merge PR #13, then the PR from `claude/rea-g0-g8` once CI (native x86/ARM, Go server) is green.
2. Run the Android workflow (NDK route) on the merged branch and compare its APK contents with this one.
3. Install on a phone: break, a full 8-ball rack, a 9-ball rack, settings → aim sensitivity, online quick match
   between two phones, airplane-mode reconnect.
4. Native-speaker review of the Hindi, Urdu, Bengali and Arabic strings.
5. Store listing, release signing keys, production server and any paid service: separate approval.
