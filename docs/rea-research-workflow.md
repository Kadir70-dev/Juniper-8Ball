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
