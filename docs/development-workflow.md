# Juniper development workflow

Open Claude Code at the repo root and enter `/ship-game`. For a bounded session, add a stopping point such as `/ship-game stop after the offline physics gate`. A plain-language request to follow this document also works. The workflow runs during the Claude session. GitHub Actions separately checks native physics on pushes and pull requests.

## Start and resume
Read the tracker and inspect the code on the working branch. Match completed claims to tests or artifacts. Use the existing playable table as the baseline. On Linux x86-64, install Godot 4.7.2 and g++, or supply the binary path in GODOT_BIN. Run:

    bash scripts/check-offline.sh

The script builds from source in a temporary directory, runs native regressions, then exercises Godot rules and a full match. It returns a failure on compiler errors, Godot errors, missing success markers or timeouts. For interaction changes also launch bash play.sh and exercise the changed flow. Record toolchain, platform and exact output. A headless match does not establish touch feel or frame rate.

## Ordered delivery gates

| Gate | Implementation and acceptance evidence |
| --- | --- |
| 1. Offline physics and rules | Preserve the existing full-rack test. First add reproducible near-jaw, high-speed and simultaneous-contact fixtures. Improve collision handling, rolling/sliding and spin against them. Record same-build and ARM64/Linux replay divergence, rules edge cases and simulation version. |
| 2. Mobile offline game | Add Android/iOS build configurations for the native extension. Deliver practice, four clearly labeled CPU levels, pass-and-play, fine touch aim, power, spin and ball placement. Test onboarding, result and rematch. Verify English, Hindi, Urdu, Bengali and Arabic including RTL. Capture actual device footage, frame time, memory and input results. Produce a debug APK and iOS project when toolchains permit. |
| 3. Online 1v1 | Build a Go authoritative server using the shared C++ engine, versioned Protobuf over binary WebSocket, PostgreSQL match history and Redis presence/matchmaking. Exercise two independent clients through queue/private room, shot validation, disconnect, reconnect, timeout, final result and rematch. Test duplicate or stale inputs, unauthorized turns, replay recovery and Redis failure. Ship a local Compose environment with reproducible commands. |
| 4. Progression and operations | Add profiles, friends, rankings, achievements and cosmetic-only inventory with idempotent reward and purchase ledgers. Keep optional Kafka outbox consumers off the shot path. Test retries, duplicate delivery and consumer downtime. Add observability and a Next.js admin dashboard backed by real events. Integrate test ads, sandbox purchases, restore/refund, consent, account export and deletion. Record verified platform policy links and dates. |
| 5. Release candidate | Run Go race/integration tests, cross-architecture replays, reconnect tests, Android/iOS device runs and 100/500/1,000-user load tests. Compare observed performance to the PDF targets (60 FPS, 30 FPS fallback, under 20 ms server shot validation excluding simulation/network). Build Android APK/AAB and iOS project. Signing requires the appropriate owner credentials and macOS/Xcode. Produce store screenshots, icon, licenses, privacy draft, reproducible builds and an editable 12-month DAU/revenue/cost model with explicit assumptions. |

## Evidence and release decisions
For each slice, append the change, branch or commit, verification command, observed result, artifact path and next action to docs/milestone.md. Mark a gate complete only when its acceptance evidence is available. If a device, SDK or service is unavailable, record the exact missing check, then complete independent local work. Preserve original artwork and offline functionality. Never put credentials or production player data into commits.

The final handoff lists runnable artifacts, supported platforms, failed or pending checks and commands to reproduce the results. Ask the owner before spending money, publishing to stores, pushing without prior authorization, or deploying to the existing VPS.
