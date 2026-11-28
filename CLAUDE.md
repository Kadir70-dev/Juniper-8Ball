# Project conventions
Keep core physics in physics/pool.cpp. The C ABI represents one simulated table per Pool. Godot owns presentation and offline house rules. New clients and any future authoritative server should share the same physics implementation. Increment the simulation version when replay-affecting behavior changes. Run the native tests, Godot rules fixtures and full-rack test before packaging.
Keep offline play independent of network availability. No cash play, wagering or transferable rewards. Obtain approval before public publishing, production deployment or paid services.

## Claude Code workflow
Run /ship-game from this checkout to continue the project. The execution contract and acceptance gates live in docs/development-workflow.md. Record progress in docs/milestone.md. Run bash scripts/check-offline.sh before and after gameplay changes. Push changes only when the owner authorizes the destination. Store submissions, production deployment and spending require separate approval.
