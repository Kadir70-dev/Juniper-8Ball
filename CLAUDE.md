# Project conventions
Keep core physics in physics/pool.cpp. The C ABI represents one simulated table per Pool. Godot owns presentation and offline house rules. New clients and any future authoritative server should share the same physics implementation. Increment the simulation version when replay-affecting behavior changes. Run the native tests, Godot rules fixtures and full-rack test before packaging.
Keep offline play independent of network availability. No cash play, wagering or transferable rewards. Obtain approval before public publishing, production deployment or paid services.

## Claude Code workflow
Run /ship-game from this checkout to continue the project. The execution contract and acceptance gates live in docs/development-workflow.md. Record progress in docs/milestone.md. Run bash scripts/check-offline.sh before and after gameplay changes. Push changes only when the owner authorizes the destination. Store submissions, production deployment and spending require separate approval.

## Milestone log (update after every completed milestone)
- 2026-12-05 M1 release verification: PR #12 (feature/miniclip-parity) CI green (Go server, native physics, x86 and ARM); debug APK built by CI (run 47550956384, 30,307,104 bytes, sha256 b0e068f5…0047, debug-signed); quick match proven with two real Godot windows (scripts/quickmatch-proof.sh, PASS, 15 shots, digests match); reconnect proven by scripts/online-ui-proof.sh. Replay digest 9385aa2e0f1c1817 unchanged. Coin entry fees removed; venues and tournament are free, prizes are virtual coins, non-transferable, non-redeemable. Resign, rematch, shot clock and tournament are covered by Go and GDScript tests, not yet by real-window proofs.
