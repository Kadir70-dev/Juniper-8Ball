package client

import (
	"math"

	"juniper/server/engine"
	"juniper/server/game"
)

var holes = [6][2]float64{{0, 0}, {400, 0}, {800, 0}, {800, 400}, {400, 400}, {0, 400}}

type vec struct{ x, y float64 }

func (a vec) sub(b vec) vec       { return vec{a.x - b.x, a.y - b.y} }
func (a vec) scale(k float64) vec { return vec{a.x * k, a.y * k} }
func (a vec) len() float64        { return math.Hypot(a.x, a.y) }
func (a vec) unit() vec {
	l := a.len()
	if l == 0 {
		return vec{1, 0}
	}
	return a.scale(1 / l)
}
func (a vec) dot(b vec) float64 { return a.x*b.x + a.y*b.y }

func (c *Client) pos(i int) vec { return vec{c.Table.X(i), c.Table.Y(i)} }

// distToSegment is the distance from p to the segment a-b.
func distToSegment(p, a, b vec) float64 {
	ab := b.sub(a)
	l2 := ab.dot(ab)
	t := 0.0
	if l2 > 0 {
		t = math.Max(0, math.Min(1, p.sub(a).dot(ab)/l2))
	}
	return p.sub(vec{a.x + ab.x*t, a.y + ab.y*t}).len()
}

func (c *Client) pathClear(a, b vec, ignore int) bool {
	for i := 1; i < 16; i++ {
		if i == ignore || c.Table.Pocket(i) >= 0 {
			continue
		}
		if distToSegment(c.pos(i), a, b) < 20.1 {
			return false
		}
	}
	return true
}

// ChooseShot is a deterministic, noise-free shooter modelled on the offline computer at its best level (Table.gd auto_shot):
// it scores every legal ball and pocket, prefers straight, unobstructed shots, and takes its power from the engine's
// pool_shot_power. It places the cue ball itself when it has ball in hand. attempt (0, 1, ...) widens the aim slightly on
// repeated failures so two copies of it cannot lock into one position.
func (c *Client) ChooseShot(attempt int) game.ShotInput {
	in := game.ShotInput{Called: -1}
	if c.State.Hand {
		placed := false
		for _, y := range []float64{202, 100, 300, 50, 350} {
			for x := 80.0; x < 750 && !placed; x += 55 {
				if c.Table.Place(x, y) {
					in.Place = &[2]float64{x, y}
					placed = true
				}
			}
			if placed {
				break
			}
		}
	}
	cue := c.pos(0)
	black := c.State.OnBlack
	best := math.Inf(-1)
	target, ball, pocket, bestBall := cue.sub(vec{-1, 0}), vec{}, -1, 0
	ballOn := -1
	if c.State.Game == 9 {
		for i := 1; i <= game.NineBalls; i++ {
			if c.Table.Pocket(i) < 0 {
				ballOn = i
				break
			}
		}
	}
	for i := 1; i < 16; i++ {
		if c.Table.Pocket(i) >= 0 {
			continue
		}
		if ballOn > 0 {
			if i != ballOn { // 9-ball: only the lowest ball is a legal first contact
				continue
			}
		} else if (i == 8) != black || (!black && c.State.Groups[c.State.Turn] != 0 && game.Kind(i) != c.State.Groups[c.State.Turn]) {
			continue
		}
		b := c.pos(i)
		for h := 0; h < 6; h++ {
			hole := vec{holes[h][0], holes[h][1]}
			dir := hole.sub(b).unit()
			ghost := b.sub(dir.scale(20))
			align := ghost.sub(cue).unit().dot(dir)
			score := align*4 - ghost.sub(cue).len()/1600 - hole.sub(b).len()/1000
			if !c.pathClear(cue, ghost, i) {
				score -= 8
			}
			if !c.pathClear(b, hole, i) {
				score -= 6
			}
			if score > best {
				best, target, ball, pocket, bestBall = score, ghost, b, h, i
			}
		}
	}
	aim := math.Atan2(target.y-cue.y, target.x-cue.x)
	if c.State.Opening {
		in.Power = .97
	} else if pocket >= 0 && bestBall > 0 {
		hole := vec{holes[pocket][0], holes[pocket][1]}
		align := target.sub(cue).unit().dot(hole.sub(ball).unit())
		in.Power = engine.ShotPower(target.sub(cue).len(), hole.sub(ball).len(), align)
	} else {
		in.Power = .5
	}
	if black && pocket >= 0 {
		in.Called = pocket
	}
	// Deterministic wobble after repeated failures.
	aim += float64(attempt%5) * 0.004 * float64(1-2*(attempt%2))
	// Round the aim to 1e-6 rad. Go's own math (Atan2, Hypot, fused multiply-add on arm64) can differ in the last bit between
	// architectures; the engine does not, so only this input generator needs the rounding for matches to be comparable.
	in.Angle = math.Round(aim*1e6) / 1e6
	return in
}
