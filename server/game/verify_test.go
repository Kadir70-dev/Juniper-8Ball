package game

import (
	"math"
	"testing"
)

// playRack plays a rack with a simple deterministic shooter (aims at a ball on the table, places the cue ball when in
// hand) and one shot-clock timeout, then returns the match.
func playRack(t *testing.T, gameType int) *Match {
	m := NewGame(gameType, 0)
	seed := uint32(12345)
	rnd := func() float64 { seed = seed*1664525 + 1013904223; return float64(seed>>8) / float64(1<<24) }
	for step := 0; step < 300 && m.State().Winner < 0; step++ {
		if step == 7 {
			if err := m.Timeout(); err != nil {
				t.Fatal(err)
			}
			continue
		}
		in := ShotInput{Power: 0.35 + 0.6*rnd(), Spin: rnd() - 0.5, Called: -1}
		target := -1
		for i := 1; i < 16; i++ {
			if m.table.Pocket(i) < 0 && i != 8 {
				target = i
				break
			}
		}
		if target < 0 {
			target = 8
		}
		if m.OnBlack() {
			target, in.Called = 8, int(rnd()*6)
		}
		var cx, cy float64
		if m.State().Hand {
			for y := 50.0; y < 380 && in.Place == nil; y += 37 {
				for x := 60.0; x < 760; x += 41 {
					if m.table.Place(x, y) {
						in.Place = &[2]float64{x, y}
						break
					}
				}
			}
			cx, cy = in.Place[0], in.Place[1]
		} else {
			cx, cy = m.table.X(0), m.table.Y(0)
		}
		in.Angle = math.Atan2(m.table.Y(target)-cy, m.table.X(target)-cx) + (rnd()-0.5)*0.02
		if _, err := m.Apply(m.State().Turn, m.Seq(), in); err != nil {
			t.Fatalf("step %d: %v", step, err)
		}
	}
	if m.State().Winner < 0 {
		t.Fatal("rack did not finish")
	}
	return m
}

func TestVerifyAcceptsAnHonestRackAndCatchesTampering(t *testing.T) {
	for _, g := range []int{8, 9} {
		m := playRack(t, g)
		log := m.Log()
		if err := Verify(g, m.Breaker(), log); err != nil {
			t.Fatalf("%d-ball: honest rack rejected: %v", g, err)
		}
		t.Logf("%d-ball: %d steps verified, winner %d", g, len(log), m.State().Winner)
		cases := map[string]func(l []Entry){
			"power":   func(l []Entry) { l[3].Input.Power *= 0.9 },
			"digest":  func(l []Entry) { l[len(l)-1].Result.Digest = "0000000000000000" },
			"winner":  func(l []Entry) { l[len(l)-1].Result.Winner = 1 - l[len(l)-1].Result.Winner },
			"seat":    func(l []Entry) { l[2].Seat = 1 - l[2].Seat },
			"timeout": func(l []Entry) { l[7].Timeout = false },
		}
		for name, tamper := range cases {
			bad := append([]Entry(nil), log...)
			tamper(bad)
			if Verify(g, m.Breaker(), bad) == nil {
				t.Errorf("%d-ball: tampered %s was accepted", g, name)
			}
		}
		if Verify(17-g, m.Breaker(), log) == nil {
			t.Errorf("%d-ball record verified as the other game", g)
		}
		m.Close()
	}
}
