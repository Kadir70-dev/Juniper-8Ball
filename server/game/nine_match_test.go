package game

import "testing"

func TestNineMatchRackIsDeterministicAndDiffersFromEightBall(t *testing.T) {
	a, b, e := NewGame(9, 0), NewGame(9, 0), NewGame(8, 0)
	defer a.Close()
	defer b.Close()
	defer e.Close()
	if a.Digest() != b.Digest() || a.Digest() == e.Digest() {
		t.Fatalf("9-ball racks %s %s, 8-ball %s", a.Digest(), b.Digest(), e.Digest())
	}
	if a.Game() != 9 || e.Game() != 8 || a.OnBlack() {
		t.Fatal("game type or on-black wrong")
	}
	for _, s := range NineRack() {
		if a.table.X(s.Ball) != s.X || a.table.Y(s.Ball) != s.Y {
			t.Fatalf("ball %d at %v,%v want %v,%v", s.Ball, a.table.X(s.Ball), a.table.Y(s.Ball), s.X, s.Y)
		}
	}
}

func TestRespotNineFindsAClearSpot(t *testing.T) {
	m := NewGame(9, 0)
	defer m.Close()
	m.table.Remove(9)
	RespotNine(m.table) // the 1 sits on the foot spot, so the 9 must move along the string
	x, y := m.table.X(9), m.table.Y(9)
	if m.table.Pocket(9) >= 0 || y != 200 || x == 560 {
		t.Fatalf("respotted 9 at %v,%v pocket %d", x, y, m.table.Pocket(9))
	}
	for i := 0; i < 9; i++ {
		dx, dy := m.table.X(i)-x, m.table.Y(i)-y
		if m.table.Pocket(i) < 0 && dx*dx+dy*dy < 20*20 {
			t.Fatalf("respotted 9 overlaps ball %d", i)
		}
	}
	if x2, _, _ := NineRespotSpot([][2]float64{{560, 200}}); x2 != 581 {
		t.Fatalf("first clear spot past the foot spot = %v, want 581", x2)
	}
}
