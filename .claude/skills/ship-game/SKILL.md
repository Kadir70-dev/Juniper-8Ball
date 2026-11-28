---
name: ship-game
description: Implement and verify the next Juniper 8-ball milestone, then continue through release preparation.
disable-model-invocation: true
---

Read CLAUDE.md, docs/development-workflow.md and docs/milestone.md. Start at the first incomplete acceptance gate. Execute the workflow in this checkout. When the user specifies a milestone or stopping point, respect it. Otherwise continue through the ordered gates while work is actionable.

Start by inspecting git status, recent commits, available toolchains and the current implementation. Run bash scripts/check-offline.sh to establish the baseline. Implement the smallest playable or testable slice that advances the active gate. Exercise the normal player or server entry point, add regression coverage for new behavior, then update the milestone record with commands, outcomes and remaining gaps. Commit coherent changes locally. Continue from the resulting state. Preserve user edits. If interrupted, leave the exact next action in the tracker.

Report implemented changes, evidence, failing or untested gates, and any external action that genuinely requires the owner. Respect the owner approvals in CLAUDE.md.
