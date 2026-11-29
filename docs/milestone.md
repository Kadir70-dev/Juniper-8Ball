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

Superseded by slice B below: ARM64 replay was run in CI (see slice B) and the open physics items are re-listed there.

## Gate 1 slice B — cross-architecture replay, time of impact, sliding/rolling, rules (2026-11-29, simulation version 5)
Branch feature/gate-1-physics, pull request https://github.com/Kadir70-dev/Juniper-8Ball/pull/1 (open, not merged).

### x86-64 versus ARM64 replay (GitHub-hosted ubuntu-24.04 and ubuntu-24.04-arm; the runners' g++ version is not printed in the job logs, local g++ is 13.3.0)
Replay = three scripted shots, bit-exact digest over x/y/pocket of all balls, plus a per-tick trace (x, y, vx, vy of 16 balls, %.17g) uploaded as a CI artifact and compared offline with a small script.

| Run | Sim version | x86-64 digest | ARM64 digest | Result |
| --- | --- | --- | --- | --- |
| [46199614262](https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46199614262) | 2 | ddb485b0aa9ad7c7 (matches the expected digest for eb7e746) | 64762fc224797a80 | differ |
| [46199947904](https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46199947904) | 2 + -ffp-contract=off | ddb485b0aa9ad7c7 | 64762fc224797a80 | differ, flag had no effect |
| [46200207614](https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46200207614) | 3 | 10490739eb400ffe | 10490739eb400ffe | identical, 1,785 ticks, 0 divergent |
| [46200635783](https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46200635783) | 5 | edc1a6016cde2a45 | edc1a6016cde2a45 | identical, 1,539 ticks, 0 divergent |

Divergence analysis (version 2): the first differing value was at shot 0, tick 30 (the first rack impact), 7.1e-14; it grew to 3.9e-11 px / 2.2e-11 px/s in shot 0, 2.0e-9 / 1.9e-9 in shot 1 and 4.2e-8 px / 6.1e-8 px/s in shot 2. Same-architecture x86-64 CI and local traces were bit-identical. An x86 build with FMA contraction on diverged at the same tick, but forbidding contraction (-ffp-contract=off) did not fix ARM, so contraction was not the cause. The cause was libm: std::hypot (ball spacing, friction) and std::sin/cos (strike) are not bit-identical across libraries. Fix: the engine now uses only IEEE + - * / sqrt and fmod, has its own sin/cos (checked against libm to 1e-9 px/s over about 7,300 angles), and the build keeps -ffp-contract=off (CMake, check-offline.sh, CI). No tolerance was changed or added; replays are exact.
Local digests are identical at -O0, -O2, -O3 -march=native and -O1 with ASan+UBSan.

### Physics changes and fixtures (simulation version history)
- v3: libm-free arithmetic (above).
- v4: contact normal taken at the exact time of impact (positive root of |dp - dv tau| = 2R, tau capped at one micro-step). Measured with a cue ball hitting a stationary ball at offsets 2-18 px: cut-angle error was up to 0.8 deg at 400 px/s, 2.0 deg at 1,000 px/s and 4.5 deg at 1,400 px/s with discrete overlap; it is now below 0.001 deg at all of those. Fixture requires < 0.05 deg. Answer to the planned-work question: the high-speed micro-stepping fix prevents tunnelling but does not give correct contact angles; the time-of-impact normal does, for ball-ball contact.
- v5: sliding phase. A struck cue ball, and any ball after an impact, feels twice the rolling drag until its speed falls to 5/7 of the start, then rolls with the previous drag law. Fixture checks the transition speed within 3 percent of 5/7 for powers 0.3, 0.6, 1.0, rolling drag factor 1.0 afterwards, monotone speed, and that a struck ball starts in the sliding phase. The constant 2x is not calibrated against real cloth or device feel; the cradle fixture threshold moved from 440 to 420 px because balls now travel slightly less.
- Fixtures added: strike angles versus libm; cut angle; sliding to rolling; side spin antisymmetry, growth with spin and decay; rebound off the cushion beside the side pocket (restitution 0.85 within 0.06, sideways speed kept); capture reports the right pocket index and stops dead in all six pockets. Mutation checks (disable sliding, disable time-of-impact normal, disable spin throw) each fail the intended fixture or assertion.
- Rules: 21 new Godot checks in client/rules_test.gd for break (3/4 rails, no contact, pot, scratch, 8 on the break, 8 plus scratch), open table (8 first, group assignment, scratch pot, early 8), closed table (opponent ball only, mixed, scratch, no rail), called 8 (correct pocket, wrong first contact, early, missed) and group-cleared detection. Mutating the break rail count, the called pocket check and group assignment on the break each fails a fixture. No rule bug was found.

### Verification
`bash scripts/check-offline.sh` (Linux x86-64, Godot 4.7.2): native fixtures pass, "Rule fixture failures: 0", "Rack completed from break in 16 shots. Player 2 wins the rack." Shot counts for this rack: 25 recorded earlier, 23 baseline, 19 at v2 and v3 (CI-verified digests above), 16 at v5. The count is evidence the rack completes, not a target.

### Remaining gate 1 gaps (kept open)
- Jaws are still a circular capture region (swept, phase independent, mouth half-width 17.3 px) with no jaw-tip geometry or jaw rebound shape; rebound fixtures only cover the cushion beside the mouth.
- Ball-rail contact is a clamp, not analytic time of impact; at legal speed the position error is at most 2.9 px along the rail normal and the reflected speed is unaffected.
- No top/back spin or cloth slip beyond the 5/7 phase; sliding drag constant and cushion restitution are uncalibrated.
- Same-frame ties: first contact is the lowest ball number; the rules layer does not treat ties specially.
- Touch/feel and device frame time are not part of this gate.
Gate 1 stays open until the owner accepts the jaw and spin model; the locally testable work above is done and CI-verified.

Next action: start gate 2 device-free work on branch feature/gate-2-mobile-offline (based on feature/gate-1-physics): five-language localization with right-to-left layout, four CPU levels, Android export configuration.

## Gate 2 slice A — device-free mobile offline work (2026-11-29)
Branch feature/gate-2-mobile-offline, based on feature/gate-1-physics @ 3b77fa1. Local only: not pushed, no pull request (the push authorization covered the gate-1 branch only).

### Implemented and verified locally (Linux x86-64, Godot 4.7.2; `bash scripts/check-offline.sh` passes with sim version 5 unchanged, rack still 16 shots)
- Localization: English, Hindi, Urdu, Bengali, Arabic (client/i18n.gd, 5 x 50 strings). Notes are stored as key plus player and re-render when the language changes. Language button in the top bar cycles the five; the choice, CPU level and "rules seen" flag persist in user://settings.cfg; first launch follows the OS locale. Translations are drafts written by the assistant and need review by native speakers (especially wording of pool terms). Urdu uses Noto Sans Arabic (Naskh style); Nastaliq would be more natural but its tall glyphs need a layout pass.
- Fonts: Noto Sans, Devanagari, Bengali, Arabic (client/fonts, SIL OFL 1.1, notice in docs/FONT-LICENSES.txt, fallback chain built in Table.make_font).
- Right-to-left: Urdu and Arabic shape and align right-to-left with explicit text direction, inside the same boxes. Controls and table geometry are not mirrored by design (power and spin sliders, pockets, aim are direction-neutral). A full mirrored layout is not implemented.
- Tests (client/i18n_test.gd, in check-offline): all five languages have every key and the same placeholders; every character has a glyph in the font chain (this caught missing arrow glyphs, replaced by » « ‹ ›); every string fits its box at 11 px or larger; a note follows a language switch. Rendered all five languages under Xvfb/llvmpipe (client/screens.gd) and inspected them: Hindi/Bengali conjuncts and Arabic/Urdu shaping looked correct; the sample set is in docs/gate2/. That inspection was visual and by the assistant.
- Modes: two players (pass-and-play), practice (no opponent or fouls; scratch gives ball in hand; 8 respotted until the rest are down; re-rack on clear), and four computer levels Easy, Medium, Hard, Expert (level 4 is exactly the previous computer, so full-rack behavior is unchanged). Levels differ in target choice (Easy picks any legal ball and pocket), obstruction awareness (Medium ignores blocked pocket paths, Easy ignores all), and seeded aim/power noise. client/cpu_test.gd has each level take the same 80 seeded single-ball layouts: potted 9, 31, 52 and 80 of 80. This is a synthetic single-ball measure, not full-match win rates; it needs a real match comparison and play-testing for feel.
- Rules: 4 practice fixtures added to rules_test.gd (mutation-checked); earlier rule fixtures unchanged.
- Touch: fine-aim buttons (tap 0.003 rad, hold-repeat 0.0012 rad per tick after 0.3 s), mouse emulated from touch, first-run rules overlay as onboarding, landscape orientation, ETC2/ASTC import enabled, ball in hand placed by tap. None of this has been exercised on a touch device.
- Android configuration: client/pool.gdextension entries for arm64-v8a and x86_64, scripts/build-android.sh (NDK clang, -ffp-contract=off), client/export_presets.cfg (arm64-v8a only, debug, INTERNET permission off, package id com.example.juniper8ball is a placeholder the owner must replace).
- Export check: `bash scripts/check-export-pack.sh` exports the Android preset as a PCK without any SDK or templates (1,228,876 bytes) and runs the localization test from that pack alone: "I18N fixture failures: 0". This found a real defect: Godot's font importer reduced the fonts to 700-byte stubs, so an APK would have had no Arabic, Devanagari or Bengali glyphs. Fixed by keeping the fonts as raw files (importer "keep").

### Pending or blocked (exact checks)
- Android build: `bash scripts/build-android.sh` exits 2 with "ANDROID_NDK_HOME is not set to an installed NDK"; there is no Android SDK, NDK, adb or export template (~/.local/share/godot/export_templates is empty). No APK was produced; the Android libraries were never built, so ARM64-Android replay equality is not verified.
- Device checks not done: touch feel, fine-aim usability, frame time, memory, input results, device footage, onboarding/result/rematch on device.
- iOS: no macOS or Xcode here, project not started. Signed builds need the owner's keystore and Apple account.
- Not done in gate 2: tablet/phone layout review beyond the 1040x690 canvas, mirrored RTL layout, localized store text, ball-in-hand drag placement, Nastaliq Urdu, native-speaker review.

Next action: install or point to the Android SDK/NDK and export templates (free downloads) to run build-android.sh and a debug export, or continue device-free: gate 3 design (Go authoritative server, Protobuf schema, Compose file) after the owner reviews this branch.

## Gate 2 slice B — Android debug APK (2026-11-29)
Branch feature/gate-2-mobile-offline, PR https://github.com/Kadir70-dev/Juniper-8Ball/pull/2 (base feature/gate-1-physics, stacked on PR #1; both open).

### Toolchain used (reproducible)
Disk before install: 14 GB free of 233 GB (94% used); after SDK, NDK and templates: about 8.6 GB free; the template download was deleted after extracting the Android parts.
- Godot 4.7.2.stable (official build, SHA-512 verified) and its Android export templates from the 4.7.2-stable release (`Godot_v4.7.2-stable_export_templates.tpz`, SHA-512 verified; only android_debug.apk, android_release.apk, android_source.zip kept).
- Versions required by the 4.7.2 Android template (read from its config.gradle): compileSdk and targetSdk 36, minSdk 24, build-tools 36.1.0, NDK 29.0.14206865, Java 17 or newer (local JDK 21.0.13.1; CI uses Temurin 17). Installed with sdkmanager from Google's command-line tools 11076708: platform-tools 37.0.3, build-tools 36.1.0, platforms;android-36, ndk;29.0.14206865. The Android SDK licenses were accepted on the owner's approval to install.
- Native library: `ANDROID_NDK_HOME=$ANDROID_HOME/ndk/29.0.14206865 bash scripts/build-android.sh` (clang++, -std=c++20 -O2 -ffp-contract=off, static libstdc++, 16 KB page alignment, stripped; arm64-v8a is 272,984 bytes).
- Application ID: com.kadir70dev.juniper8ball (internal debug builds only; the store ID is left for release preparation). version 0.1.0, code 1, no permissions.
- Signing: debug only. The local debug keystore lives at ~/.local/share/godot/keystores/debug.keystore (outside the repo); CI creates a throwaway keystore each run. *.keystore, *.jks, *.apk and *.aab are git-ignored. No release signing credentials were used.
- Export command: `cd client && godot --headless --path . --export-debug "Android debug" ../build/juniper-debug.apk` (editor settings in ~/.config/godot/editor_settings-4.7.tres point at the SDK, JDK and keystore). Workflow: .github/workflows/android-debug.yml (workflow_dispatch and pushes to this branch).

### Results
- Local APK: build/juniper-debug.apk, 29,115,581 bytes before the icon was added; rebuilt with icon SHA-256 43a74fd4084a71be701ecc277f4060ba02a6b26189d1eefee01d80d71252dcb9, signed with the local debug key (apksigner verify OK, v2 and v3).
- CI APK (clean runner, run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46202737676): artifact juniper-debug-apk, 29,337,009 bytes, SHA-256 c350d5cd16f1726303363ee3d1b51da1fcaedc9a94bf8dcd213275ff01b1ebf2. The CI run first executed bash scripts/check-offline.sh and bash scripts/check-export-pack.sh (both passed on the runner), then built the libraries, exported, and verified. The APK differs from the local one because each is signed with a different debug key; they cannot be installed over each other (uninstall first).
- Inspection (aapt2, unzip, apksigner on the CI APK): package com.kadir70dev.juniper8ball, versionName 0.1.0, native-code arm64-v8a only, lib/arm64-v8a/libpool.so and libgodot_android.so present, assets/fonts contains the four Noto fonts as raw files, compiled scripts i18n.gdc and Table.gdc present, signature verifies. Test scripts are excluded.
- Install: `adb install -r juniper-debug.apk` (USB debugging on). If another build with a different debug key is installed: `adb uninstall com.kadir70dev.juniper8ball` first.

### Not verified (no device, no emulator)
- adb lists no devices. There is no /dev/kvm and no CPU virtualization flags on this machine, so a hardware-accelerated emulator is not possible and a software-only one was not attempted.
- Pending, to be labelled emulator or physical when run: launch, take a shot, switch to Arabic and Urdu and check the RTL controls, onboarding overlay, fine-aim buttons, frame time and memory, rematch.
- Pending: ARM64 replay on Android compared with the current simulation-version digest (edc1a6016cde2a45 at version 5, matched on ARM64 Linux in CI). The Android native build uses the same libm-free engine but the replay was not executed on Android.
- Not done: release signing, AAB, store ID, iOS.
## Gate 1 slice C — jaw tips, mouth capture, exact cushion contact (2026-11-29, simulation version 6)
Branch feature/gate-1-jaws-cushion (pushed, no pull request opened), based on feature/gate-1-physics @ 3b77fa1.

- Cushions: ball-rail contact is now an exact time-of-impact event, so the reflected path continues from the true contact point instead of clamping the position. Cushions exist only along the straight spans (not in pocket mouths).
- Jaws: each cushion end is a rounded tip (radius 4, restitution 0.7, centre recessed 4 behind the cushion line so a rail-hugging ball brushes it tangentially). Corner mouth: tips at 22 px from the corner; side mouth: tips at 30.7 px either side of the centre. A ball drops when its centre crosses the mouth line (straight line between the tips for corners, the cushion line for side pockets); a ball that clips a tip rebounds off the curved surface and can still rattle in. The clean entry width at a side pocket is about 17 px either side of centre.
- Events within a micro-step (cushion hit, tip hit, capture) are solved in time order; jaw contact counts as a cushion contact for the rules.
- Fixtures replaced or added in tests/fixtures.h: clean side entries always drop at 250, 700 and 1,400 px/s for 12 step phases; shots 40 and 60 px off centre never drop; the capture edge at a given speed does not move with step phase; cushion rebound (ratio 0.85, sideways speed kept); tip rebound (not captured, pushed toward the mouth, energy not increased); rail-hugging ball into a corner still drops. The older "edge identical at every speed" check was removed on purpose: a ball just outside the clean width can now rattle in at some speeds, which is the intended jaw behavior. Mutation checks (tips off, tip restitution 1.6, capture off) are each caught.
- Verification: native fixtures pass; ASan+UBSan pass; digest a0b3c79b4ca4c813 is identical at -O0, -O2, -O3 -march=native and -O1 with sanitizers; `bash scripts/check-offline.sh` completes: "Rack completed from break in 24 shots. Player 1 wins the rack." (shot counts for this rack were 16 at v5; it is evidence of completion, not a target). Rules fixtures 0 failures.
- CI run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46203188077: x86-64 and ARM64 digests both a0b3c79b4ca4c813, 1,643 ticks, no divergent tick.
- Not checked on this branch: the gate-2 CPU-level and localization tests (they live on feature/gate-2-mobile-offline). The new pocket geometry changes how often the computer pots corner shots, so the CPU-level fixture must be rerun after this branch is merged into or rebased under the gate-2 branch.

Remaining gate-1 gaps: no top/back spin or cloth slip beyond the 5/7 sliding phase; sliding drag, jaw restitution and cushion restitution are uncalibrated against real tables or device feel; same-frame first-contact ties use the lowest ball number; jaws are symmetric circles (no angled facings or pocket throat depth); a full break-shot comparison against a reference game or recorded data has not been done.

## Integration of gate 2 and the jaws branch (2026-11-29)
Branch integration/gate2-jaws (temporary, for the phone-test APK): feature/gate-2-mobile-offline merged with feature/gate-1-jaws-cushion (merge commit e52e192), plus a debug-only replay runner. PRs #1, #2 and #3 are unchanged. The jaws branch commit d8c1d9b also contains two built Android libraries (client/bin/android/*/libpool.so, about 0.5 MB together) that were added by mistake; the integration branch leaves them out and the gate-2 .gitignore ignores that directory. Removing them from the jaws branch needs the owner's decision because the instruction was to keep existing PR branches unchanged.

Tests on the plain merge commit e52e192 (`bash scripts/check-offline.sh`, `bash scripts/check-export-pack.sh`): native fixtures pass; rules 0 failures; localization 0 failures; export pack 1,237,660 bytes and localization from the pack passes; rack completed in 24 shots (Player 1 wins); CPU levels potted 6, 32, 39 and 50 of 80 (Easy to Expert), difficulty ordering preserved, thresholds unchanged. Before the jaws the scores were 9, 31, 52 and 80.

Why Expert fell from 80 to 50: the noise-free computer hit every corner shot at pocket 0 but only 11 of 28 at pocket 2 and 15 of 22 at pocket 3; the misses are shallow shots along the rail. The corner mouth is too narrow: tips at 22 px give a chord of about 1.55 ball diameters, real corner mouths are about 2, and a ball whose path is shallower than about 24 degrees to the rail hits the cushion before it can enter. Scratch experiments (not committed) with tips at 26, 28 and 30 px gave Easy to Expert 8/38/58/80, 11/41/64/80 and 12/46/69/80. Planned calibration: corner tips at 28 px on the calibration branch. The phone-test APK keeps 22 px, so corner pockets will feel tight and Hard and Expert computers weaker than intended.

Debug replay runner (debug builds only): tapping the title "JUNIPER / BILLIARD CLUB" runs the fixed three-shot replay inside the packaged native library through the extension, shows PASS or FAIL with simulation version, digest, expected digest, final cue and 8-ball coordinates, architecture, OS, device model and build info (commit), logs it (adb logcat tag godot) and writes it to user://replay.txt. The library now exports a readable tag: `strings libpool.so | grep JUNIPER_SIM_VERSION` prints JUNIPER_SIM_VERSION=6. check-offline.sh also runs the replay through the extension and requires its digest to equal the native test's (a0b3c79b4ca4c813 at version 6). The expected digest and version are constants in client/Table.gd (REPLAY_EXPECTED, REPLAY_VERSION) and must be updated with every replay-affecting change.

## Gate 1 slice D — corner mouth calibration and a stronger replay (2026-11-29, simulation version 7)
Branch feature/gate-1-spin-calibration, based on tag phone-test-1 (9536c6f). The phone-test APK stays at phone-test-1 (version 6).
- Corner jaw tips moved from 22 to 28 px (chord about 2 ball diameters, as measured against the Expert potting loss recorded above). Side tips unchanged.
- The shared replay (pool_replay_digest_trace, used by the native test, the CI trace and the debug runner on the phone) now has seven steps: the three break shots plus four jaw and pocket scenarios (rail-hugging into a corner, clipping a side-pocket tip, a shallow corner shot, a straight side-pocket drop). The old three-shot replay could not see corner geometry: it gave the same digest with tips at 22 and 28 px. The new one gives 46a8b498ca9ead9e at 22 and d93b26b0ce79420a at 28.
- Version 7 digest: d93b26b0ce79420a (x86-64 local at -O0, -O2, -O3 -march=native and with sanitizers). Constants updated in client/Table.gd (REPLAY_EXPECTED, REPLAY_VERSION).
- CI run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46206210531: x86-64 and ARM64 digests both d93b26b0ce79420a, 2,244 ticks including the jaw scenarios, no divergent tick.
- `bash scripts/check-offline.sh`: native fixtures pass, rules 0 failures, localization 0 failures, CPU levels potted 11, 41, 64 and 80 of 80 (ordering restored; thresholds unchanged), rack completed in 22 shots (Player 2 wins), extension replay matches the native digest.
- Done next, in slice E below: top and back spin (v8), sliding drag (v9) and cushion restitution (v10).

## Gate 1 slice E — top/back spin and calibration (2026-11-29, simulation versions 8, 9 and 10)
Branch feature/gate-1-spin-calibration (PR against integration/gate2-jaws). The phone-test APK stays at tag phone-test-1 (version 6); nothing here is in it. Cleanup commit fcc0579 on feature/gate-1-jaws-cushion (PR #3) removed exactly the two accidentally tracked Android libraries (verified: the diff is two deletions; scripts/build-android.sh regenerates both from that tree; history and the phone-test-1 tag are untouched). client/bin/libpool.so was already on the base branch and is not part of that cleanup.

### v8 — top and back spin (replay digest 773bd6923fe1cc31)
- Model: each ball has a spin velocity w (the speed its surface would roll at; a rolling ball has w = v). Slip is v - w. Cloth friction pushes along the slip until the ball rolls at (5v + 2w)/7 (solid sphere, I = 2/5 m R^2); w gains 5/2 of each speed change. Ball impacts change v only, so the cue ball keeps its spin through contact. Cushions and jaw tips reflect w's normal component like v's.
- Entry point: pool_strike_ex(angle, power, side, vert) with vert in [-1, 1] (-1 draw, 0 stun, +1 follow); pool_strike is vert 0. Full tip offset is half a ball radius, which gives a spin velocity of 1.25 times the strike speed. The extension adapter strike (op 2) takes a fifth argument; pool_read fields 10 and 11 return wx and wy.
- Player control: the old side-spin slider is now a cue-ball pad (x side spin, y top/back spin; up is follow). Rendered and inspected under Xvfb (assistant inspection, not a person on a device). client/spin_test.gd (in check-offline) checks pad input, clamping, that a shot carries the spin into the engine and that a new rack resets it. Not tested on a touch screen.
- Fixtures (tests/fixtures.h): top_back_spin holds angle, power and layout constant (cue 5 px from the object ball, nothing reaches a rail) and measures the cue ball's signed travel after contact. Required: draw < half-draw < stun < half-follow < follow, stun near zero, repeatable bit for bit. Also: free roll distance ordered by spin, slip converges to rolling, out-of-range spin refused. Side-spin fixtures are unchanged and pass. Mutation check: setting the spin factor to 0 fails 9 checks.
- Engine gap found by the existing fixtures and fixed here: a ball that stops beyond the cushion line inside a pocket mouth now drops into the nearest pocket (the 30 degree full-power break left ball 7 resting at (399.97, 4.64), half over the side pocket).
- Fixture changes made for this version, with reasons: the sliding fixture detects the end of the slide from the spin state (the old drag-ratio test assumed 2x rolling drag) and uses powers 0.3, 0.45 and 0.6 because a stronger strike now slides further than the table is long; the cradle bound is 410 (was 420; the last ball reached 419.3 because struck balls start with no spin and slide); the high-speed "object ball moves forward" check now reads the velocity at first contact instead of the rest position (a ball at 6000 px/s bounces back off the far cushion, which is not tunnelling).
- Replay: the second and third break shots now carry draw (-0.8) and follow (0.6), so the digest depends on vertical spin.
- CPU potting (unchanged logic): 11, 41, 64, 78 of 80 (v7: 11, 41, 64, 80). Rack completed in 18 shots. CI run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46214452072: x86-64 and ARM64 both 773bd6923fe1cc31, traces byte-identical.

### v9 — sliding drag (replay digest 2165fa1a59342c9e)
- Quantity: cloth sliding deceleration, px/s^2. Chosen: mu_slide 0.2, g 9.81 m/s^2, 350 px/m (a 57.15 mm ball is 20 px) gives 687 px/s^2. v8 used 330 (the old 2x rolling drag at 700 px/s). **Tuning assumption:** 0.2 is a typical cloth value from the billiards-physics literature (quoted range 0.15 to 0.4); I recalled it and did not check it against a source in this session. The 350 px/m scale assumes regulation balls.
- Measured, no-spin strike, distance and time until the ball rolls (before 330 / after 687; closed form (12/49) v0^2 / a and (2/7) v0 / a): power 0.30 (420 px/s) 131.9 px, 0.367 s / 63.1 px, 0.175 s (closed form 62.9 px); power 0.45 296.8 px / 143.8 px; power 0.60 527.5 px, 0.733 s / 252.2 px, 0.350 s. A fixture now checks the closed form within 3 percent; reverting to 330 fails it.
- Cue travel after contact, 30 px free approach (draw, half-draw, stun, half-follow, follow, px) at power 0.20: -36.1, -2.7, 8.1, 43.7, 61.3 before; -8.5, 1.8, 25.7, 37.6, 53.7 after. More friction wears backspin off during the approach, so draw needs a short approach (the committed fixture uses 5 px).
- CPU potting dropped to 9, 33, 57, 67 of 80 (ordering held, thresholds untouched). Cause: the computer set its power from the cue-to-ghost distance only (0.34 + d/1800, capped 0.74) and never allowed for the object ball's own roll to the pocket, a rule that implicitly assumed the old light sliding friction. Fix (client/Table.gd): it now picks the cue speed from the same friction model (SLIDE_A and rolling drag 74 + 0.13 v mirrored in GDScript; the constant must change with the engine) so the object ball reaches the pocket with a margin of 5 percent plus 40 px. Result: 16, 36, 63, 80 of 80 (Easy is a little stronger than before because its power is now correct). Rack completed in 21 shots before and 16 after the CPU change. CI run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46214793202: both architectures 2165fa1a59342c9e, traces identical.

### v10 — cushion restitution (replay digest 9385aa2e0f1c1817)
- Quantity: normal restitution of the long and short cushions (jaw tips keep 0.7). Chosen: e = 0.90 - 0.00012 v_n, floored at 0.6, v_n in px/s (1 m/s = 350 px/s), applied to both v and w. v7 to v9 used a constant 0.85. **Tuning assumption:** published cushion measurements put restitution near 0.9 for slow impacts and 0.6 to 0.75 around 4 m/s; recalled, not checked against a source here.
- Measured rebound ratio of a rolling ball into the top rail (v_in is the launch speed; the ball slows a little before the cushion): 175 px/s 0.765 -> 0.793; 350 px/s 0.823 -> 0.832; 700 px/s 0.840 -> 0.807; 1050 px/s 0.844 -> 0.769; 1400 px/s 0.846 -> 0.729. The committed fixture measures the ratio against the speed just before impact at 200, 500, 900, 1400 and 3000 px/s and requires the model within 0.03; a constant 0.85 fails 4 checks.
- CPU potting 14, 36, 63, 80 of 80, rack completed in 17 shots, extension replay matches native. CI run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46215003908: both architectures 9385aa2e0f1c1817, traces identical.

### Verification for each version
Native fixtures, rules, localization, spin control, CPU levels, full rack and extension replay in `bash scripts/check-offline.sh`; native replay digest identical at -O0, -O3 and under ASan plus UBSan; ThreadSanitizer clean (it needs `setarch -R` on this kernel, otherwise it aborts on the memory layout before running). Every replay-affecting version was run on x86-64 and ARM64 CI and the per-tick traces compared byte for byte. REPLAY_EXPECTED and REPLAY_VERSION in client/Table.gd are now 9385aa2e0f1c1817 and 10.

### Remaining gate-1 gaps (kept open)
- Calibration constants are tuning assumptions (see above), not measured on a real table or a reference game; jaw-tip restitution (0.7), ball-ball restitution (0.95) and rolling drag (74 + 0.13 v) are still uncalibrated.
- No ball-ball friction: no throw and no spin transfer to the object ball; an object ball always starts with no spin. Cushion contact has no friction model (side spin is a fixed 0.28 kick, and top/back spin only reflects).
- No massé or jump shots; the CPU never uses spin.
- Same-frame first-contact ties use the lowest ball number; jaws are symmetric circles; a break against recorded data has not been done.
- The new rest-in-mouth rule is a simplification (drops into the nearest hole when a ball stops past the cushion line).
- The spin pad has not been used on a phone; phone-test-1 does not contain it.

## Phone-test APK 2 — simulation version 10 (2026-11-29)
Built from the exact green head of PR #4, commit 935f1b5709010b54af621cd61b9c101d40469661, pinned as annotated tag phone-test-2. phone-test-1 (9536c6f, version 6) is untouched.
- Actions run https://github.com/Kadir70-dev/Juniper-8Ball/actions/runs/46215421036 (workflow_dispatch on feature/gate-1-spin-calibration), artifact `juniper-debug-apk`, file juniper-debug.apk, arm64-v8a only, debug-signed with the CI's throwaway key.
- SHA-256 238f0a21a57b75aae8a6ba19a4ee343563f43733874d865ac0d93147a276054b (29,357,556 bytes); the sha256 file in the artifact agrees with a fresh hash of the downloaded file.
- Packaged library: lib/arm64-v8a/libpool.so carries JUNIPER_SIM_VERSION=10. Packaged script: assets/Table.gdc (zstd-compressed GDScript tokens) decompressed and searched; it contains 9385aa2e0f1c1817 and none of the older digests (773bd6923fe1cc31, d93b26b0ce79420a, a0b3c79b4ca4c813). REPLAY_VERSION is 10 in the source at that commit (an integer token, read from the source, not from the pack).
- Install: `adb install -r juniper-debug.apk` (run `adb uninstall com.kadir70dev.juniper8ball` first if phone-test-1 or another debug key is installed). Retrieve the replay: tap the title, then `adb logcat -s godot` or `adb shell run-as com.kadir70dev.juniper8ball cat files/replay.txt`; expect `REPLAY PASS`, `sim_version=10`, `digest=9385aa2e0f1c1817`.
- Repeatable draw / stun / follow test (same layout, aim and power): a fresh rack resets aim to 0, power to 0.85 and the spin pad to its centre, and the opening layout is fixed. Tap New rack and confirm, touch nothing but the pad, then Shoot. Run it three times, each time starting with New rack: (a) stun: pad centre; (b) draw: put the dot at the bottom edge of the pad in the middle; (c) follow: dot at the top edge in the middle. Expected cue-ball rest position from the native engine, which the replay shows is bit-identical on ARM64 (table coordinates, 800 x 400; the cue starts at x 200, y 200): draw x 175.2, stun x 538.6, follow x 557.2, all at y 200.0, nothing potted, first contact ball 1. Draw ends 25 px behind its start; stun and follow end 18.6 px apart, about one ball diameter, so judge follow against stun side by side. Allow a few pixels of side-spin error from touch imprecision on the pad's horizontal axis (1 px of touch = 1/72 of full side spin). The pad is not exact by touch, so a result outside these numbers by more than about 10 px is worth a screen recording, not a verdict.
- Physical Android results: pending (owner testing). Nothing in this APK has been run on a device.

## Gate 1 slice F — single source for friction and shot power (refactor, no physics change, simulation version 10)
Branch refactor/engine-power-single-source, based on the PR #4 head (935f1b5). The phone-test-2 APK does not contain it.
- The CPU's power rule used a GDScript copy of the engine's friction model (SLIDE_A, rolling drag 74 + 0.13 v, the 1400 px/s strike speed, the 0.2 to 0.85 power limits). The copy is gone. physics/pool.cpp now names the constants once (MAX_SPEED, ROLL_A0, ROLL_A1, SLIDE_A) and exports pool_shot_power(cue_to_ghost, object_to_pocket, alignment); the extension exposes it as op 11 and client/Table.gd only passes distances and alignment. Retuning a constant in the engine now retunes the computer as well.
- Evidence that nothing changed: replay digest 9385aa2e0f1c1817 (native at -O0, -O2, -O3 and under ASan plus UBSan; the extension matches it), CPU levels potted 14, 36, 63, 80 of 80 (the baseline), rack completed in 17 shots, all other fixtures unchanged. CI result is recorded below.
- New fixture shot_power_matches_engine (tests/fixtures.h): for nine layouts it fires a head-on shot at the helper's power in the real engine and requires the object ball to roll at least its pocket distance and no more than the margin target plus 10 px, plus monotonicity and non-finite handling. Perturbing only the engine's real rolling drag fails 10 checks.
- Left as separate literals on purpose: the calibration fixtures (0.2 x 9.81 x 350 = 687 for sliding, the e = 0.90 - 0.00012 v_n restitution) and the sliding-drag ratio check restate the chosen numbers so that a change to the engine constants must be made, and justified, in two places.
- Numerical consistency versus physical accuracy: this refactor and its fixture only prove that the computer and the engine agree with each other. They do not show that the engine matches a real table. Sliding drag (687 px/s^2 from mu 0.2), rolling drag (74 + 0.13 v), cushion restitution (0.90 - 0.00012 v_n), jaw restitution (0.7) and ball-ball restitution (0.95) are all tuning assumptions or untested. Rule for changing them: first record a measured reference here with its units and test conditions (table, cloth, ball, speed, how it was measured, scale used to convert to px), then change the model in a separate versioned change.

## Claude workflow handoff
Verified `scripts/check-offline.sh` on Linux x86-64 with Godot 4.7.2: native tests, rules fixtures and a full rack pass; simulation version 5; x86-64 and ARM64 CI replays identical.
