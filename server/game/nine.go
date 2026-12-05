package game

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
