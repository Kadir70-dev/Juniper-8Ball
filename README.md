# Juniper Billiard Club
Offline 8-ball for Linux x86-64. The downloadable archive includes the Godot 4.7.2 runtime and a compiled C++20 GDExtension. Extract the entire archive, open a terminal in 8ball-pool-game and run:

    bash play.sh

A desktop session with working OpenGL is required. All play is local. Before the break, click **Two players** to switch to **Vs computer**. Click the cloth to aim from the cue ball toward that point. Drag the power slider, set side spin, then click **Shoot** or press Space. Left/right arrows fine-tune aim. Up/down adjusts power. Tap clear felt when awarded ball in hand. When your group is clear, tap one of the six pockets, aim and shoot the 8. Rules opens the in-game guide.

## Casual house rules
A legal break pockets an object ball or sends four distinct object balls to rails. Eight on break is respotted. Groups remain open through the break. The first legal post-break pot assigns groups. If balls of both groups are detected in the same physics tick, the lower number is considered first. A player continues after a legal pot of their group. A scratch, wrong first contact, no object contact, or a shot without a pot or post-contact rail gives ball in hand anywhere. An illegal break passes the turn with ball in hand and balls stay where they settled. An early 8, a foul on the 8, or a wrong-pocket 8 loses the rack. An 8 legally pocketed in the called pocket after clearing your group wins.

## Rebuild and verify on Linux
Use Godot 4.7.2 and a C++20 compiler. Run these from the project directory.

    g++ -std=c++20 -O2 -Wall -Wextra -Werror -shared -fPIC physics/pool.cpp physics/adapter.cpp -o client/bin/libpool.so
    g++ -std=c++20 -O2 physics/pool.cpp tests/physics.cpp -o /tmp/juniper-tests
    /tmp/juniper-tests
    bash play.sh --headless -s res://rules_test.gd
    bash play.sh --headless -s res://match_test.gd

CMake targets are also provided. The tested route uses g++ directly. See docs for gameplay captures, shot-by-shot results, notices and milestone status.

## Continue development with Claude Code
Open the repository in Claude Code and enter `/ship-game`. The [development workflow](docs/development-workflow.md) covers offline play, mobile, online 1v1 and release preparation. To verify the offline baseline on Linux, run `bash scripts/check-offline.sh`.

## Club modes
Open **Club** between the two player labels. Pick a mode before the first shot of a fresh rack. 9-ball supports two players or a CPU opponent (use the top mode selector). Hit the lowest numbered ball first; a legal combination onto the 9 wins, and a foul on the 9 respots it. Sprint gives you 60 seconds from your first shot. Target Shot gives you one shot to stop the object ball inside a scoring ring. In CPU Cup, beat three increasingly difficult opponents on successive racks.

The Club also lets you hide the offline aim guide and change the cloth or cue. Legal offline pots earn local XP. Five pots in a day give a one-time ten XP bonus; the third cue unlocks at 25 XP. Sprint best, daily progress and cosmetics persist on this installation. Online private rooms use the existing 8-ball rules.

**Play Now** in the Online lobby pairs the next two waiting players on the configured Juniper server. Enter the same server address on both devices and tap Play Now. Waiting players can cancel with Back. Once paired, the existing seat-token reconnect flow applies. Use the server from this branch for automatic pairing.
