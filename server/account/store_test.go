package account

import (
	"context"
	"os"
	"sync"
	"testing"
)

// These tests need a real PostgreSQL: JUNIPER_TEST_PG=postgres://user:pw@host:port/db (CI provides a service container).
func testStore(t *testing.T) *Store {
	url := os.Getenv("JUNIPER_TEST_PG")
	if url == "" {
		t.Skip("JUNIPER_TEST_PG not set")
	}
	s, err := Open(context.Background(), url)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(s.Close)
	return s
}

func two(t *testing.T, s *Store) (Player, Player) {
	ctx := context.Background()
	a, _, err := s.Register(ctx, "Ayesha", "ae")
	if err != nil {
		t.Fatal(err)
	}
	b, _, err := s.Register(ctx, "Bilal", "ae")
	if err != nil {
		t.Fatal(err)
	}
	return a, b
}

func TestRegisterAuthenticate(t *testing.T) {
	s, ctx := testStore(t), context.Background()
	p, secret, err := s.Register(ctx, "  Zara ", "AE")
	if err != nil || p.Name != "Zara" || p.Coins != 500 || p.Rating != 1200 || p.Region != "ae" || len(p.ID) != 32 {
		t.Fatalf("%+v %v", p, err)
	}
	if got, err := s.Authenticate(ctx, p.ID, secret); err != nil || got.ID != p.ID {
		t.Fatal(got, err)
	}
	if _, err := s.Authenticate(ctx, p.ID, secret+"x"); err != ErrAuth {
		t.Fatal("wrong secret accepted")
	}
	if _, err := s.Authenticate(ctx, NewID(), secret); err != ErrAuth {
		t.Fatal("unknown id must look like a wrong secret")
	}
	for _, bad := range []string{"", "   ", "this name is far too long to be allowed", "bad\nname"} {
		if _, _, err := s.Register(ctx, bad, ""); err != ErrName {
			t.Fatalf("name %q accepted", bad)
		}
	}
	s.Ban(ctx, p.ID, true)
	if _, err := s.Authenticate(ctx, p.ID, secret); err != ErrBanned {
		t.Fatal("banned player logged in")
	}
}

func TestLedger(t *testing.T) {
	s, ctx := testStore(t), context.Background()
	p, _, _ := s.Register(ctx, "L", "ae")
	if b, err := s.Post(ctx, p.ID, KindDaily, 50, "daily:1"); err != nil || b != 550 {
		t.Fatal(b, err)
	}
	if _, err := s.Post(ctx, p.ID, KindDaily, 50, "daily:1"); err != ErrDuplicate {
		t.Fatal("a replayed reference must not pay twice")
	}
	if _, err := s.Post(ctx, p.ID, KindShop, -9999, "shop:1"); err != ErrFunds {
		t.Fatal("overdraft must be refused")
	}
	if _, err := s.Post(ctx, p.ID, Kind("transfer"), 10, "x"); err != ErrKind {
		t.Fatal("there is no transfer or cash-out kind")
	}
	if got, _ := s.Get(ctx, p.ID); got.Coins != 550 {
		t.Fatalf("balance %d", got.Coins)
	}
	h, _ := s.History(ctx, p.ID, 10)
	if len(h) != 1 || h[0].Balance != 550 {
		t.Fatalf("history %+v", h)
	}
	// concurrent spends can never overdraw: 20 x 100 against a 550 balance leaves 50
	var wg sync.WaitGroup
	ok := make(chan bool, 20)
	for i := 0; i < 20; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			_, err := s.Post(ctx, p.ID, KindShop, -100, "race:"+string(rune('a'+i)))
			ok <- err == nil
		}(i)
	}
	wg.Wait()
	close(ok)
	n := 0
	for v := range ok {
		if v {
			n++
		}
	}
	if got, _ := s.Get(ctx, p.ID); n != 5 || got.Coins != 50 {
		t.Fatalf("%d spends succeeded, balance %d", n, got.Coins)
	}
}

func TestApplyResult(t *testing.T) {
	s, ctx := testStore(t), context.Background()
	a, b := two(t, s)
	r := Result{Ref: NewID() + ":0", Player: [2]string{a.ID, b.ID}, Winner: 1, Shots: 12, Digest: "d"}
	o, err := s.Apply(ctx, r)
	if err != nil || !o.Rated || o.Rating[1] != 1220 || o.Rating[0] != 1180 || o.Coins != WinCoins {
		t.Fatalf("%+v %v", o, err)
	}
	if _, err := s.Apply(ctx, r); err != ErrDuplicate {
		t.Fatal("the same rack applied twice")
	}
	pa, _ := s.Get(ctx, a.ID)
	pb, _ := s.Get(ctx, b.ID)
	if pa.Losses != 1 || pa.XP != LossXP || pa.Coins != 500 || pb.Wins != 1 || pb.XP != WinXP || pb.Coins != 500+WinCoins || pb.Rating != 1220 {
		t.Fatalf("%+v %+v", pa, pb)
	}
	// too short, anonymous and self matches change nothing
	c, d := two(t, s)
	for name, r := range map[string]Result{
		"short":     {Ref: NewID(), Player: [2]string{c.ID, d.ID}, Winner: 0, Shots: 2},
		"anonymous": {Ref: NewID(), Player: [2]string{c.ID, ""}, Winner: 0, Shots: 20},
		"self":      {Ref: NewID(), Player: [2]string{c.ID, c.ID}, Winner: 0, Shots: 20},
	} {
		o, err := s.Apply(ctx, r)
		if err != nil || o.Rated {
			t.Fatalf("%s: %+v %v", name, o, err)
		}
	}
	if pc, _ := s.Get(ctx, c.ID); pc.Rating != 1200 || pc.Games != 0 || pc.Coins != 500 {
		t.Fatalf("unrated racks changed the player: %+v", pc)
	}
	// win trading: the sixth rated rack of the same pair in a day is unrated
	e, f := two(t, s)
	rated := 0
	for i := 0; i < MaxRatedPair+2; i++ {
		o, err := s.Apply(ctx, Result{Ref: NewID(), Player: [2]string{e.ID, f.ID}, Winner: 0, Shots: 9})
		if err != nil {
			t.Fatal(err)
		}
		if o.Rated {
			rated++
		}
	}
	if rated != MaxRatedPair {
		t.Fatalf("%d rated racks between one pair", rated)
	}
}

func TestConcurrentResultsDoNotDeadlock(t *testing.T) {
	s, ctx := testStore(t), context.Background()
	a, b := two(t, s)
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			p := [2]string{a.ID, b.ID}
			if i%2 == 1 {
				p = [2]string{b.ID, a.ID}
			}
			if _, err := s.Apply(ctx, Result{Ref: NewID(), Player: p, Winner: i % 2, Shots: 10}); err != nil {
				t.Error(err)
			}
		}(i)
	}
	wg.Wait()
	pa, _ := s.Get(ctx, a.ID)
	pb, _ := s.Get(ctx, b.ID)
	if pa.Games != 5 || pb.Games != 5 { // the pair limit caps rated racks at MaxRatedPair
		t.Fatalf("games %d %d", pa.Games, pb.Games)
	}
}

func TestLeaderboard(t *testing.T) {
	s, ctx := testStore(t), context.Background()
	a, b := two(t, s)
	for i := 0; i < MaxRatedPair; i++ {
		s.Apply(ctx, Result{Ref: NewID(), Player: [2]string{a.ID, b.ID}, Winner: 0, Shots: 9})
	}
	top, err := s.Leaderboard(ctx, "ae", 100)
	if err != nil {
		t.Fatal(err)
	}
	pos := map[string]int{}
	for _, r := range top {
		pos[r.ID] = r.Pos
	}
	if pos[a.ID] == 0 || pos[b.ID] == 0 || pos[a.ID] > pos[b.ID] {
		t.Fatalf("winner must rank above loser: %v", pos)
	}
	if all, _ := s.Leaderboard(ctx, "", 5); len(all) == 0 {
		t.Fatal("global board empty")
	}
}
