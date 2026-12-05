package account

import (
	"errors"
	"sync"
)

// Virtual coins are earned only by the server's own rules (match results, daily and mission rewards). There is no purchase,
// transfer or redemption entry kind, and the ledger refuses a balance below zero.
type Kind string

const (
	KindMatchWin Kind = "match_win"
	KindDaily    Kind = "daily"
	KindMission  Kind = "mission"
	KindTourney  Kind = "tournament"
	KindShop     Kind = "shop" // spending on a cosmetic
	KindRefill   Kind = "refill"
)

var (
	ErrKind      = errors.New("unknown ledger kind")
	ErrFunds     = errors.New("insufficient coins")
	ErrDuplicate = errors.New("duplicate reference")
)

type Entry struct {
	Player  string
	Kind    Kind
	Delta   int
	Ref     string // idempotency key, e.g. "match:ABCD:3" or "daily:2026-12-05"; one entry per (player, ref)
	Balance int
}

// Ledger is append-only; Balance is the sum of the entries.
type Ledger struct {
	mu      sync.Mutex
	entries []Entry
	balance map[string]int
	seen    map[string]bool
}

func NewLedger() *Ledger {
	return &Ledger{balance: map[string]int{}, seen: map[string]bool{}}
}

func validKind(k Kind) bool {
	switch k {
	case KindMatchWin, KindDaily, KindMission, KindTourney, KindShop, KindRefill:
		return true
	}
	return false
}

func (l *Ledger) Post(player string, kind Kind, delta int, ref string) (int, error) {
	if !validKind(kind) {
		return 0, ErrKind
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	key := player + "|" + ref
	if ref == "" || l.seen[key] {
		return l.balance[player], ErrDuplicate
	}
	if l.balance[player]+delta < 0 {
		return l.balance[player], ErrFunds
	}
	l.seen[key] = true
	l.balance[player] += delta
	l.entries = append(l.entries, Entry{player, kind, delta, ref, l.balance[player]})
	return l.balance[player], nil
}

func (l *Ledger) Balance(player string) int {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.balance[player]
}

func (l *Ledger) History(player string) []Entry {
	l.mu.Lock()
	defer l.mu.Unlock()
	var out []Entry
	for _, e := range l.entries {
		if e.Player == player {
			out = append(out, e)
		}
	}
	return out
}
