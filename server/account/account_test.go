package account

import (
	"strings"
	"testing"
	"time"
)

func TestElo(t *testing.T) {
	w, l := Elo(1200, 1200, 0, 0)
	if w != 1220 || l != 1180 {
		t.Fatalf("equal ratings, new players: %d %d", w, l)
	}
	w2, _ := Elo(1000, 1400, 50, 50)
	w3, _ := Elo(1400, 1000, 50, 50)
	if w2-1000 <= w3-1400 {
		t.Fatalf("an upset must pay more than a favourite win: %d vs %d", w2-1000, w3-1400)
	}
	if _, l := Elo(2000, 100, 200, 200); l != MinRating {
		t.Fatalf("rating floor: %d", l)
	}
}

func TestIDsAreUnique(t *testing.T) {
	seen := map[string]bool{}
	for i := 0; i < 2000; i++ {
		id := NewID()
		if len(id) != 32 || seen[id] {
			t.Fatalf("bad or repeated id %q", id)
		}
		seen[id] = true
	}
	if HashSecret("a") == HashSecret("b") || HashSecret("a") != HashSecret("a") {
		t.Fatal("secret hashing")
	}
}

func TestTokens(t *testing.T) {
	s := NewSigner([]byte(strings.Repeat("k", 32)))
	now := time.Unix(1_800_000_000, 0)
	s.now = func() time.Time { return now }
	id := NewID()
	tok := s.Issue(id, time.Hour)
	if got, err := s.Verify(tok); err != nil || got != id {
		t.Fatalf("valid token: %v %v", got, err)
	}
	for name, bad := range map[string]string{
		"tampered id":  NewID() + tok[32:],
		"tampered sig": tok[:len(tok)-2] + "xx",
		"garbage":      "nope",
		"empty":        "",
	} {
		if _, err := s.Verify(bad); err == nil {
			t.Fatalf("%s accepted", name)
		}
	}
	s.now = func() time.Time { return now.Add(2 * time.Hour) }
	if _, err := s.Verify(tok); err == nil {
		t.Fatal("expired token accepted")
	}
	other := NewSigner([]byte(strings.Repeat("z", 32)))
	other.now = func() time.Time { return now }
	if _, err := other.Verify(tok); err == nil {
		t.Fatal("token from another key accepted")
	}
}

func TestLedger(t *testing.T) {
	l := NewLedger()
	if b, err := l.Post("p", KindDaily, 50, "daily:1"); err != nil || b != 50 {
		t.Fatal(b, err)
	}
	if _, err := l.Post("p", KindDaily, 50, "daily:1"); err != ErrDuplicate || l.Balance("p") != 50 {
		t.Fatal("a replayed reference must not pay twice")
	}
	if _, err := l.Post("p", KindShop, -80, "shop:1"); err != ErrFunds || l.Balance("p") != 50 {
		t.Fatal("overdraft must be refused")
	}
	if _, err := l.Post("p", Kind("transfer"), 10, "x"); err != ErrKind {
		t.Fatal("there is no transfer or cash-out kind")
	}
	if _, err := l.Post("p", KindShop, -20, "shop:2"); err != nil || l.Balance("p") != 30 {
		t.Fatal("spend")
	}
	if h := l.History("p"); len(h) != 2 || h[1].Balance != 30 {
		t.Fatalf("history %+v", h)
	}
	if l.Balance("someone else") != 0 {
		t.Fatal("balances are per player")
	}
}
