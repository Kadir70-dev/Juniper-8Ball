// Package game holds the authoritative 8-ball rules and match state for online play. Rules are a port of
// Table.gd resolve_shot (the offline house rules); rules_test.go repeats the scenarios of client/rules_test.gd.
package game

// Kind is 1 for solids (1-7), 2 for stripes (9-15); the 8 is handled separately.
func Kind(ball int) int {
	if ball < 8 {
		return 1
	}
	return 2
}

// State is the turn state the rules read and update.
type State struct {
	Turn    int
	Groups  [2]int // 0 open, 1 solids, 2 stripes
	Opening bool
	Hand    bool // next shooter has ball in hand
	Winner  int  // -1 while the rack is live
}

// Facts describe one finished shot, as the engine reported it.
type Facts struct {
	First   int     // first ball the cue ball touched, -1 for none
	Rail    bool    // some ball reached a rail after first contact
	Rails   int     // distinct object balls that reached a rail
	Pots    []int   // balls pocketed this shot, in order (0 is the cue ball)
	Hole    [16]int // pocket of each ball after the shot (-1 on the table)
	OnBlack bool    // the shooter's group was cleared before the shot
	Called  int     // pocket called for the 8, -1 for none
}

type Outcome struct {
	Foul    bool
	Why     string // scratch, break, first, rail or ""
	Keep    bool   // the shooter keeps the turn
	Respot8 bool   // the 8 went down on the break and must be respotted
}

func has(pots []int, ball int) bool {
	for _, p := range pots {
		if p == ball {
			return true
		}
	}
	return false
}

// Cleared reports whether the shooter has pocketed every ball of their group.
func Cleared(s State, pocket func(ball int) int) bool {
	g := s.Groups[s.Turn]
	if g == 0 {
		return false
	}
	for i := 1; i < 16; i++ {
		if i != 8 && Kind(i) == g && pocket(i) < 0 {
			return false
		}
	}
	return true
}

// Resolve applies the rules for one shot and updates the state.
func Resolve(s *State, f Facts) Outcome {
	var o Outcome
	scratch := has(f.Pots, 0)
	made := false
	for _, p := range f.Pots {
		if p != 0 {
			made = true
		}
	}
	badBreak := s.Opening && !made && f.Rails < 4
	wrong := f.First < 1
	if !s.Opening && f.First > 0 {
		if f.OnBlack {
			wrong = f.First != 8
		} else {
			wrong = f.First == 8 || (s.Groups[s.Turn] != 0 && Kind(f.First) != s.Groups[s.Turn])
		}
	}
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
	if has(f.Pots, 8) && !s.Opening {
		if f.OnBlack && !foul && f.Called == f.Hole[8] {
			s.Winner = s.Turn
		} else {
			s.Winner = 1 - s.Turn
		}
		o.Why = "" // like the offline game, a rack-ending shot reports the result, not a foul reason
		return o
	}
	if has(f.Pots, 8) {
		o.Respot8 = true
	}
	if !s.Opening && !foul && s.Groups[s.Turn] == 0 {
		for _, p := range f.Pots {
			if p != 0 && p != 8 {
				s.Groups[s.Turn] = Kind(p)
				s.Groups[1-s.Turn] = 3 - Kind(p)
				break
			}
		}
	}
	for _, p := range f.Pots {
		if p > 0 && (s.Opening || Kind(p) == s.Groups[s.Turn]) {
			o.Keep = true
		}
	}
	if foul || !o.Keep {
		s.Turn = 1 - s.Turn
	}
	s.Opening = false
	s.Hand = foul
	return o
}
