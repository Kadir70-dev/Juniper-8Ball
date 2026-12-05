// Package account holds the server-side player identity, virtual-coin ledger and skill rating. Nothing here touches the
// physics or the wire protocol of a match.
package account

import "math"

const (
	StartRating = 1200
	MinRating   = 100
)

// kFactor is larger for new players so their rating settles quickly.
func kFactor(games int) float64 {
	switch {
	case games < 20:
		return 40
	case games < 100:
		return 24
	}
	return 16
}

// Elo returns the new ratings after a decided game. winnerGames and loserGames are games played before this one.
func Elo(winner, loser, winnerGames, loserGames int) (int, int) {
	exp := 1 / (1 + math.Pow(10, float64(loser-winner)/400))
	w := float64(winner) + kFactor(winnerGames)*(1-exp)
	l := float64(loser) + kFactor(loserGames)*(0-(1-exp))
	return clamp(int(math.Round(w))), clamp(int(math.Round(l)))
}

func clamp(r int) int {
	if r < MinRating {
		return MinRating
	}
	return r
}
