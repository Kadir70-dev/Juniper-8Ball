package client

import (
	"encoding/json"
	"fmt"
	"io"

	"juniper/server/game"
)

// TraceLine is the compact record of one accepted shot (the full ball positions are left out; the digest covers them).
type TraceLine struct {
	Client string         `json:"client"`
	Seq    int            `json:"seq"`
	Seat   int            `json:"seat"`
	Input  game.ShotInput `json:"input"`
	Pots   []int          `json:"pots"`
	First  int            `json:"first"`
	Foul   bool           `json:"foul"`
	Why    string         `json:"why,omitempty"`
	Turn   int            `json:"next_turn"`
	Groups [2]int         `json:"groups"`
	Winner int            `json:"winner"`
	Digest string         `json:"digest"`
}

// Play shoots on this client's turns and replays the opponent's, until the rack has a winner. Each accepted shot (both
// players') is written to trace as one JSON line. maxShots guards against a rack that never ends.
func (c *Client) Play(trace io.Writer, maxShots int) (*game.Result, error) {
	misses := 0
	for c.Final == nil {
		if c.Played >= maxShots {
			return nil, fmt.Errorf("no result after %d shots", maxShots)
		}
		var r *game.Result
		var err error
		if c.State.Turn == c.Seat {
			r, err = c.Shoot(c.ChooseShot(misses))
		} else {
			r, err = c.WaitResult()
		}
		if err != nil {
			return nil, err
		}
		if r.Seat == c.Seat {
			if len(r.Pots) == 0 || r.Foul {
				misses++
			} else {
				misses = 0
			}
		}
		if trace != nil {
			b, _ := json.Marshal(TraceLine{Client: c.Name, Seq: r.Seq, Seat: r.Seat, Input: r.Input, Pots: r.Pots, First: r.First,
				Foul: r.Foul, Why: r.Why, Turn: r.Turn, Groups: r.Groups, Winner: r.Winner, Digest: r.Digest})
			fmt.Fprintf(trace, "%s\n", b)
		}
	}
	return c.Final, nil
}
