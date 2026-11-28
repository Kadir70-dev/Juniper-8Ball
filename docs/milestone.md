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

## Claude workflow handoff
Verified the new offline check on Linux x86-64 with Godot 4.7.2. Native tests passed, replay delta was 0.0, rules fixture failures were 0, and Player 2 won the automated rack in 25 shots. Next action: implement the high-speed, near-jaw and simultaneous-contact fixtures in gate 1 of docs/development-workflow.md.
