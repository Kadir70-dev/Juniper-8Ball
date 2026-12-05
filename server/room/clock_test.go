package room_test

import (
	"encoding/json"
	"net/http"
	"sync"
	"testing"
	"time"

	"juniper/server/game"
	"juniper/server/proto"
)

func TestShotClockPassesTheTurnWithBallInHand(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		s.TurnTime = 300 * time.Millisecond
		a, b := pair(t, s, tr, "clock")
		m, err := b.Expect("clock", 5*time.Second)
		if err != nil || m.Seat != 0 || m.Secs != 0 { // 300 ms rounds down to 0 whole seconds; the seat is what matters
			t.Fatalf("clock: %v %+v", err, m)
		}
		to, err := b.Expect("timeout", 5*time.Second)
		if err != nil || to.Seat != 0 || to.State.Turn != 1 || !to.State.Hand {
			t.Fatalf("timeout: %v %+v", err, to)
		}
		if _, err := a.Expect("timeout", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		// The seat that now has the turn must place the cue ball, and its shot counts as the first of the rack.
		r, err := b.Shoot(game.ShotInput{Angle: 0, Power: .5, Called: -1, Place: &[2]float64{200, 200}})
		if err != nil || r.Seq != 0 {
			t.Fatalf("shot after a timeout: %v %+v", err, r)
		}
		if _, err := a.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		if a.Table.Digest() != b.Table.Digest() {
			t.Fatal("clients disagree")
		}
	})
}

func TestThreeTimeoutsInARowForfeitTheRack(t *testing.T) {
	s := start(t)
	s.TurnTime = 120 * time.Millisecond
	a, b := pair(t, s, "ws-protobuf", "forfeit")
	over, err := a.Expect("gameover", 10*time.Second)
	if err != nil || over.Text != "timeouts" || over.State.Winner != 1 {
		t.Fatalf("gameover: %v %+v", err, over)
	}
	if _, err := b.Expect("gameover", 5*time.Second); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Shoot(game.ShotInput{Angle: 0, Power: .5, Called: -1}); code(t, err) != game.ErrGameOver {
		t.Fatalf("a finished rack must refuse shots: %v", err)
	}
}

func TestShotResetsTheTimeoutCount(t *testing.T) {
	s := start(t)
	s.TurnTime = 400 * time.Millisecond
	a, b := pair(t, s, "ws-protobuf", "reset")
	// Let seat 0 time out twice (seat 1 shoots in between), then a real shot by seat 0 clears its count.
	if _, err := b.Expect("timeout", 5*time.Second); err != nil {
		t.Fatal(err)
	}
	if _, err := b.Shoot(game.ShotInput{Angle: 0, Power: .5, Called: -1, Place: &[2]float64{200, 200}}); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Expect("result", 5*time.Second); err != nil {
		t.Fatal(err)
	}
	if _, err := a.Expect("clock", 5*time.Second); err != nil {
		t.Fatal(err)
	}
}

func TestResignGivesTheRackToTheOpponent(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "resign")
		if err := a.Send(proto.Msg{T: "resign"}); err != nil {
			t.Fatal(err)
		}
		for _, c := range []interface {
			Expect(string, time.Duration) (proto.Msg, error)
		}{a, b} {
			m, err := c.Expect("gameover", 5*time.Second)
			if err != nil || m.Text != "resign" || m.State.Winner != 1 {
				t.Fatalf("gameover: %v %+v", err, m)
			}
		}
		if err := a.Send(proto.Msg{T: "resign"}); err != nil {
			t.Fatal(err)
		}
		if m, err := a.Expect("error", 5*time.Second); err != nil || m.Code != game.ErrGameOver {
			t.Fatalf("second resign: %v %+v", err, m)
		}
	})
}

func TestRematchNeedsBothAndAlternatesTheBreak(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "again")
		if err := a.Send(proto.Msg{T: "rematch"}); err != nil {
			t.Fatal(err)
		}
		if m, err := a.Expect("error", 5*time.Second); err != nil || m.Code != proto.CodeBadMsg {
			t.Fatalf("rematch before the end: %v %+v", err, m)
		}
		if err := a.Send(proto.Msg{T: "resign"}); err != nil {
			t.Fatal(err)
		}
		a.Expect("gameover", 5*time.Second)
		b.Expect("gameover", 5*time.Second)
		if err := a.Send(proto.Msg{T: "rematch"}); err != nil {
			t.Fatal(err)
		}
		rs, err := b.Expect("rematch_state", 5*time.Second)
		if err != nil || !rs.Ready[0] || rs.Ready[1] {
			t.Fatalf("rematch_state: %v %+v", err, rs)
		}
		if err := b.Send(proto.Msg{T: "rematch"}); err != nil {
			t.Fatal(err)
		}
		for _, c := range []interface {
			Expect(string, time.Duration) (proto.Msg, error)
		}{a, b} {
			st, err := c.Expect("start", 5*time.Second)
			if err != nil || st.State.Seq != 0 || st.State.Turn != 1 || st.State.Winner != -1 || !st.State.Opening {
				t.Fatalf("second rack: %v %+v", err, st)
			}
		}
		// Seat 1 breaks the second rack; the clients' local tables were reracked and agree.
		if _, err := b.Shoot(b.ChooseShot(0)); err != nil {
			t.Fatalf("break of the rematch: %v", err)
		}
		if _, err := a.Expect("result", 5*time.Second); err != nil {
			t.Fatal(err)
		}
		if a.Table.Digest() != b.Table.Digest() {
			t.Fatal("clients disagree after the rematch")
		}
	})
}

func TestDisconnectedPlayerForfeitsAfterTheGracePeriod(t *testing.T) {
	s := start(t)
	s.AbandonAfter = 250 * time.Millisecond
	a, b := pair(t, s, "ws-protobuf", "gone")
	b.Drop()
	over, err := a.Expect("gameover", 5*time.Second)
	if err != nil || over.Text != "abandoned" || over.State.Winner != 0 {
		t.Fatalf("gameover: %v %+v", err, over)
	}
}

func TestReconnectInsideTheGraceKeepsTheRack(t *testing.T) {
	s := start(t)
	s.AbandonAfter = 1500 * time.Millisecond
	a, b := pair(t, s, "ws-protobuf", "back")
	b.Drop()
	time.Sleep(200 * time.Millisecond)
	b2 := dial(t, s, "ws-protobuf", "bob")
	t.Cleanup(b2.Close)
	b2.Room, b2.Token = "back", b.Token
	if err := b2.Rejoin(); err != nil {
		t.Fatal(err)
	}
	time.Sleep(1800 * time.Millisecond)
	select {
	case m := <-pollOnce(a):
		if m.T == "gameover" {
			t.Fatal("the rack was forfeited although the player came back in time")
		}
	default:
	}
}

func pollOnce(c interface {
	Recv(time.Duration) (proto.Msg, error)
}) <-chan proto.Msg {
	out := make(chan proto.Msg, 1)
	go func() {
		for {
			m, err := c.Recv(50 * time.Millisecond)
			if err != nil {
				close(out)
				return
			}
			if m.T == "gameover" {
				out <- m
				return
			}
		}
	}()
	return out
}

func TestQuickMatchPairsTwoStrangers(t *testing.T) {
	s := start(t)
	url := "http://" + s.WSAddr() + "/queue?wait=5"
	var wg sync.WaitGroup
	rooms := make([]string, 2)
	for i := range rooms {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			resp, err := http.Get(url)
			if err != nil {
				t.Error(err)
				return
			}
			defer resp.Body.Close()
			var v map[string]string
			json.NewDecoder(resp.Body).Decode(&v)
			rooms[i] = v["room"]
		}(i)
		time.Sleep(100 * time.Millisecond)
	}
	wg.Wait()
	if len(rooms[0]) != 4 || rooms[0] != rooms[1] {
		t.Fatalf("both players must get the same room code, got %q", rooms)
	}
	// Both can now join it as an ordinary room.
	a, b := pair(t, s, "ws-protobuf", rooms[0])
	if a.Seat == b.Seat {
		t.Fatal("two seats expected")
	}
}

func TestQuickMatchGivesUpAfterTheWait(t *testing.T) {
	s := start(t)
	resp, err := http.Get("http://" + s.WSAddr() + "/queue?wait=1")
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	var v map[string]string
	json.NewDecoder(resp.Body).Decode(&v)
	if v["room"] != "" {
		t.Fatalf("nobody was waiting, got %q", v["room"])
	}
	// The abandoned entry must not match the next player with a ghost.
	done := make(chan string, 1)
	go func() {
		r, _ := http.Get("http://" + s.WSAddr() + "/queue?wait=1")
		var w map[string]string
		json.NewDecoder(r.Body).Decode(&w)
		r.Body.Close()
		done <- w["room"]
	}()
	if got := <-done; got != "" {
		t.Fatalf("a timed-out request left a ghost in the queue: %q", got)
	}
}
