# Physics measurements (G2)

## What could and could not be measured this cycle

The reference game was **not** measured. The research session ran in a headless cloud workspace with no phone, no
emulator image (Google's SDK hosts are unreachable there) and no authorization to inspect Miniclip binaries. Playing a
live match to record shots would also have meant automated or instrumented play on Miniclip's servers, which the
workflow forbids. No constant below is inferred from Miniclip.

Public sources only state behaviour qualitatively: spin strength grows with distance of the strike point from centre
and with power; side spin mostly shows after a cushion; top spin follows, back spin draws ([S5] in
feature-matrix.md). Juniper already reproduces all of these qualitatively (native fixtures below).

## Juniper measurements (reproducible, this repository)

Command: `g++ -std=c++20 -O1 -ffp-contract=off physics/pool.cpp tests/physics.cpp -o /tmp/t && /tmp/t`

| Scenario (fixture in tests/physics.cpp) | Result 2026-12-06 (x86-64 g++ 13, and arm64 via qemu) |
| --- | --- |
| Fixed 3-shot replay, sim v10 | digest `9385aa2e0f1c1817` on both |
| Straight draw/follow, power 0.20 (cue ball travel after contact, px) | draw −50.9, half-draw −9.4, stun 1.4, half-follow 28.8, follow 62.7 |
| Same, power 0.25 | draw −84.0, half-draw −17.3, stun 1.2, half-follow 39.7, follow 102.6 |
| Collision, cushion, pocket, side spin, settling, input gates, scratch recovery, high-speed, pocket-jaw, simultaneous contact | all pass |
| Cross-architecture trace (2095 ticks, every ball every tick) | arm64 (Zig clang, qemu-aarch64) == x86-64 (g++), byte-identical |

## Measurement protocol for the reference game (to run with a device and permission)

Ordinary manual play in Miniclip's offline practice, screen-recorded on the owner's phone, no tools attached to the
app. For each scenario: 10 repeats, same table, cue ball placed by ball-in-hand on a marked diamond line.

| ID | Scenario | Input | Observable | Juniper fixture to compare |
| --- | --- | --- | --- | --- |
| P1 | Straight stun | centre hit, 3 power levels | cue ball stop distance after contact | draw/follow table |
| P2 | Draw | full bottom spin, 3 power levels | draw-back distance in ball diameters | draw/follow table |
| P3 | Follow | full top spin, 3 power levels | follow distance | draw/follow table |
| P4 | 30° and 60° cut | centre hit | cue ball tangent angle | aim guide tangent (aimguide_test) |
| P5 | One-rail bank | centre hit, 45° | rebound angle, speed loss | cushion restitution fixture |
| P6 | Side spin off a rail | full left/right | rebound angle change | side-spin fixture (0.28 kick) |
| P7 | Break | max power, centre | balls to rails, pots, cue ball rest | break in match_test |
| P8 | Pocket jaws | slow ball along the rail into a corner | rattle vs drop by speed | pocket-jaw fixture |

Record frame times from the video (60 fps ⇒ ±17 ms), positions in ball diameters from the diamonds, and report a
range, never a single "true" constant. Changes made from such data must bump `pool_version()` and the replay digest
and be recorded in docs/milestone.md.

## Known physics gaps (carried from milestone gate 1, unchanged this cycle)

No ball-ball friction (no throw, no spin transfer), no cushion friction model, no massé/jump, symmetric circular jaws,
uncalibrated restitution and rolling drag. None was changed this cycle: without reference measurements a change would
only trade one guess for another and break replay compatibility.
