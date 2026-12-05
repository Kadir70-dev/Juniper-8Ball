package game

import "math"

// Nine-ball house rules. Written from the public description of the mode (lowest ball first, pot the 9 to win) and
// general pool rules, not from any other game's code; client/nine.gd is a line-for-line port and
// tests/nine_vectors.json keeps the two in step.
//
//   - The cue ball must touch the lowest-numbered ball on the table first.
//   - Foul: scratch, wrong or no first contact, an illegal break (no pot and fewer than four object balls reach a
//     rail), or no pot and no rail after contact. The opponent then has ball in hand anywhere.
//   - Potting the 9 on a shot without a foul wins the rack, on the break too and by combination.
//   - A 9 potted on a foul is respotted; other balls potted on a foul stay down.
//   - The shooter continues after any legal pot.
//
// Deliberately not modelled (recorded in docs/research/feature-matrix.md): called pockets, push out, three
// consecutive fouls.

// NineState is the turn state for a 9-ball rack.
type NineState struct {
	Turn    int
	Opening bool
	Hand    bool
	Winner  int // -1 while the rack is live
}

// NineOutcome is the ruling for one shot.
type NineOutcome struct {
	Foul    bool
	Why     string // scratch, break, first, rail or ""
	Keep    bool
	Respot9 bool
	BallOn  int // the ball the cue ball had to touch first (1-9)
}

// NineBalls are the balls in a 9-ball rack (the cue ball is 0).
const NineBalls = 9

// Lowest is the lowest-numbered object ball that was on the table when the shot was taken: still on the table
// afterwards, or pocketed by this shot. 0 if none.
func Lowest(f Facts) int {
	for i := 1; i <= NineBalls; i++ {
		if f.Hole[i] < 0 || has(f.Pots, i) {
			return i
		}
	}
	return 0
}

// ResolveNine applies the 9-ball rules for one shot and updates the state.
func ResolveNine(s *NineState, f Facts) NineOutcome {
	var o NineOutcome
	o.BallOn = Lowest(f)
	scratch := has(f.Pots, 0)
	made := false
	for _, p := range f.Pots {
		if p > 0 && p <= NineBalls {
			made = true
		}
	}
	badBreak := s.Opening && !made && f.Rails < 4
	wrong := f.First < 1 || f.First != o.BallOn
	foul := scratch || wrong || badBreak || (!made && !f.Rail)
	o.Foul = foul
	switch {
	case scratch:
		o.Why = "scratch"
	case badBreak:
		o.Why = "break"
	case wrong:
		o.Why = "first"
	case foul:
		o.Why = "rail"
	}
	if has(f.Pots, 9) {
		if !foul {
			s.Winner = s.Turn
			o.Why = ""
			s.Opening = false
			return o
		}
		o.Respot9 = true
	}
	o.Keep = !foul && made
	if !o.Keep {
		s.Turn = 1 - s.Turn
	}
	s.Opening = false
	s.Hand = foul
	return o
}

// RackSpot is one ball of the 9-ball diamond.
type RackSpot struct {
	Ball int
	X, Y float64
}

// NineRack is the diamond with the 1 on the foot spot (560, 200) and the 9 in the middle. client/nine.gd computes the same
// float64 values in the same order (560 + row*17.4, 200 + offset*20.1), so both engines start bit-identical.
func NineRack() []RackSpot {
	layout := [][3]float64{{1, 0, 0}, {2, 1, -0.5}, {3, 1, 0.5}, {4, 2, -1}, {9, 2, 0}, {5, 2, 1}, {6, 3, -0.5}, {7, 3, 0.5}, {8, 4, 0}}
	out := make([]RackSpot, 0, len(layout))
	for _, l := range layout {
		out = append(out, RackSpot{Ball: int(l[0]), X: 560 + l[1]*17.4, Y: 200 + l[2]*20.1})
	}
	return out
}

// NineRespotSpot is the first spot on the long string (y = 200) that no ball overlaps: from the foot spot towards the
// foot rail (x 560..779), then back towards the head (559..201). Same search and arithmetic as client/nine.gd.
func NineRespotSpot(occupied [][2]float64) (float64, float64, bool) {
	try := func(x float64) bool {
		for _, q := range occupied {
			dx, dy := q[0]-x, q[1]-200
			if math.Sqrt(dx*dx+dy*dy) < 20.01 {
				return false
			}
		}
		return true
	}
	for x := 560; x < 780; x++ {
		if try(float64(x)) {
			return float64(x), 200, true
		}
	}
	for x := 559; x > 200; x-- {
		if try(float64(x)) {
			return float64(x), 200, true
		}
	}
	return 0, 0, false
}
