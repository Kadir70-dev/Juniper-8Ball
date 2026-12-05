package proto

import (
	"errors"
	"fmt"
	"math"

	"google.golang.org/protobuf/encoding/protowire"

	"juniper/server/game"
)

// Version is the protocol version carried in every Envelope (see juniper.proto).
const Version = 1

const (
	CodeBadVersion = "unsupported_version"
)

// Field numbers of Envelope.body.
const (
	fJoin, fRejoin, fShot, fRematch, fResign       = 10, 11, 12, 13, 14
	fJoined, fStart, fResult, fError, fPeer, fSync = 20, 21, 22, 23, 24, 25
	fClock, fTimeout, fGameOver, fRematchState     = 26, 27, 28, 29
	fChat, fChatSeen                               = 15, 30
)

type enc struct{ b []byte }

func (e *enc) tag(f protowire.Number, t protowire.Type) { e.b = protowire.AppendTag(e.b, f, t) }
func (e *enc) u(f protowire.Number, v uint64) {
	if v != 0 {
		e.tag(f, protowire.VarintType)
		e.b = protowire.AppendVarint(e.b, v)
	}
}
func (e *enc) s(f protowire.Number, v int64) {
	if v != 0 {
		e.tag(f, protowire.VarintType)
		e.b = protowire.AppendVarint(e.b, protowire.EncodeZigZag(v))
	}
}
func (e *enc) bl(f protowire.Number, v bool) {
	if v {
		e.u(f, 1)
	}
}
func (e *enc) d(f protowire.Number, v float64) {
	if math.Float64bits(v) != 0 {
		e.tag(f, protowire.Fixed64Type)
		e.b = protowire.AppendFixed64(e.b, math.Float64bits(v))
	}
}
func (e *enc) str(f protowire.Number, v string) {
	if v != "" {
		e.tag(f, protowire.BytesType)
		e.b = protowire.AppendString(e.b, v)
	}
}
func (e *enc) strAlways(f protowire.Number, v string) { // repeated string elements keep empty entries
	e.tag(f, protowire.BytesType)
	e.b = protowire.AppendString(e.b, v)
}
func (e *enc) sub(f protowire.Number, b []byte) {
	e.tag(f, protowire.BytesType)
	e.b = protowire.AppendBytes(e.b, b)
}
func (e *enc) packed(f protowire.Number, vs []int) {
	if len(vs) == 0 {
		return
	}
	var p []byte
	for _, v := range vs {
		p = protowire.AppendVarint(p, uint64(v))
	}
	e.sub(f, p)
}

func encInput(in game.ShotInput) []byte {
	var e enc
	e.d(1, in.Angle)
	e.d(2, in.Power)
	e.d(3, in.Spin)
	e.d(4, in.Vert)
	e.s(5, int64(in.Called))
	if in.Place != nil {
		e.bl(6, true)
		e.d(7, in.Place[0])
		e.d(8, in.Place[1])
	}
	return e.b
}

func encResult(r *game.Result) []byte {
	var e enc
	e.u(1, uint64(r.Seq))
	e.u(2, uint64(r.Seat))
	e.sub(3, encInput(r.Input))
	e.packed(4, r.Pots)
	e.s(5, int64(r.First))
	e.bl(6, r.Foul)
	e.str(7, r.Why)
	e.bl(8, r.Respot8)
	e.u(9, uint64(r.Turn))
	e.packed(10, r.Groups[:])
	e.bl(11, r.Hand)
	e.s(12, int64(r.Winner))
	e.str(13, r.Digest)
	for _, b := range r.Balls {
		var be enc
		be.d(1, b[0])
		be.d(2, b[1])
		be.s(3, int64(b[2]))
		e.sub(14, be.b)
	}
	e.bl(15, r.Respot9)
	return e.b
}

func encState(s *StateView) []byte {
	var e enc
	e.u(1, uint64(s.Turn))
	e.bl(2, s.Hand)
	e.bl(3, s.OnBlack)
	e.bl(4, s.Opening)
	e.packed(5, s.Groups[:])
	e.s(6, int64(s.Winner))
	e.u(7, uint64(s.Seq))
	e.u(8, uint64(s.Game))
	return e.b
}

// MarshalPB encodes one message as a version-1 Envelope.
func MarshalPB(m Msg) ([]byte, error) {
	var body enc
	var field protowire.Number
	switch m.T {
	case "join":
		field = fJoin
		body.str(1, m.Room)
		body.str(2, m.Name)
		body.u(3, uint64(m.Game))
	case "rejoin":
		field = fRejoin
		body.str(1, m.Room)
		body.str(2, m.Token)
	case "shot":
		field = fShot
		body.u(1, uint64(m.Seq))
		if m.Shot != nil {
			body.sub(2, encInput(*m.Shot))
		}
	case "joined":
		field = fJoined
		body.str(1, m.Room)
		body.u(2, uint64(m.Seat))
		body.str(3, m.Token)
		for _, p := range m.Players {
			body.strAlways(4, p)
		}
		body.str(5, m.Digest)
		body.u(6, uint64(m.Sim))
	case "start":
		field = fStart
		body.str(1, m.Room)
		for _, p := range m.Players {
			body.strAlways(2, p)
		}
		body.str(3, m.Digest)
		body.u(4, uint64(m.Sim))
		if m.State != nil {
			body.sub(5, encState(m.State))
		}
	case "result":
		field = fResult
		if m.Result != nil {
			body.sub(1, encResult(m.Result))
		}
		if m.State != nil {
			body.sub(2, encState(m.State))
		}
	case "error":
		field = fError
		body.str(1, m.Code)
		body.str(2, m.Text)
		body.u(3, uint64(m.Seq))
	case "rematch":
		field = fRematch
	case "resign":
		field = fResign
	case "clock":
		field = fClock
		body.u(1, uint64(m.Seat))
		body.u(2, uint64(m.Secs))
	case "timeout":
		field = fTimeout
		body.u(1, uint64(m.Seat))
		if m.State != nil {
			body.sub(2, encState(m.State))
		}
	case "gameover":
		field = fGameOver
		if m.State != nil {
			body.sub(1, encState(m.State))
		}
		body.str(2, m.Text)
	case "chat":
		field = fChat
		body.u(1, uint64(m.Phrase))
	case "chat_seen":
		field = fChatSeen
		body.u(1, uint64(m.Seat))
		body.u(2, uint64(m.Phrase))
	case "rematch_state":
		field = fRematchState
		body.bl(1, m.Ready[0])
		body.bl(2, m.Ready[1])
	case "peer":
		field = fPeer
		body.u(1, uint64(m.Seat))
		body.bl(2, m.Online)
	case "sync":
		field = fSync
		body.str(1, m.Room)
		body.u(2, uint64(m.Seat))
		for _, p := range m.Players {
			body.strAlways(3, p)
		}
		body.str(4, m.Digest)
		body.u(5, uint64(m.Sim))
		if m.State != nil {
			body.sub(6, encState(m.State))
		}
		for i := range m.History {
			body.sub(7, encResult(&m.History[i]))
		}
	default:
		return nil, fmt.Errorf("cannot encode message type %q", m.T)
	}
	var env enc
	env.u(1, Version)
	env.sub(field, body.b)
	return env.b, nil
}

// each calls fn for every field of a message; fixed64 values arrive in v, length-delimited ones in bs.
func each(b []byte, fn func(n protowire.Number, t protowire.Type, v uint64, bs []byte) error) error {
	for len(b) > 0 {
		n, t, k := protowire.ConsumeTag(b)
		if k < 0 {
			return protowire.ParseError(k)
		}
		b = b[k:]
		var v uint64
		var bs []byte
		switch t {
		case protowire.VarintType:
			v, k = protowire.ConsumeVarint(b)
		case protowire.Fixed64Type:
			v, k = protowire.ConsumeFixed64(b)
		case protowire.BytesType:
			bs, k = protowire.ConsumeBytes(b)
		default:
			k = protowire.ConsumeFieldValue(n, t, b) // unknown wire types are skipped, not fatal
		}
		if k < 0 {
			return protowire.ParseError(k)
		}
		b = b[k:]
		if err := fn(n, t, v, bs); err != nil {
			return err
		}
	}
	return nil
}

func unpack(t protowire.Type, v uint64, bs []byte, into *[]int) error {
	if t == protowire.VarintType { // an unpacked element is also valid proto3
		*into = append(*into, int(v))
		return nil
	}
	for len(bs) > 0 {
		x, k := protowire.ConsumeVarint(bs)
		if k < 0 {
			return protowire.ParseError(k)
		}
		*into = append(*into, int(x))
		bs = bs[k:]
	}
	return nil
}

func zz(v uint64) int      { return int(protowire.DecodeZigZag(v)) }
func dbl(v uint64) float64 { return math.Float64frombits(v) }

func decInput(b []byte) (in game.ShotInput, err error) {
	var place [2]float64
	var has bool
	err = each(b, func(n protowire.Number, t protowire.Type, v uint64, bs []byte) error {
		switch n {
		case 1:
			in.Angle = dbl(v)
		case 2:
			in.Power = dbl(v)
		case 3:
			in.Spin = dbl(v)
		case 4:
			in.Vert = dbl(v)
		case 5:
			in.Called = zz(v)
		case 6:
			has = v != 0
		case 7:
			place[0] = dbl(v)
		case 8:
			place[1] = dbl(v)
		}
		return nil
	})
	if has {
		in.Place = &place
	}
	return
}

func decResult(b []byte) (r game.Result, err error) {
	var groups []int
	var pots []int
	nb := 0
	r.Pots = []int{}
	err = each(b, func(n protowire.Number, t protowire.Type, v uint64, bs []byte) error {
		var e error
		switch n {
		case 1:
			r.Seq = int(v)
		case 2:
			r.Seat = int(v)
		case 3:
			r.Input, e = decInput(bs)
		case 4:
			e = unpack(t, v, bs, &pots)
		case 5:
			r.First = zz(v)
		case 6:
			r.Foul = v != 0
		case 7:
			r.Why = string(bs)
		case 8:
			r.Respot8 = v != 0
		case 15:
			r.Respot9 = v != 0
		case 9:
			r.Turn = int(v)
		case 10:
			e = unpack(t, v, bs, &groups)
		case 11:
			r.Hand = v != 0
		case 12:
			r.Winner = zz(v)
		case 13:
			r.Digest = string(bs)
		case 14:
			var ball [3]float64
			e = each(bs, func(n protowire.Number, _ protowire.Type, v uint64, _ []byte) error {
				switch n {
				case 1:
					ball[0] = dbl(v)
				case 2:
					ball[1] = dbl(v)
				case 3:
					ball[2] = float64(zz(v))
				}
				return nil
			})
			if nb < len(r.Balls) {
				r.Balls[nb] = ball
				nb++
			}
		}
		return e
	})
	if pots != nil {
		r.Pots = pots
	}
	copy(r.Groups[:], groups)
	return
}

func decState(b []byte) (*StateView, error) {
	s := &StateView{}
	var groups []int
	err := each(b, func(n protowire.Number, t protowire.Type, v uint64, bs []byte) error {
		switch n {
		case 1:
			s.Turn = int(v)
		case 2:
			s.Hand = v != 0
		case 3:
			s.OnBlack = v != 0
		case 4:
			s.Opening = v != 0
		case 5:
			return unpack(t, v, bs, &groups)
		case 6:
			s.Winner = zz(v)
		case 7:
			s.Seq = int(v)
		case 8:
			s.Game = int(v)
		}
		return nil
	})
	copy(s.Groups[:], groups)
	return s, err
}

func setPlayers(p *[2]string, n *int, s string) {
	if *n < 2 {
		p[*n] = s
	}
	*n++
}

var errEmpty = errors.New("envelope has no message body")

// UnmarshalPB decodes one Envelope. A version other than Version returns ErrVersion.
func UnmarshalPB(b []byte) (Msg, error) {
	var m Msg
	var version uint64
	var haveBody bool
	err := each(b, func(n protowire.Number, t protowire.Type, v uint64, bs []byte) error {
		if n == 1 {
			version = v
			return nil
		}
		if n >= 10 && t == protowire.BytesType {
			haveBody = true
			// The body is a oneof: a later known body replaces an earlier one entirely and never merges with it (found by
			// fuzzing); an unknown future body number leaves the message alone (forward compatibility).
			var next Msg
			err := decBody(&next, n, bs)
			if next.T != "" {
				m = next
			}
			return err
		}
		return nil // unknown fields are ignored for forward compatibility
	})
	if err != nil {
		return Msg{}, err
	}
	if version != Version {
		return Msg{T: "badversion", Seq: int(version)}, ErrVersion
	}
	if !haveBody {
		return Msg{}, errEmpty
	}
	return m, nil
}

// ErrVersion reports an Envelope whose version is not Version.
var ErrVersion = errors.New("unsupported protocol version")

func decBody(m *Msg, field protowire.Number, b []byte) error {
	np := 0
	switch field {
	case fJoin:
		m.T = "join"
	case fRejoin:
		m.T = "rejoin"
	case fShot:
		m.T = "shot"
	case fJoined:
		m.T = "joined"
	case fStart:
		m.T = "start"
	case fResult:
		m.T = "result"
	case fError:
		m.T = "error"
	case fRematch:
		m.T = "rematch"
	case fResign:
		m.T = "resign"
	case fClock:
		m.T = "clock"
	case fTimeout:
		m.T = "timeout"
	case fGameOver:
		m.T = "gameover"
	case fRematchState:
		m.T = "rematch_state"
	case fChat:
		m.T = "chat"
	case fChatSeen:
		m.T = "chat_seen"
	case fPeer:
		m.T = "peer"
	case fSync:
		m.T = "sync"
	default:
		return nil
	}
	return each(b, func(n protowire.Number, t protowire.Type, v uint64, bs []byte) error {
		var e error
		switch m.T {
		case "join":
			switch n {
			case 1:
				m.Room = string(bs)
			case 2:
				m.Name = string(bs)
			case 3:
				m.Game = int(v)
			}
		case "rejoin":
			switch n {
			case 1:
				m.Room = string(bs)
			case 2:
				m.Token = string(bs)
			}
		case "shot":
			switch n {
			case 1:
				m.Seq = int(v)
			case 2:
				var in game.ShotInput
				in, e = decInput(bs)
				m.Shot = &in
			}
		case "joined":
			switch n {
			case 1:
				m.Room = string(bs)
			case 2:
				m.Seat = int(v)
			case 3:
				m.Token = string(bs)
			case 4:
				setPlayers(&m.Players, &np, string(bs))
			case 5:
				m.Digest = string(bs)
			case 6:
				m.Sim = int(v)
			}
		case "start":
			switch n {
			case 1:
				m.Room = string(bs)
			case 2:
				setPlayers(&m.Players, &np, string(bs))
			case 3:
				m.Digest = string(bs)
			case 4:
				m.Sim = int(v)
			case 5:
				m.State, e = decState(bs)
				m.Online = true
			}
		case "result":
			switch n {
			case 1:
				var r game.Result
				r, e = decResult(bs)
				m.Result = &r
				m.Seq, m.Seat, m.Digest = r.Seq, r.Seat, r.Digest
			case 2:
				m.State, e = decState(bs)
			}
		case "error":
			switch n {
			case 1:
				m.Code = string(bs)
			case 2:
				m.Text = string(bs)
			case 3:
				m.Seq = int(v)
			}
		case "peer":
			switch n {
			case 1:
				m.Seat = int(v)
			case 2:
				m.Online = v != 0
			}
		case "clock":
			switch n {
			case 1:
				m.Seat = int(v)
			case 2:
				m.Secs = int(v)
			}
		case "timeout":
			switch n {
			case 1:
				m.Seat = int(v)
			case 2:
				m.State, e = decState(bs)
			}
		case "gameover":
			switch n {
			case 1:
				m.State, e = decState(bs)
			case 2:
				m.Text = string(bs)
			}
		case "chat":
			if n == 1 {
				m.Phrase = int(v)
			}
		case "chat_seen":
			switch n {
			case 1:
				m.Seat = int(v)
			case 2:
				m.Phrase = int(v)
			}
		case "rematch_state":
			switch n {
			case 1:
				m.Ready[0] = v != 0
			case 2:
				m.Ready[1] = v != 0
			}
		case "sync":
			switch n {
			case 1:
				m.Room = string(bs)
			case 2:
				m.Seat = int(v)
			case 3:
				setPlayers(&m.Players, &np, string(bs))
			case 4:
				m.Digest = string(bs)
			case 5:
				m.Sim = int(v)
			case 6:
				m.State, e = decState(bs)
			case 7:
				var r game.Result
				r, e = decResult(bs)
				m.History = append(m.History, r)
			}
		}
		return e
	})
}
