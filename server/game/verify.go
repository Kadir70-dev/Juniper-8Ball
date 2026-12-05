package game

import "fmt"

// Entry is one step of a rack as the server accepted it: a shot (with the server's own result) or a shot-clock timeout.
type Entry struct {
	Timeout bool
	Seat    int
	Seq     int
	Input   ShotInput
	Result  Result
}

// Log is every accepted shot and timeout of the rack, in order.
func (m *Match) Log() []Entry { return append([]Entry(nil), m.log...) }

// Breaker is the seat that broke this rack.
func (m *Match) Breaker() int { return m.breaker }

// Verify is the anti-cheat replay check run before a rack is rated: it rebuilds the rack on a fresh engine from the inputs
// alone and requires every step to give the recorded ruling and table digest. Clients never report outcomes, so a mismatch
// means the server's own record was altered or the engine is not deterministic; either way the rack must not be rated.
func Verify(gameType, breaker int, log []Entry) error {
	m := NewGame(gameType, breaker)
	defer m.Close()
	for i, e := range log {
		if e.Timeout {
			if e.Seat != m.state.Turn {
				return fmt.Errorf("step %d: timeout for seat %d on seat %d's turn", i, e.Seat, m.state.Turn)
			}
			if err := m.Timeout(); err != nil {
				return fmt.Errorf("step %d: %v", i, err)
			}
			continue
		}
		r, err := m.Apply(e.Seat, e.Seq, e.Input)
		if err != nil {
			return fmt.Errorf("step %d: replayed shot refused: %v", i, err)
		}
		w := e.Result
		if r.Digest != w.Digest || r.Foul != w.Foul || r.Why != w.Why || r.Turn != w.Turn || r.Hand != w.Hand ||
			r.Winner != w.Winner || r.Groups != w.Groups || r.Respot8 != w.Respot8 || r.Respot9 != w.Respot9 || fmt.Sprint(r.Pots) != fmt.Sprint(w.Pots) {
			return fmt.Errorf("step %d (shot %d): replay gives digest %s foul %v turn %d winner %d, record says %s %v %d %d",
				i, e.Seq, r.Digest, r.Foul, r.Turn, r.Winner, w.Digest, w.Foul, w.Turn, w.Winner)
		}
	}
	return nil
}
