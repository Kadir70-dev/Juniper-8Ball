package room_test

import (
	"bytes"
	"errors"
	"math"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/gorilla/websocket"

	"juniper/server/client"
	"juniper/server/engine"
	"juniper/server/game"
	"juniper/server/proto"
	"juniper/server/room"
)

func start(t *testing.T) *room.Server {
	t.Helper()
	s, err := room.Listen("127.0.0.1:0", nil)
	if err != nil {
		t.Fatal(err)
	}
	if err := s.ListenWS("127.0.0.1:0"); err != nil {
		t.Fatal(err)
	}
	go s.Serve()
	t.Cleanup(s.Close)
	return s
}

var transports = []string{"tcp-json", "ws-protobuf"}

// each runs a test body once per transport: the headless JSON lines client and the protobuf WebSocket client must behave alike.
func each(t *testing.T, body func(t *testing.T, tr string)) {
	for _, tr := range transports {
		tr := tr
		t.Run(tr, func(t *testing.T) { body(t, tr) })
	}
}

func dial(t *testing.T, s *room.Server, tr, name string) *client.Client {
	t.Helper()
	var c *client.Client
	var err error
	if tr == "ws-protobuf" {
		c, err = client.DialWS("ws://"+s.WSAddr()+"/ws", name)
	} else {
		c, err = client.Dial(s.Addr(), name)
	}
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func pair(t *testing.T, s *room.Server, tr, code string) (*client.Client, *client.Client) {
	t.Helper()
	a := dial(t, s, tr, "alice")
	b := dial(t, s, tr, "bob")
	t.Cleanup(func() { a.Close(); b.Close() })
	if err := a.Join(code); err != nil {
		t.Fatal("alice join:", err)
	}
	if err := b.Join(code); err != nil {
		t.Fatal("bob join:", err)
	}
	if err := a.WaitStart(); err != nil {
		t.Fatal("alice start:", err)
	}
	if err := b.WaitStart(); err != nil {
		t.Fatal("bob start:", err)
	}
	return a, b
}

func code(t *testing.T, err error) string {
	t.Helper()
	var se *client.ServerError
	if !errors.As(err, &se) {
		t.Fatalf("expected a server error, got %v", err)
	}
	return se.Code
}

func TestServerRefusesWrongEngine(t *testing.T) {
	// The server is bound to the v10 replay: this is the regression check that the cgo-linked engine is the shared one.
	if engine.ReplayDigest() != "9385aa2e0f1c1817" || engine.Version() != 10 {
		t.Fatalf("engine %d %s", engine.Version(), engine.ReplayDigest())
	}
}

func TestTwoClientsSeeTheSameRack(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "room1")
		if a.Seat != 0 || b.Seat != 1 {
			t.Fatalf("seats %d %d", a.Seat, b.Seat)
		}
		if a.Table.Digest() != b.Table.Digest() {
			t.Fatal("racks differ between clients")
		}
		if a.State.Turn != 0 || !a.State.Opening || b.State.Turn != 0 {
			t.Fatalf("start state %+v", a.State)
		}
		c := dial(t, s, tr, "carol")
		defer c.Close()
		if code(t, c.Join("room1")) != proto.CodeRoomFull {
			t.Fatal("a third player must be refused")
		}
	})
}

func TestOutOfTurnShotIsRejectedAndChangesNothing(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "oot")
		before := b.Table.Digest()
		_, err := b.Shoot(game.ShotInput{Angle: 0, Power: .9, Called: -1})
		if code(t, err) != game.ErrNotYourTurn {
			t.Fatalf("got %v", err)
		}
		// Nothing moved: the same sequence number is still open and the legitimate player can use it.
		r, err := a.Shoot(a.ChooseShot(0))
		if err != nil || r.Seq != 0 || r.Seat != 0 {
			t.Fatalf("legal break after the rejected shot: %v %+v", err, r)
		}
		if _, err := b.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		if b.Table.Digest() != a.Table.Digest() || b.Table.Digest() == before {
			t.Fatal("clients disagree or the break did nothing")
		}
	})
}

func TestDuplicateAndSkippedSequence(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "dup")
		in := a.ChooseShot(0)
		r, err := a.Shoot(in)
		if err != nil {
			t.Fatal(err)
		}
		digest := a.Table.Digest()
		// Duplicate: the same shot sent again with the same sequence number is refused and not replayed, by either seat.
		for _, c := range []*client.Client{a, b} {
			if err := c.Send(proto.Msg{T: "shot", Seq: 0, Shot: &in}); err != nil {
				t.Fatal(err)
			}
			m, err := c.Expect("error", 5*time.Second)
			if err != nil || m.Code != game.ErrDuplicate {
				t.Fatalf("duplicate: %v %+v", err, m)
			}
		}
		// A skipped sequence number is refused too.
		next := r.Turn
		c := []*client.Client{a, b}[next]
		if err := c.Send(proto.Msg{T: "shot", Seq: 5, Shot: &in}); err != nil {
			t.Fatal(err)
		}
		if m, err := c.Expect("error", 5*time.Second); err != nil || m.Code != game.ErrFuture {
			t.Fatalf("future: %v %+v", err, m)
		}
		// The table is untouched and the history still has exactly one shot.
		check := dial(t, s, tr, "alice")
		defer check.Close()
		check.Room, check.Token = a.Room, a.Token
		if err := check.Rejoin(); err != nil {
			t.Fatal(err)
		}
		if check.Played != 1 || check.Table.Digest() != digest {
			t.Fatalf("history length %d, digest changed: %v", check.Played, check.Table.Digest() != digest)
		}
	})
}

func TestInvalidInputAndPlacement(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "bad")
		for _, in := range []game.ShotInput{{Power: 0, Called: -1}, {Power: 1.5, Called: -1}, {Power: .5, Vert: 2, Called: -1}, {Power: .5, Spin: -3, Called: -1},
			{Power: .5, Called: -1, Place: &[2]float64{300, 200}}} {
			in := in
			_, err := a.Shoot(in)
			want := game.ErrBadInput
			if in.Place != nil {
				want = game.ErrBadPlacement
			}
			if code(t, err) != want {
				t.Fatalf("%+v: %v", in, err)
			}
		}
		// A break that touches nothing is a foul and gives the opponent ball in hand.
		r, err := a.Shoot(game.ShotInput{Angle: math.Pi, Power: .3, Called: -1})
		if err != nil || !r.Foul || r.Turn != 1 || !r.Hand {
			t.Fatalf("dry break: %v %+v", err, r)
		}
		if _, err := b.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		if _, err := b.Shoot(game.ShotInput{Angle: 0, Power: .5, Called: -1}); code(t, err) != game.ErrNeedPlacement {
			t.Fatal("ball in hand needs a placement")
		}
		if _, err := b.Shoot(game.ShotInput{Angle: 0, Power: .5, Called: -1, Place: &[2]float64{560, 200}}); code(t, err) != game.ErrBadPlacement {
			t.Fatal("placing the cue ball on the head ball must be refused")
		}
		if _, err := b.Shoot(b.ChooseShot(0)); err != nil {
			t.Fatalf("legal shot with ball in hand: %v", err)
		}
		if _, err := a.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		if a.Table.Digest() != b.Table.Digest() {
			t.Fatal("clients disagree")
		}
	})
}

func TestDisconnectAndReconnect(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "rec")
		r, err := a.Shoot(a.ChooseShot(0))
		if err != nil {
			t.Fatal(err)
		}
		if _, err := b.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		clients := []*client.Client{a, b}
		away, stay := clients[r.Turn], clients[1-r.Turn]
		name, tok, roomCode, seat := away.Name, away.Token, away.Room, away.Seat
		away.Drop()
		if m, err := stay.Expect("peer", 5*time.Second); err != nil || m.Online || m.Seat != seat {
			t.Fatalf("expected a peer-offline notice: %v %+v", err, m)
		}
		// While the player whose turn it is has gone, the other seat still cannot shoot, and the game waits.
		if _, err := stay.Shoot(game.ShotInput{Angle: 0, Power: .5, Called: -1}); code(t, err) != game.ErrNotYourTurn {
			t.Fatal("the remaining player must not shoot out of turn")
		}
		// A wrong token does not get the seat.
		bad := dial(t, s, tr, "mallory")
		bad.Room, bad.Token = roomCode, "00000000000000000000000000000000"
		if code(t, bad.Rejoin()) != proto.CodeBadToken {
			t.Fatal("wrong token accepted")
		}
		bad.Close()
		// The real player comes back on a new connection with a fresh (empty) table, recovers the rack by replaying the history
		// the server sends, and the digest must match before they act.
		back := dial(t, s, tr, name)
		defer back.Close()
		back.Room, back.Token = roomCode, tok
		if err := back.Rejoin(); err != nil {
			t.Fatal("rejoin:", err)
		}
		if back.Seat != seat || back.Played != 1 || back.Table.Digest() != stay.Table.Digest() {
			t.Fatalf("recovery: seat %d played %d", back.Seat, back.Played)
		}
		if m, err := stay.Expect("peer", 5*time.Second); err != nil || !m.Online {
			t.Fatalf("expected a peer-online notice: %v %+v", err, m)
		}
		r2, err := back.Shoot(back.ChooseShot(0))
		if err != nil || r2.Seq != 1 || r2.Seat != seat {
			t.Fatalf("shot after reconnect: %v %+v", err, r2)
		}
		if _, err := stay.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		if back.Table.Digest() != stay.Table.Digest() {
			t.Fatal("clients disagree after the reconnect")
		}
	})
}

// play runs a whole rack with two independent clients and returns the trace as seen by each.
func play(t *testing.T, tr string) (traceA, traceB string, a, b *client.Client) {
	t.Helper()
	s := start(t)
	a, b = pair(t, s, tr, "match")
	var ba, bb bytes.Buffer
	var wg sync.WaitGroup
	var ea, eb error
	wg.Add(2)
	go func() { defer wg.Done(); _, ea = a.Play(&ba, 400) }()
	go func() { defer wg.Done(); _, eb = b.Play(&bb, 400) }()
	wg.Wait()
	if ea != nil || eb != nil {
		t.Fatalf("play: alice %v, bob %v", ea, eb)
	}
	return ba.String(), bb.String(), a, b
}

func TestFullMatchBothClientsReachTheSameResult(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		ta, tb, a, b := play(t, tr)
		if a.Final == nil || b.Final == nil || a.Final.Winner != b.Final.Winner || a.Final.Digest != b.Final.Digest {
			t.Fatalf("clients disagree: %+v %+v", a.Final, b.Final)
		}
		if a.Played != b.Played || a.Table.Digest() != b.Table.Digest() {
			t.Fatal("final tables differ")
		}
		// Both clients saw the same sequence of accepted shots, and shots strictly alternated within the rules' turn changes.
		la, lb := strings.Split(strings.TrimSpace(ta), "\n"), strings.Split(strings.TrimSpace(tb), "\n")
		if len(la) != a.Played || len(lb) != b.Played {
			t.Fatal("trace length differs from shots played")
		}
		for i := range la {
			if strings.Replace(la[i], `"client":"alice"`, "", 1) != strings.Replace(lb[i], `"client":"bob"`, "", 1) {
				t.Fatalf("trace line %d differs:\n%s\n%s", i, la[i], lb[i])
			}
		}
		t.Logf("rack finished after %d shots; winner seat %d; final digest %s", a.Played, a.Final.Winner, a.Final.Digest)
	})
}

func TestFullMatchIsRepeatable(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		t1, _, a1, _ := play(t, tr)
		t2, _, a2, _ := play(t, tr)
		if a1.Final.Digest != a2.Final.Digest || strings.ReplaceAll(t1, "\n", "|") != strings.ReplaceAll(t2, "\n", "|") {
			t.Fatal("two identical matches produced different traces")
		}
	})
}

func TestWebSocketRefusesWrongVersion(t *testing.T) {
	s := start(t)
	ws, _, err := websocket.DefaultDialer.Dial("ws://"+s.WSAddr()+"/ws", nil)
	if err != nil {
		t.Fatal(err)
	}
	defer ws.Close()
	// Envelope{version: 2, join: {}} : field 1 varint 2, field 10 empty message.
	if err := ws.WriteMessage(websocket.BinaryMessage, []byte{0x08, 0x02, 0x52, 0x00}); err != nil {
		t.Fatal(err)
	}
	ws.SetReadDeadline(time.Now().Add(5 * time.Second))
	_, data, err := ws.ReadMessage()
	if err != nil {
		t.Fatal(err)
	}
	m, err := proto.UnmarshalPB(data)
	if err != nil || m.T != "error" || m.Code != proto.CodeBadVersion {
		t.Fatalf("expected unsupported_version, got %v %+v", err, m)
	}
	if _, _, err := ws.ReadMessage(); err == nil {
		t.Fatal("the server must close the connection after a version error")
	}
}

func TestWebSocketIgnoresTextAndGarbage(t *testing.T) {
	s := start(t)
	ws, _, err := websocket.DefaultDialer.Dial("ws://"+s.WSAddr()+"/ws", nil)
	if err != nil {
		t.Fatal(err)
	}
	defer ws.Close()
	ws.WriteMessage(websocket.TextMessage, []byte(`{"t":"join"}`))
	ws.WriteMessage(websocket.BinaryMessage, []byte{0xff, 0xff, 0xff})
	for i := 0; i < 2; i++ {
		ws.SetReadDeadline(time.Now().Add(5 * time.Second))
		_, data, err := ws.ReadMessage()
		if err != nil {
			t.Fatal(err)
		}
		if m, err := proto.UnmarshalPB(data); err != nil || m.Code != proto.CodeBadMsg {
			t.Fatalf("expected bad_message, got %v %+v", err, m)
		}
	}
	b, _ := proto.MarshalPB(proto.Msg{T: "join", Room: "garbage", Name: "x"})
	ws.WriteMessage(websocket.BinaryMessage, b)
	ws.SetReadDeadline(time.Now().Add(5 * time.Second))
	_, data, err := ws.ReadMessage()
	if m, e := proto.UnmarshalPB(data); err != nil || e != nil || m.T != "joined" {
		t.Fatalf("join after garbage: %v %v %+v", err, e, m)
	}
}

func TestSilentWebSocketClientIsDroppedAndKeepsItsSeat(t *testing.T) {
	s := start(t)
	s.PingEvery, s.IdleTimeout = 50*time.Millisecond, 300*time.Millisecond
	alive := dial(t, s, "ws-protobuf", "alive")
	defer alive.Close()
	if err := alive.Join("silent"); err != nil {
		t.Fatal(err)
	}
	// A raw client that joins and then never reads again: it cannot answer pings, like a phone that went to sleep.
	ws, _, err := websocket.DefaultDialer.Dial("ws://"+s.WSAddr()+"/ws", nil)
	if err != nil {
		t.Fatal(err)
	}
	defer ws.Close()
	b, _ := proto.MarshalPB(proto.Msg{T: "join", Room: "silent", Name: "sleeper"})
	ws.WriteMessage(websocket.BinaryMessage, b)
	if _, err := alive.Expect("start", 5*time.Second); err != nil {
		t.Fatal(err)
	}
	m, err := alive.Expect("peer", 5*time.Second)
	if err != nil || m.Online || m.Seat != 1 {
		t.Fatalf("the silent client should be reported offline: %v %+v", err, m)
	}
	// The seat is still reserved: a third player is refused, and the idle limit did not drop the client that keeps reading.
	c := dial(t, s, "ws-protobuf", "carol")
	defer c.Close()
	if code(t, c.Join("silent")) != proto.CodeRoomFull {
		t.Fatal("the dropped player's seat must stay reserved")
	}
	time.Sleep(700 * time.Millisecond)
	if _, err := alive.Shoot(alive.ChooseShot(0)); err != nil && code(t, err) != game.ErrNotYourTurn {
		t.Fatalf("a connection that answers pings must not be dropped: %v", err)
	}
}

func TestPlayNow(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "@quick")
		c, d := pair(t, s, tr, "@quick")
		if a.Room != b.Room || c.Room != d.Room || a.Room == c.Room || !strings.HasPrefix(a.Room, "Q-") {
			t.Fatalf("incorrect pair assignments: %v %v %v %v", a.Room, b.Room, c.Room, d.Room)
		}
		private := dial(t, s, tr, "private")
		defer private.Close()
		if private.Join(a.Room) == nil {
			t.Fatal("private join accepted for public room")
		}
	})
}

func TestPlayNowCancellation(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a := dial(t, s, tr, "leaver")
		if err := a.Join("@quick"); err != nil {
			t.Fatal(err)
		}
		old := a.Room
		a.Close()
		probe := dial(t, s, tr, "probe")
		defer probe.Close()
		deadline := time.Now().Add(3 * time.Second)
		for {
			if err := probe.Send(proto.Msg{T: "rejoin", Room: old, Token: "invalid"}); err != nil {
				t.Fatal(err)
			}
			_, err := probe.Expect("sync", time.Second)
			if code(t, err) == proto.CodeNoRoom {
				break
			}
			if time.Now().After(deadline) {
				t.Fatal("abandoned queue entry survived disconnect")
			}
			time.Sleep(10 * time.Millisecond)
		}
		b, _ := pair(t, s, tr, "@quick")
		if b.Room == old {
			t.Fatal("matched into abandoned room")
		}
	})
}
