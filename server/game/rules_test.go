package game

import "testing"

// These scenarios repeat client/rules_test.gd (non-practice cases) so the online rules match the offline ones.
// The two lists are separate copies: change both together.
type fx struct {
	s State
	f Facts
}

func fresh(opening bool, groups [2]int, turn int) *fx {
	x := &fx{s: State{Turn: turn, Groups: groups, Opening: opening, Winner: -1}, f: Facts{First: 1, Rail: true, Rails: 4, Called: -1}}
	for i := range x.f.Hole {
		x.f.Hole[i] = -1
	}
	return x
}

func (x *fx) run() Outcome { return Resolve(&x.s, x.f) }

func TestEdgeCases(t *testing.T) {
	type tc struct {
		name  string
		setup func() *fx
		check func(x *fx) bool
	}
	none := [2]int{}
	cases := []tc{
		{"legal dry break passes the turn without ball in hand", func() *fx { x := fresh(true, none, 0); return x }, func(x *fx) bool { return !x.s.Hand && x.s.Turn == 1 && !x.s.Opening }},
		{"dry break with three rails is a foul", func() *fx { x := fresh(true, none, 0); x.f.Rails = 3; return x }, func(x *fx) bool { return x.s.Hand && x.s.Turn == 1 }},
		{"break with no contact is a foul", func() *fx { x := fresh(true, none, 0); x.f.First, x.f.Rail, x.f.Rails = -1, false, 0; return x }, func(x *fx) bool { return x.s.Hand && x.s.Turn == 1 }},
		{"legal pot on the break keeps the turn, table stays open", func() *fx { x := fresh(true, none, 0); x.f.Rails = 1; x.f.Pots = []int{3}; return x }, func(x *fx) bool { return !x.s.Hand && x.s.Turn == 0 && x.s.Groups == none }},
		{"scratch on the break loses the turn, no groups", func() *fx { x := fresh(true, none, 0); x.f.Rails = 1; x.f.Pots = []int{3, 0}; return x }, func(x *fx) bool { return x.s.Hand && x.s.Turn == 1 && x.s.Groups == none }},
		{"legal 8 on the break is respotted without a result", func() *fx { x := fresh(true, none, 0); x.f.Pots = []int{8}; return x }, func(x *fx) bool { return x.s.Winner == -1 && !x.s.Hand && x.s.Turn == 0 }},
		{"8 plus scratch on the break respots and fouls", func() *fx { x := fresh(true, none, 0); x.f.Pots = []int{8, 0}; return x }, func(x *fx) bool { return x.s.Winner == -1 && x.s.Hand && x.s.Turn == 1 }},
		{"hitting the 8 first on an open table is a foul", func() *fx { x := fresh(false, none, 0); x.f.First = 8; return x }, func(x *fx) bool { return x.s.Hand && x.s.Turn == 1 }},
		{"first potted ball assigns groups (stripe first)", func() *fx { x := fresh(false, none, 0); x.f.First = 3; x.f.Pots = []int{10, 3}; return x }, func(x *fx) bool { return x.s.Groups == [2]int{2, 1} && x.s.Turn == 0 }},
		{"scratch pot does not assign groups", func() *fx { x := fresh(false, none, 0); x.f.First = 3; x.f.Pots = []int{3, 0}; return x }, func(x *fx) bool { return x.s.Groups == none && x.s.Hand }},
		{"8 pocketed on an open table loses", func() *fx { x := fresh(false, none, 0); x.f.Pots = []int{8}; return x }, func(x *fx) bool { return x.s.Winner == 1 }},
		{"potting only the opponent's ball passes the turn without a foul", func() *fx { x := fresh(false, [2]int{1, 2}, 0); x.f.First = 3; x.f.Pots = []int{12}; return x }, func(x *fx) bool { return x.s.Turn == 1 && !x.s.Hand }},
		{"own ball plus opponent ball keeps the turn", func() *fx { x := fresh(false, [2]int{1, 2}, 0); x.f.First = 3; x.f.Pots = []int{3, 12}; return x }, func(x *fx) bool { return x.s.Turn == 0 && !x.s.Hand }},
		{"own ball plus scratch passes the turn with ball in hand", func() *fx { x := fresh(false, [2]int{1, 2}, 0); x.f.First = 3; x.f.Pots = []int{3, 0}; return x }, func(x *fx) bool { return x.s.Turn == 1 && x.s.Hand }},
		{"no rail after contact and no pot is a foul", func() *fx { x := fresh(false, [2]int{1, 2}, 0); x.f.First = 3; x.f.Rail = false; return x }, func(x *fx) bool { return x.s.Turn == 1 && x.s.Hand }},
		{"called eight in the called pocket wins", func() *fx {
			x := fresh(false, [2]int{1, 2}, 0)
			x.f.OnBlack, x.f.First, x.f.Called, x.f.Pots = true, 8, 3, []int{8}
			x.f.Hole[8] = 3
			return x
		}, func(x *fx) bool { return x.s.Winner == 0 }},
		{"eight after hitting another ball first loses", func() *fx {
			x := fresh(false, [2]int{1, 2}, 0)
			x.f.OnBlack, x.f.First, x.f.Called, x.f.Pots = true, 3, 3, []int{8}
			x.f.Hole[8] = 3
			return x
		}, func(x *fx) bool { return x.s.Winner == 1 }},
		{"eight before the group is cleared loses", func() *fx {
			x := fresh(false, [2]int{1, 2}, 0)
			x.f.First, x.f.Pots = 8, []int{8}
			x.f.Hole[8] = 3
			return x
		}, func(x *fx) bool { return x.s.Winner == 1 }},
		{"missing the called eight just passes the turn", func() *fx {
			x := fresh(false, [2]int{1, 2}, 0)
			x.f.OnBlack, x.f.First, x.f.Called = true, 8, 3
			return x
		}, func(x *fx) bool { return x.s.Winner == -1 && x.s.Turn == 1 && !x.s.Hand }},
		{"called eight in the wrong pocket loses", func() *fx {
			x := fresh(false, [2]int{1, 2}, 0)
			x.f.OnBlack, x.f.First, x.f.Called, x.f.Pots = true, 8, 4, []int{8}
			x.f.Hole[8] = 3
			return x
		}, func(x *fx) bool { return x.s.Winner == 1 }},
		{"scratch on the eight loses", func() *fx {
			x := fresh(false, [2]int{1, 2}, 0)
			x.f.OnBlack, x.f.First, x.f.Called, x.f.Pots = true, 8, 3, []int{8, 0}
			x.f.Hole[8] = 3
			return x
		}, func(x *fx) bool { return x.s.Winner == 1 }},
		{"player 2 wins when player 1 pots the 8 early", func() *fx { x := fresh(false, [2]int{1, 2}, 1); x.f.First, x.f.Pots = 12, []int{8}; return x }, func(x *fx) bool { return x.s.Winner == 0 }},
	}
	for _, c := range cases {
		x := c.setup()
		x.run()
		if !c.check(x) {
			t.Errorf("%s: state %+v", c.name, x.s)
		}
	}
}

func TestRespotFlag(t *testing.T) {
	x := fresh(true, [2]int{}, 0)
	x.f.Pots = []int{8}
	if o := x.run(); !o.Respot8 {
		t.Fatal("8 on the break must be respotted")
	}
	y := fresh(false, [2]int{1, 2}, 0)
	y.f.Pots = []int{3}
	y.f.First = 3
	if o := y.run(); o.Respot8 || !o.Keep {
		t.Fatalf("plain pot: %+v", o)
	}
}

func TestCleared(t *testing.T) {
	pocket := map[int]int{}
	for i := 1; i < 8; i++ {
		pocket[i] = 0
	}
	look := func(b int) int {
		if p, ok := pocket[b]; ok {
			return p
		}
		return -1
	}
	s := State{Groups: [2]int{1, 2}}
	if !Cleared(s, look) {
		t.Fatal("balls 1-7 down should clear solids")
	}
	delete(pocket, 5)
	if Cleared(s, look) {
		t.Fatal("ball 5 is still up")
	}
	if Cleared(State{}, look) {
		t.Fatal("open table is never cleared")
	}
}
