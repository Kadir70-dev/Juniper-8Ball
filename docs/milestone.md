# Offline milestone — simulation v1
The Linux x86-64 game launches directly into a rack. Godot drives C++ at 120 ticks/second with four fixed substeps. The native library tracks impulses, cushion rebounds, side-spin effects, friction, pocket capture and shot events. The UI includes side spin, fine aim, power, sound, rematch and call-pocket selection. One computer difficulty evaluates ghost-ball geometry and obstructed paths. Two human players can share one device.

## Executed checks
- Built the shared library with g++ C++20, optimization and warnings-as-errors. Native regression cases covered opening collision, rail rebound, scratch, respot placement, side spin, settling and invalid inputs.
- AddressSanitizer and UndefinedBehaviorSanitizer passed with leak scanning disabled. The sandbox prevented LeakSanitizer's process inspection.
- Two identical native replays on this Linux build had zero summed absolute difference in coordinates and pocket states.
- Nine Godot rules fixtures passed. A full automated match used the game's normal shot and adjudication methods with an accelerated clock. Player 2 sank the called 8 on shot 25. match.tsv is the full trace. opening.png, break.png and result.png were captured from the running Godot scene with software OpenGL.
- Art is drawn from original geometry. Impact sound is synthesized. Godot runtime and interface header are included with notices in GODOT-NOTICES.txt. Godot license: https://godotengine.org/license/
- Reference product for short turn-based matches: https://play.google.com/store/apps/details?id=com.miniclip.eightballpool . This build opens directly onto an offline table.

## Remaining work
The initial physics uses bounded substeps and circular pocket captures. Analytic time-of-impact, shaped jaws, full sliding/rolling angular physics and device replay comparisons remain open. Single local runtime instance; one CPU level; English UI. Mobile builds, physical-device input/performance, AI difficulty tiers, localization/RTL, and store verification remain pending. Go authoritative online play with PostgreSQL and Redis, optional Kafka analytics, cosmetics, billing and ads belong to later milestones. No infrastructure has been deployed. No native mobile or production-capacity claims.

## Gate 1 slice A — fixtures and collision fixes (2026-11-29, simulation version 2)
Environment: Linux x86-64, g++ (system), Godot 4.7.2.stable.official.ed1daf0bf fetched from the official GitHub release (SHA-512 verified) into the gitignored runtime/ directory.

Baseline before changes: `bash scripts/check-offline.sh` passed (native regressions, rules fixtures 0 failures, rack finished in 23 shots in that run; the earlier recorded 25 was a different run).

Added tests/fixtures.h (called from tests/physics.cpp), covering:
- High speed: 120 full-power breaks (every 3 degrees, both spin signs) stay on the cloth and settle; a fast ball against a ball and a rail at 1,400, 6,000, 30,000 and 200,000 px/s; kinetic energy does not grow in a head-on hit.
- Pocket jaws: side-pocket mouth is mirror-symmetric, straight-in drops, 30 px off does not; capture edge spread across three speeds and 12 step phases; rail-hugging, diagonal and 60 px-off-rail balls for all four corners.
- Simultaneous contact: cue into a touching pair (both id orders) is symmetric about the axis; x/y momentum after the contact; a three-ball cradle; no overlaps after full-power breaks; break replay is bit-identical.

Failures the fixtures exposed on the old engine (first run, 10 failing checks, 3 of them my own fixture mistakes that I corrected: cradle shot ran into the far rail, and the corner sign convention was inverted):
- Contacts were resolved pair by pair, so a squarely struck touching pair was order dependent: cue ended at y=305.8 and the pair at x=315.7 versus 777.9.
- Pocket capture was tested at the post-move position, so the side-pocket edge moved 1.25 px with speed and substep phase (17.25..18.50).
- A 30,000 px/s ball passed through an object ball. The legal maximum is 1,400 px/s, but replay and server data could exceed it.

Fixes in physics/pool.cpp:
- Micro-steps bounded to half a radius of travel, which is exactly one step at legal speeds.
- Pocket capture tests the swept path up to the cushion line.
- Ball-ball contacts are gathered and solved together (projected Jacobi, 16 iterations, one relaxation weight per contact so momentum is conserved); a lone contact still gives restitution 0.95.
- Added pool_set_ball, pool_remove, pool_version (now 2) and velocity fields 7/8 to pool_read.

Verification after the fixes:
- `bash scripts/check-offline.sh`, run three times: native fixtures pass, "Rule fixture failures: 0", "Rack completed from break in 19 shots. Player 2 wins the rack." each time.
- ASan+UBSan build (leak scan off): passes.
- Replay digest `ddb485b0aa9ad7c7` (script of three shots, bit-exact over all ball x/y/pocket) is identical at -O0, -O1 with sanitizers, and -O2. Same-build summed delta 0.0.
- Known tie rule: when the cue touches two object balls on the same frame, first contact is the lowest ball number; the rules layer has not been changed to treat such ties.

Blocked or not yet verified:
- ARM64 replay: no aarch64 compiler, qemu or ARM device here. .github/workflows/native.yml now also runs on ubuntu-24.04-arm and writes the REPLAY line to the job summary. It has not run, because nothing has been pushed. Compare its digest to ddb485b0aa9ad7c7.
- Open physics items: analytic time of impact, shaped jaw geometry (jaws are still a circular capture region), rolling/sliding angular model, more rules edge cases.
- Gate 1 is therefore not complete.

Next action: add rolling/sliding and shaped-jaw behavior behind new fixtures (bump the simulation version), then add rules edge-case fixtures to client/rules_test.gd; then start gate 2 with the parts that need no device (language files, RTL layout, CPU levels, Android export configuration).

## Claude workflow handoff
Verified `scripts/check-offline.sh` on Linux x86-64 with Godot 4.7.2: native tests, rules fixtures and a full rack pass; simulation version 2.
