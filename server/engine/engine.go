// Package engine wraps the shared C++ pool engine (physics/pool.cpp) through cgo.
// A Table is one simulated table and is not safe for concurrent use.
package engine

/*
#cgo CXXFLAGS: -std=c++20 -O2 -fno-fast-math
#cgo LDFLAGS: -lstdc++
#include "pool.h"
*/
import "C"

import (
	"fmt"
	"math"
)

// ExpectedReplay is the replay digest of the simulation version the server is bound to. Update it, and the version, together
// with every replay-affecting engine change (see docs/milestone.md).
const (
	ExpectedVersion = 10
	ExpectedReplay  = "9385aa2e0f1c1817"
)

type Table struct{ p *C.Pool }

func New() *Table {
	t := &Table{p: C.pool_create()}
	C.pool_rack(t.p)
	return t
}

func (t *Table) Close() {
	if t.p != nil {
		C.pool_free(t.p)
		t.p = nil
	}
}

func (t *Table) Rack()        { C.pool_rack(t.p) }
func (t *Table) Step()        { C.pool_step(t.p) }
func (t *Table) Moving() bool { return C.pool_read(t.p, 3, 0) != 0 }

func (t *Table) Strike(angle, power, spin, vert float64) bool {
	return C.pool_strike_ex(t.p, C.double(angle), C.double(power), C.double(spin), C.double(vert)) != 0
}
func (t *Table) Place(x, y float64) bool { return C.pool_place(t.p, C.double(x), C.double(y)) != 0 }
func (t *Table) RespotEight() bool       { return C.pool_respot_eight(t.p) != 0 }

// SetBall puts a ball at rest on the cloth (9-ball rack and respot); Remove takes it off the table (reported in pocket 0).
func (t *Table) SetBall(id int, x, y float64) bool {
	return C.pool_set_ball(t.p, C.int(id), C.double(x), C.double(y), 0, 0) != 0
}
func (t *Table) Remove(id int) bool { return C.pool_remove(t.p, C.int(id)) != 0 }
func (t *Table) Read(field, ball int) float64 {
	return float64(C.pool_read(t.p, C.int(field), C.int(ball)))
}
func (t *Table) X(i int) float64  { return t.Read(0, i) }
func (t *Table) Y(i int) float64  { return t.Read(1, i) }
func (t *Table) Pocket(i int) int { return int(t.Read(2, i)) }

// ShotPower is the engine's own power rule for a computer player (see physics/pool.cpp: pool_shot_power).
func ShotPower(cueToGhost, objectToPocket, alignment float64) float64 {
	return float64(C.pool_shot_power(C.double(cueToGhost), C.double(objectToPocket), C.double(alignment)))
}

func Version() int { return int(C.pool_version()) }

// ReplayDigest runs the fixed replay shared with the native tests, CI traces and the phone's debug overlay.
func ReplayDigest() string {
	var out [4]C.double
	return fmt.Sprintf("%016x", uint64(C.pool_replay_digest(&out[0])))
}

// Digest is an FNV-1a hash over the exact bits of x, y and pocket of all sixteen balls: two tables with equal digests are
// bit-identical on the cloth.
func (t *Table) Digest() string {
	h := uint64(1469598103934665603)
	for i := 0; i < 16; i++ {
		for f := 0; f < 3; f++ {
			h = (h ^ math.Float64bits(t.Read(f, i))) * 1099511628211
		}
	}
	return fmt.Sprintf("%016x", h)
}
