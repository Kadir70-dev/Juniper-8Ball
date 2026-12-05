package account

import "errors"

// Virtual coins are earned only by the server's own rules (match results, daily and mission rewards). There is no purchase,
// transfer or redemption entry kind, and the ledger (table ledger, see Store.Post) refuses a balance below zero.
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

func validKind(k Kind) bool {
	switch k {
	case KindMatchWin, KindDaily, KindMission, KindTourney, KindShop, KindRefill:
		return true
	}
	return false
}
