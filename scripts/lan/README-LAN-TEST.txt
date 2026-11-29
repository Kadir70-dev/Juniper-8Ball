JUNIPER LAN TEST  (one laptop + one Android phone on the same Wi-Fi)
====================================================================
Contents
  start-lan-test.sh   starts the server and the desktop game, prints the address for the phone
  bin/juniperd        the game server (Go, links the same physics engine as the game)
  client/             the desktop game: godot (Godot 4.7.2), game.pck, bin/libpool.so (physics)
  VERSION.txt         the exact commit this bundle was built from
  logs/               created on first run: server.log, server-trace.jsonl, client.log
The test stays on your local network. Nothing is deployed, no router port is opened, nothing is uploaded.

Phone checklist
  0. Install the APK (adb install -r juniper-debug.apk). Phone and laptop on the SAME Wi-Fi (not a guest network that
     isolates devices).
  1. Laptop: run   ./start-lan-test.sh   It prints the phone address, e.g. 192.168.1.23.
  2. Laptop game window: top bar mode button (the one after the language) until it reads "Online",
     then "Create room". The 4-letter ROOM CODE is shown big in the middle.
  3. Phone: same mode button until "Online". In "Server" type the address from step 1 (just 192.168.1.23 is enough).
     In "Room code" type the code, tap "Join by code". Both screens show the table; the top centre shows the room code
     and whose turn it is ("Your turn" / "Opponent's turn").
  4. Laptop (Player 1) takes the break: aim, Shoot. The phone must show the same shot moving. Then Player 2 (phone)
     takes a shot (after a foul, tap clear felt to place the cue ball first; on the 8, tap the pocket first).
  5. Reconnect test: on the phone turn Wi-Fi off for about 10 seconds (or switch the app away and back), then turn it on.
     The phone shows "Connection lost. Reconnecting..." and then returns to the same table, same seat. The laptop notices a silent
     phone after about 30 seconds and then shows "Opponent disconnected" until it is back; a shorter blip is invisible there. Take one more shot from each side.
  6. Finish the rack (optional) and note the winner shown on both screens.

If anything fails, send me these four things
  * Room code       big in the middle of the lobby, and small at the top centre during play (tap it for diagnostics).
  * Seat            diagnostics line "Seat: 0 (Player 1)" or "1 (Player 2)"; during play your own name has "you" after it.
  * Last accepted shot number and digest
                    diagnostics lines "Last accepted shot: #N" and "Server digest after it". Open diagnostics by tapping the
                    room code at the top centre of the game (phone or laptop); tap again to close.
  * The laptop side:  ./start-lan-test.sh status   prints seats, the last accepted shot (seq and digest), rejected shots and
                    disconnects from the server's trace. Full files are in logs/.
  Phone log, if the phone is connected by USB:   adb logcat -s godot | grep ONLINE
  Phone diagnostics file:   adb shell run-as com.kadir70dev.juniper8ball cat files/online_diag.txt

Not working?
  * Phone says it could not reach the server: check the address, the same Wi-Fi, and the laptop firewall
    (Ubuntu: sudo ufw allow 7778/tcp). The launcher prints a self-check line.
  * "That room already has two players": the room is full; create a new room.
  * "No such room": wrong code, or the server was restarted (rooms live in memory only).
  * To use another port:  JUNIPER_PORT=9000 ./start-lan-test.sh   and type  192.168.1.23:9000  on the phone.
Known limits of this build: plain ws:// (no TLS, no passwords), rooms are lost when the server stops, no rematch, no
turn timer, translations are drafts. The phone result is not known until you run it.
