# Juniper Billiard Club
Offline 8-ball for Linux x86-64. The downloadable archive includes the Godot 4.7.2 runtime and a compiled C++20 GDExtension. Extract the entire archive, open a terminal in 8ball-pool-game and run:

    bash play.sh

A desktop session with working OpenGL is required. All play is local. Before the break, click **Two players** to switch to **Vs computer**. Click the cloth to aim from the cue ball toward that point. Drag the power slider, set side spin, then click **Shoot** or press Space. Left/right arrows fine-tune aim. Up/down adjusts power. Tap clear felt when awarded ball in hand. When your group is clear, tap one of the six pockets, aim and shoot the 8. Rules opens the in-game guide.

## Menus, progression and online
The game opens on a home screen: Play (computer venues, free play, tournament), Practice, Two players, Online, Profile, Shop and Settings. Venues and the tournament are free to enter; prizes are virtual coins earned by playing and by the daily reward; they cannot be bought, sold or cashed out. Online has private rooms and Quick match (server: `cd server && go run ./cmd/juniperd`), a 45-second shot clock, resign, forfeit after three timeouts or a long disconnect, and rematch.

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
