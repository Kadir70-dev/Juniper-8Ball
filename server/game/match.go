package game

import (
	"fmt"
	"math"

	"juniper/server/engine"
)

// Error codes sent to clients. A rejected input never changes the table or the turn.
const (
	ErrGameOver       = "game_over"
	ErrDuplicate      = "duplicate_seq" // seq already applied
	ErrFuture         = "future_seq"    // seq skips ahead
	ErrNotYourTurn    = "not_your_turn"
	ErrBadInput       = "bad_input"
	ErrNeedPlacement  = "placement_required" // ball in hand and no placement given
	ErrBadPlacement   = "bad_placement"      // placement blocked, or given without ball in hand
	ErrCalledRequired = "call_required"      // shooting the 8 needs a called pocket
)

type Error struct{ Code, Msg string }

func (e *Error) Error() string { return e.Code + ": " + e.Msg }
func fail(code, format string, a ...any) *Error {
	return &Error{code, fmt.Sprintf(format, a...)}
}

// ShotInput is everything a client sends for one shot.
type ShotInput struct {
	Angle  float64     `json:"angle"`
	Power  float64     `json:"power"`
	Spin   float64     `json:"spin"`
	Vert   float64     `json:"vert"`
	Called int         `json:"called"`          // pocket (0-5) for the 8, -1 otherwise
	Place  *[2]float64 `json:"place,omitempty"` // cue ball placement when the shooter has ball in hand
}

// Result is the authoritative record of an accepted shot. Clients replay Input on their own engine and compare Digest.
type Result struct {
	Seq     int            `json:"seq"`
	Seat    int            `json:"seat"`
	Input   ShotInput      `json:"input"`
	Pots    []int          `json:"pots"`
	First   int            `json:"first"`
	Foul    bool           `json:"foul"`
	Why     string         `json:"why,omitempty"`
	Respot8 bool           `json:"respot8,omitempty"`
	Respot9 bool           `json:"respot9,omitempty"`
	Turn    int            `json:"turn"`
	Groups  [2]int         `json:"groups"`
	Hand    bool           `json:"hand"`
	Winner  int            `json:"winner"`
	Digest  string         `json:"digest"`
	Balls   [16][3]float64 `json:"balls"`
}

// Match is one rack between two seats. The server owns it; all methods are single-threaded (the room locks around them).
type Match struct {
	table   *engine.Table
	state   State
	history []Result
	game    int // 8 or 9
	breaker int
	log     []Entry // every accepted shot and every timeout, in order: what Verify replays
}

func NewMatch() *Match {
	return &Match{table: engine.New(), state: State{Opening: true, Winner: -1}, game: 8}
}

// NewGame starts a rack of the given game (8 or 9) with the given seat breaking.
func NewGame(gameType, breaker int) *Match {
	m := NewMatchFor(breaker)
	if gameType == 9 {
		m.game = 9
		RackNine(m.table)
	}
	return m
}

// RackNine turns a freshly racked table into a 9-ball rack: 10-15 off the table, 1-9 in the diamond.
func RackNine(t *engine.Table) {
	for i := NineBalls + 1; i < 16; i++ {
		t.Remove(i)
	}
	for _, b := range NineRack() {
		t.SetBall(b.Ball, b.X, b.Y)
	}
}

// RespotNine puts the 9 back on the long string after a foul (see NineRespotSpot).
func RespotNine(t *engine.Table) {
	var occupied [][2]float64
	for i := 0; i < 16; i++ {
		if i != 9 && t.Pocket(i) < 0 {
			occupied = append(occupied, [2]float64{t.X(i), t.Y(i)})
		}
	}
	if x, y, ok := NineRespotSpot(occupied); ok {
		t.SetBall(9, x, y)
	}
}

// Game is 8 or 9.
func (m *Match) Game() int { return m.game }

// NewMatchFor starts a rack with the given seat breaking (rematches alternate the break).
func NewMatchFor(breaker int) *Match {
	m := NewMatch()
	m.state.Turn = breaker & 1
	m.breaker = breaker & 1
	return m
}

// Timeout is the shot clock running out for the seat to shoot: the turn passes and the opponent gets ball in hand. The table
// is untouched and no history entry is made, so shot numbers and replay digests are unaffected.
func (m *Match) Timeout() *Error {
	if m.state.Winner >= 0 {
		return fail(ErrGameOver, "the rack is finished")
	}
	m.log = append(m.log, Entry{Timeout: true, Seat: m.state.Turn})
	m.state.Turn = 1 - m.state.Turn
	m.state.Hand = true
	return nil
}

// End finishes the rack for a reason outside the table (resignation, abandonment, repeated timeouts).
func (m *Match) End(winner int) {
	if m.state.Winner < 0 {
		m.state.Winner = winner & 1
	}
}

func (m *Match) Close()            { m.table.Close() }
func (m *Match) State() State      { return m.state }
func (m *Match) Seq() int          { return len(m.history) }
func (m *Match) Digest() string    { return m.table.Digest() }
func (m *Match) History() []Result { return append([]Result(nil), m.history...) }
func (m *Match) Balls() (b [16][3]float64) {
	for i := 0; i < 16; i++ {
		b[i] = [3]float64{m.table.X(i), m.table.Y(i), m.table.Read(2, i)}
	}
	return
}

func finite(v ...float64) bool {
	for _, x := range v {
		if math.IsNaN(x) || math.IsInf(x, 0) {
			return false
		}
	}
	return true
}

func (m *Match) onBlack() bool {
	if m.game == 9 {
		return false
	}
	return Cleared(m.state, func(b int) int { return m.table.Pocket(b) })
}

// OnBlack tells the shooter whether the next shot must call a pocket for the 8.
func (m *Match) OnBlack() bool { return m.onBlack() }

// Apply validates and plays one shot for seat. Validation order: rack finished, sequence number (a repeated or stale
// number is a duplicate and is never replayed), turn, then the shot itself.
func (m *Match) Apply(seat, seq int, in ShotInput) (*Result, *Error) {
	s := &m.state
	switch {
	case s.Winner >= 0:
		return nil, fail(ErrGameOver, "the rack is finished")
	case seq < len(m.history):
		return nil, fail(ErrDuplicate, "shot %d was already played (next is %d)", seq, len(m.history))
	case seq > len(m.history):
		return nil, fail(ErrFuture, "shot %d is ahead of %d", seq, len(m.history))
	case seat != s.Turn:
		return nil, fail(ErrNotYourTurn, "seat %d tried to shoot on seat %d's turn", seat, s.Turn)
	}
	if !finite(in.Angle, in.Power, in.Spin, in.Vert) || in.Power <= 0 || in.Power > 1 || math.Abs(in.Spin) > 1 || math.Abs(in.Vert) > 1 {
		return nil, fail(ErrBadInput, "angle, power, spin or vert out of range")
	}
	black := m.onBlack()
	called := -1
	if black {
		if in.Called < 0 || in.Called > 5 {
			return nil, fail(ErrCalledRequired, "call a pocket (0-5) for the 8")
		}
		called = in.Called
	}
	switch {
	case s.Hand && in.Place == nil:
		return nil, fail(ErrNeedPlacement, "ball in hand: place the cue ball")
	case !s.Hand && in.Place != nil:
		return nil, fail(ErrBadPlacement, "placement is only allowed with ball in hand")
	case s.Hand:
		if !finite(in.Place[0], in.Place[1]) || !m.table.Place(in.Place[0], in.Place[1]) {
			return nil, fail(ErrBadPlacement, "cue ball cannot be placed there")
		}
	}
	if !m.table.Strike(in.Angle, in.Power, in.Spin, in.Vert) {
		return nil, fail(ErrBadInput, "engine refused the shot")
	}
	in.Called = called
	var seen [16]int
	for i := range seen {
		seen[i] = -1
	}
	// Pockets before the shot; pots are the balls whose pocket changes while the table runs.
	var pots []int
	for i := 0; i < 16; i++ {
		seen[i] = m.table.Pocket(i)
	}
	for n := 0; n < 20000 && m.table.Moving(); n++ {
		m.table.Step()
		for i := 0; i < 16; i++ {
			if seen[i] < 0 && m.table.Pocket(i) >= 0 {
				pots = append(pots, i)
				seen[i] = m.table.Pocket(i)
			}
		}
	}
	f := Facts{First: int(m.table.Read(4, 0)), Rail: m.table.Read(5, 0) != 0, Rails: int(m.table.Read(6, 0)), Pots: pots, OnBlack: black, Called: called}
	for i := 0; i < 16; i++ {
		f.Hole[i] = m.table.Pocket(i)
	}
	shooter := s.Turn
	var out Outcome
	respot9 := false
	if m.game == 9 {
		ns := NineState{Turn: s.Turn, Opening: s.Opening, Hand: s.Hand, Winner: s.Winner}
		o := ResolveNine(&ns, f)
		s.Turn, s.Opening, s.Hand, s.Winner = ns.Turn, ns.Opening, ns.Hand, ns.Winner
		out = Outcome{Foul: o.Foul, Why: o.Why, Keep: o.Keep}
		if o.Respot9 {
			respot9 = true
			RespotNine(m.table)
		}
	} else {
		out = Resolve(s, f)
		if out.Respot8 {
			m.table.RespotEight()
		}
	}
	r := Result{Seq: len(m.history), Seat: shooter, Input: in, Pots: append([]int{}, pots...), First: f.First, Foul: out.Foul, Why: out.Why,
		Respot8: out.Respot8, Respot9: respot9, Turn: s.Turn, Groups: s.Groups, Hand: s.Hand, Winner: s.Winner, Digest: m.table.Digest(), Balls: m.Balls()}
	if r.Pots == nil {
		r.Pots = []int{}
	}
	m.history = append(m.history, r)
	m.log = append(m.log, Entry{Seat: shooter, Seq: r.Seq, Input: in, Result: r})
	return &r, nil
}
