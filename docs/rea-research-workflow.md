# REA-assisted competitive research

Upstream: https://github.com/morluto/rea
Setup guide: https://rea.tools

## Setup gate
Review upstream license, disclaimer, dependencies and setup scripts. Select and record a reviewed version. From a trusted directory outside the checkout, use the upstream documented `npx rea-agents setup` flow with the reviewed package version pinned; select Claude Code, review the plan, approve only necessary local permissions, restart and verify MCP readiness. Do not commit secrets or machine-specific configuration. Do not install paid tools without approval.

## Scope
Use REA for Juniper's own binaries, local test builds and other explicitly authorized targets. For Miniclip 8 Ball Pool, use lawful ordinary gameplay observation and public documentation; inspect binaries only with appropriate authorization and applicable terms. No bypass of protections, private endpoints, credentials, cheating, automated live play, copied proprietary code or assets. Do not upload third-party binaries or personal data.

## Next workflow
1. Pull main, read CLAUDE.md and docs/development-workflow.md, inventory current features and run baseline tests.
2. Build a feature matrix from public documentation and ordinary gameplay: aiming, power, spin, cushions, collision and pocket behavior; menus, tutorial, match flow, progression, cosmetics, tournaments, matchmaking, friends, reconnect, timers, accessibility, sound and animation.
3. Record version, source, observation method, reproducible inputs, measured outputs, uncertainty and gaps. Distinguish observations from hypotheses. Use REA on Juniper to locate corresponding implementation and verify evidence.
4. Translate findings into independent behavioral specifications and acceptance fixtures; implement original C++ physics, Godot UI and Go backend. Preserve deterministic replay; version simulation changes. Keep virtual coins nontransferable and nonredeemable, free entry, no wagering.
5. Run offline fixtures, native cross-architecture tests, Go race tests, real two-client proofs and mobile tests. Record evidence and remaining blockers in docs/milestone.md. Produce a prioritized parity backlog, not unsupported claims of exact equivalence.
6. Follow existing approval gates for pushes, deployment, publishing and spending. Do not disrupt ongoing development or add REA as a runtime game dependency.

## Execution gates and deliverables
- G0: inspect current main and open PRs; reconcile existing work without overwriting it. Review upstream REA README and license at the selected revision; use only verified setup commands. Record version, tools, permissions and smoke-test evidence.
- G1: inventory all observable Miniclip screens, modes, settings, progression and match flows by ordinary gameplay and public sources. Record screenshots or measurements only where permitted; keep third-party material out of distributable assets.
- G2: measure repeatable shot scenarios (straight, cut, draw, follow, bank, break, pocket jaws). Record input conditions, uncertainty and observed outcomes; compare with Juniper fixtures. Do not infer exact proprietary constants from limited observations.
- G3: audit Juniper own C++/Godot/Go binaries and code using REA where helpful. Produce architecture map and prioritized gap matrix (implemented, partial, missing, unverified).
- G4: implement independent physics, controls, UI, accessibility, sound, cosmetics, progression and modes. Use original assets and free-entry virtual rewards. Version replay-affecting changes.
- G5: complete authenticated multiplayer, PostgreSQL, Redis, reconnect, friends, leaderboard, anti-cheat and TLS. Introduce Kafka only with justified event consumers. No interaction with private third-party servers.
- G6: add sandbox ads and cosmetic purchases, privacy controls and store readiness; no spending or publishing without approval.
- G7: run native x86/ARM fixtures, offline tests, Go race/integration tests, real-client proofs, load tests and Android device checks; produce APK/AAB and iOS readiness report. Never mark device tests passed without device evidence.
- G8: document changes, evidence, unresolved risks, rollback and release checklist. Push only to authorized destinations; merge/deploy/publish only under applicable approval gates.

Write research outputs under docs/research/ (feature-matrix.md, physics-measurements.md, ux-audit.md, architecture.md, backlog.md, verification.md). Maintain a gate tracker with status, evidence, commit, blocker and next action. Continue unblocked tasks without waiting at every gate; stop for missing authorization, credentials, unsafe operations or irreversible changes.

## Progress log (cycle 3)
- 2026-12-06 cycle 3 · Server-authoritative replay verification (anti-cheat): game.Verify rebuilds every finished rack from its inputs (shots and shot-clock timeouts) on a fresh engine and must reproduce each ruling and digest; room.report rates nothing that fails (event verify_failed). TestVerifyAcceptsAnHonestRackAndCatchesTampering: honest 8-ball (85 steps) and 9-ball (53) pass; tampered power, digest, winner, seat, timeout and game type all rejected; rated rack with Postgres still passes.
- 2026-12-06 cycle 3 · Account registration, login, profile UI; global and regional leaderboards: client/account.gd (device-held id+secret, tokens, auto re-login, /me, /leaderboard global and by region), Profile → Account and Leaderboard screens, online WS sends the account token. scripts/account-proof.sh (juniperd + PostgreSQL + headless Godot): 13/13 PASS incl. empty-name refusal, credential reload, forged-token recovery, WS refusing no/forged token and accepting the real one.
- 2026-12-06 cycle 3 · Friends, invitations, private matches; Redis for matchmaking, sessions and presence: Server: friend codes (first 10 chars of the player id), directional friends table from 001 + invites (002), /friends /friends/add /friends/remove /invite /invites /auth/logout; kv package (memory or Redis via a dependency-free RESP client) for presence (60 s), revoked sessions and the quick-match queue (atomic Lua take-or-wait). Evidence: kv tests memory+Redis incl. 40-way concurrent pairing (a real race found and fixed), TestFriendsInvitesPresenceAndLogout memory+Redis (invite before friendship 403, private 9-ball room starts, revoked token refused by API and /ws), scripts/redis-proof.sh (two juniperd processes pair through one Redis), account-proof 22/22 incl. friends from the Godot client. Client: Friends screen (code, add, accept, invite 8/9-ball, incoming invitations with Join).
- 2026-12-06 cycle 3 · Security fuzzing and load testing: FuzzUnmarshalPB (seeded with the golden vectors) found that two bodies in one envelope merged (stale fields carried into a later message type); fixed so a later known body replaces the earlier one and an unknown future body is ignored, in Go and in pb.gd; then 60-90 s runs (6.7M execs) clean; corpus input kept as a regression case. cmd/jload: 50 rooms 870 shots/s p50 53 ms; 100 rooms (200 WS clients) 877 shots/s p50 113 ms p95 196 ms; 50 9-ball rooms 1259 shots/s; every rack finished with both clients agreeing, 0 errors, server RSS 42 MB (client and server on one machine).
