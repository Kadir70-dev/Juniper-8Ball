// Package room is the authoritative online server: private rooms of two seats, one shared C++ engine per room. Clients only
// send intentions (join, rejoin, shot); the server validates turn, sequence and input, simulates, and broadcasts results.
package room

import (
	"bufio"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log"
	"net"
	"sync"

	"juniper/server/engine"
	"juniper/server/game"
	"juniper/server/proto"
)

type Server struct {
	mu    sync.Mutex
	ln    net.Listener
	rooms map[string]*Room
	Log   *log.Logger
	wg    sync.WaitGroup
}

// Listen starts a server. It refuses to start unless the engine it is linked against reproduces the bound replay digest.
func Listen(addr string, logger *log.Logger) (*Server, error) {
	if v := engine.Version(); v != engine.ExpectedVersion {
		return nil, fmt.Errorf("engine version %d, server bound to %d", v, engine.ExpectedVersion)
	}
	if d := engine.ReplayDigest(); d != engine.ExpectedReplay {
		return nil, fmt.Errorf("engine replay digest %s, server bound to %s", d, engine.ExpectedReplay)
	}
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return nil, err
	}
	if logger == nil {
		logger = log.New(discard{}, "", 0)
	}
	return &Server{ln: ln, rooms: map[string]*Room{}, Log: logger}, nil
}

type discard struct{}

func (discard) Write(p []byte) (int, error) { return len(p), nil }

func (s *Server) Addr() string { return s.ln.Addr().String() }

func (s *Server) Serve() {
	for {
		c, err := s.ln.Accept()
		if err != nil {
			return
		}
		s.wg.Add(1)
		go func() { defer s.wg.Done(); s.handle(c) }()
	}
}

func (s *Server) Close() {
	s.ln.Close()
	s.mu.Lock()
	for _, r := range s.rooms {
		r.closeAll()
	}
	s.mu.Unlock()
	s.wg.Wait()
	s.mu.Lock()
	for _, r := range s.rooms {
		r.match.Close()
	}
	s.rooms = map[string]*Room{}
	s.mu.Unlock()
}

// conn owns one TCP connection; writes go through a bounded queue so a slow client cannot stall a room.
type conn struct {
	c      net.Conn
	out    chan []byte
	mu     sync.Mutex
	closed bool
}

func newConn(c net.Conn) *conn {
	k := &conn{c: c, out: make(chan []byte, 256)}
	go func() {
		for b := range k.out {
			if _, err := c.Write(b); err != nil {
				k.close()
				return
			}
		}
	}()
	return k
}

func (k *conn) send(m proto.Msg) {
	b, _ := json.Marshal(m)
	k.mu.Lock()
	defer k.mu.Unlock()
	if k.closed {
		return
	}
	select {
	case k.out <- append(b, '\n'):
	default: // the client is not reading: drop it, it can rejoin
		k.closed = true
		k.c.Close()
		close(k.out)
	}
}

func (k *conn) close() {
	k.mu.Lock()
	defer k.mu.Unlock()
	if !k.closed {
		k.closed = true
		k.c.Close()
		close(k.out)
	}
}

type seat struct {
	name  string
	token string
	conn  *conn
}

type Room struct {
	mu    sync.Mutex
	code  string
	match *game.Match
	seats [2]*seat
}

func (r *Room) closeAll() {
	r.mu.Lock()
	defer r.mu.Unlock()
	for _, st := range r.seats {
		if st != nil && st.conn != nil {
			st.conn.close()
			st.conn = nil
		}
	}
}

func token() string {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}

func (r *Room) view() *proto.StateView {
	st := r.match.State()
	return &proto.StateView{Turn: st.Turn, Hand: st.Hand, OnBlack: r.match.OnBlack(), Opening: st.Opening, Groups: st.Groups, Winner: st.Winner, Seq: r.match.Seq()}
}

func (r *Room) players() (p [2]string) {
	for i, st := range r.seats {
		if st != nil {
			p[i] = st.name
		}
	}
	return
}

func (r *Room) full() bool { return r.seats[0] != nil && r.seats[1] != nil }

func (r *Room) broadcast(m proto.Msg) {
	for _, st := range r.seats {
		if st != nil && st.conn != nil {
			st.conn.send(m)
		}
	}
}

func (r *Room) sync(seatNo int) proto.Msg {
	return proto.Msg{T: "sync", Room: r.code, Seat: seatNo, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version(),
		State: r.view(), History: r.match.History(), Online: true}
}

func errMsg(code, text string, seq int) proto.Msg {
	return proto.Msg{T: "error", Code: code, Text: text, Seq: seq}
}

func (s *Server) handle(nc net.Conn) {
	k := newConn(nc)
	defer k.close()
	sc := bufio.NewScanner(nc)
	sc.Buffer(make([]byte, 64*1024), 1<<20)
	var room *Room
	seatNo := -1
	for sc.Scan() {
		var m proto.Msg
		if err := json.Unmarshal(sc.Bytes(), &m); err != nil {
			k.send(errMsg(proto.CodeBadMsg, "not valid JSON", 0))
			continue
		}
		switch m.T {
		case "join":
			if room != nil {
				k.send(errMsg(proto.CodeBadMsg, "already joined", 0))
				continue
			}
			room, seatNo = s.join(k, m)
		case "rejoin":
			if room != nil {
				k.send(errMsg(proto.CodeBadMsg, "already joined", 0))
				continue
			}
			room, seatNo = s.rejoin(k, m)
		case "shot":
			if room == nil {
				k.send(errMsg(proto.CodeNotSeated, "join a room first", m.Seq))
				continue
			}
			room.shot(k, seatNo, m)
		default:
			k.send(errMsg(proto.CodeBadMsg, "unknown message type "+m.T, 0))
		}
	}
	if room != nil {
		room.detach(seatNo, k)
	}
}

func (s *Server) join(k *conn, m proto.Msg) (*Room, int) {
	if m.Room == "" || m.Name == "" {
		k.send(errMsg(proto.CodeBadMsg, "room and name are required", 0))
		return nil, -1
	}
	s.mu.Lock()
	r := s.rooms[m.Room]
	if r == nil {
		r = &Room{code: m.Room, match: game.NewMatch()}
		s.rooms[m.Room] = r
	}
	s.mu.Unlock()
	r.mu.Lock()
	defer r.mu.Unlock()
	n := 0
	for n < 2 && r.seats[n] != nil {
		n++
	}
	if n == 2 {
		k.send(errMsg(proto.CodeRoomFull, "the room already has two players", 0))
		return nil, -1
	}
	r.seats[n] = &seat{name: m.Name, token: token(), conn: k}
	s.Log.Printf("room %s: %s joined seat %d", r.code, m.Name, n)
	k.send(proto.Msg{T: "joined", Room: r.code, Seat: n, Token: r.seats[n].token, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version()})
	if r.full() {
		r.broadcast(proto.Msg{T: "start", Room: r.code, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version(), State: r.view(), Online: true})
	}
	return r, n
}

func (s *Server) rejoin(k *conn, m proto.Msg) (*Room, int) {
	s.mu.Lock()
	r := s.rooms[m.Room]
	s.mu.Unlock()
	if r == nil {
		k.send(errMsg(proto.CodeNoRoom, "no such room", 0))
		return nil, -1
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	for i, st := range r.seats {
		if st != nil && m.Token != "" && st.token == m.Token {
			if st.conn != nil {
				st.conn.close() // the old connection is dead or stale
			}
			st.conn = k
			s.Log.Printf("room %s: %s rejoined seat %d", r.code, st.name, i)
			k.send(r.sync(i))
			r.peerNotify(i, true)
			return r, i
		}
	}
	k.send(errMsg(proto.CodeBadToken, "token does not match a seat", 0))
	return nil, -1
}

func (r *Room) peerNotify(seatNo int, online bool) {
	if o := r.seats[1-seatNo]; o != nil && o.conn != nil {
		o.conn.send(proto.Msg{T: "peer", Seat: seatNo, Online: online})
	}
}

func (r *Room) detach(seatNo int, k *conn) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if st := r.seats[seatNo]; st != nil && st.conn == k {
		st.conn = nil
		r.peerNotify(seatNo, false)
	}
}

func (r *Room) shot(k *conn, seatNo int, m proto.Msg) {
	r.mu.Lock()
	defer r.mu.Unlock()
	// A superseded connection (the seat rejoined elsewhere) must not act for the seat.
	if st := r.seats[seatNo]; st == nil || st.conn != k {
		k.send(errMsg(proto.CodeNotSeated, "this connection no longer holds the seat", m.Seq))
		return
	}
	if !r.full() {
		k.send(errMsg(proto.CodeWaiting, "waiting for the opponent to join", m.Seq))
		return
	}
	if m.Shot == nil {
		k.send(errMsg(game.ErrBadInput, "shot is missing", m.Seq))
		return
	}
	res, err := r.match.Apply(seatNo, m.Seq, *m.Shot)
	if err != nil {
		k.send(errMsg(err.Code, err.Msg, m.Seq))
		return
	}
	r.broadcast(proto.Msg{T: "result", Room: r.code, Seq: res.Seq, Seat: seatNo, Result: res, State: r.view(), Digest: res.Digest, Online: true})
}
