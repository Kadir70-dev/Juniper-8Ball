// Package room is the authoritative online server: private rooms of two seats, one shared C++ engine per room. Clients only
// send intentions (join, rejoin, shot); the server validates turn, sequence and input, simulates, and broadcasts results.
package room

import (
	"bufio"
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"

	"juniper/server/engine"
	"juniper/server/game"
	"juniper/server/proto"
)

type Server struct {
	mu      sync.Mutex
	ln      net.Listener // JSON lines over TCP (the headless regression transport); nil when disabled
	web     *http.Server // protobuf over binary WebSocket
	webLn   net.Listener
	waiting *Room // sole unmatched public seat; guarded by mu
	rooms   map[string]*Room
	Log     *log.Logger
	trace   io.Writer
	tmu     sync.Mutex
	// WebSocket liveness: the server pings every PingEvery and drops a connection that has been silent for IdleTimeout, so a
	// phone that slept or lost Wi-Fi is noticed (its opponent is told, its seat stays reserved for a rejoin).
	PingEvery   time.Duration
	IdleTimeout time.Duration
	wg          sync.WaitGroup
}

// Listen starts a server. It refuses to start unless the engine it is linked against reproduces the bound replay digest.
// tcpAddr may be empty to serve WebSocket only (see ListenWS).
func Listen(tcpAddr string, logger *log.Logger) (*Server, error) {
	if v := engine.Version(); v != engine.ExpectedVersion {
		return nil, fmt.Errorf("engine version %d, server bound to %d", v, engine.ExpectedVersion)
	}
	if d := engine.ReplayDigest(); d != engine.ExpectedReplay {
		return nil, fmt.Errorf("engine replay digest %s, server bound to %s", d, engine.ExpectedReplay)
	}
	if logger == nil {
		logger = log.New(discard{}, "", 0)
	}
	s := &Server{rooms: map[string]*Room{}, Log: logger, PingEvery: 10 * time.Second, IdleTimeout: 30 * time.Second}
	if tcpAddr != "" {
		ln, err := net.Listen("tcp", tcpAddr)
		if err != nil {
			return nil, err
		}
		s.ln = ln
	}
	return s, nil
}

type discard struct{}

func (discard) Write(p []byte) (int, error) { return len(p), nil }

// SetTrace writes one JSON line per server event (join, accepted or rejected shot, disconnect, rejoin) to w.
func (s *Server) SetTrace(w io.Writer) { s.trace = w }

func (s *Server) event(ev map[string]any) {
	if s.trace == nil {
		return
	}
	ev["time"] = time.Now().UTC().Format("2006-01-02T15:04:05.000Z")
	b, _ := json.Marshal(ev)
	s.tmu.Lock()
	defer s.tmu.Unlock()
	fmt.Fprintf(s.trace, "%s\n", b)
}

// Addr is the TCP address ("" when TCP is disabled).
func (s *Server) Addr() string {
	if s.ln == nil {
		return ""
	}
	return s.ln.Addr().String()
}

// WSAddr is the WebSocket address ("" until ListenWS).
func (s *Server) WSAddr() string {
	if s.webLn == nil {
		return ""
	}
	return s.webLn.Addr().String()
}

// Serve accepts TCP clients until Close. It returns at once when TCP is disabled.
func (s *Server) Serve() {
	if s.ln == nil {
		return
	}
	for {
		c, err := s.ln.Accept()
		if err != nil {
			return
		}
		s.wg.Add(1)
		go func() { defer s.wg.Done(); s.handleTCP(c) }()
	}
}

var upgrader = websocket.Upgrader{ReadBufferSize: 4096, WriteBufferSize: 4096, CheckOrigin: func(*http.Request) bool { return true }}

// ListenWS serves protobuf over binary WebSocket at ws://addr/ws. It returns once the port is bound.
func (s *Server) ListenWS(addr string) error {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		return err
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) {
		ws, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			return
		}
		s.wg.Add(1)
		defer s.wg.Done()
		s.handleWS(ws)
	})
	s.webLn = ln
	s.web = &http.Server{Handler: mux}
	go s.web.Serve(ln)
	return nil
}

func (s *Server) Close() {
	if s.ln != nil {
		s.ln.Close()
	}
	if s.web != nil {
		ctx, cancel := context.WithTimeout(context.Background(), time.Second)
		s.web.Shutdown(ctx)
		cancel()
		s.web.Close()
	}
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

// conn is one client connection. Writes go through a bounded queue so a slow client cannot stall a room; enc turns a
// message into the transport's bytes (a JSON line, or a protobuf Envelope) and write sends them.
type conn struct {
	enc    func(proto.Msg) ([]byte, error)
	write  func([]byte) error
	shut   func()
	out    chan []byte
	mu     sync.Mutex
	closed bool
}

func newConn(enc func(proto.Msg) ([]byte, error), write func([]byte) error, shut func()) *conn {
	k := &conn{enc: enc, write: write, shut: shut, out: make(chan []byte, 256)}
	go func() {
		for b := range k.out {
			if err := k.write(b); err != nil {
				k.close()
				return
			}
		}
	}()
	return k
}

func (k *conn) send(m proto.Msg) {
	b, err := k.enc(m)
	if err != nil {
		return
	}
	k.mu.Lock()
	defer k.mu.Unlock()
	if k.closed {
		return
	}
	select {
	case k.out <- b:
	default: // the client is not reading: drop it, it can rejoin
		k.closed = true
		k.shut()
		close(k.out)
	}
}

func (k *conn) close() {
	k.mu.Lock()
	defer k.mu.Unlock()
	if !k.closed {
		k.closed = true
		k.shut()
		close(k.out)
	}
}

type seat struct {
	name  string
	token string
	conn  *conn
}

type Room struct {
	srv   *Server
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

var errSkip = errors.New("undecodable message")

func jsonEnc(m proto.Msg) ([]byte, error) {
	b, err := json.Marshal(m)
	return append(b, '\n'), err
}

func (s *Server) handleTCP(nc net.Conn) {
	k := newConn(jsonEnc, func(b []byte) error { _, err := nc.Write(b); return err }, func() { nc.Close() })
	sc := bufio.NewScanner(nc)
	sc.Buffer(make([]byte, 64*1024), 1<<20)
	s.session(k, func() (proto.Msg, error) {
		if !sc.Scan() {
			return proto.Msg{}, io.EOF
		}
		var m proto.Msg
		if json.Unmarshal(sc.Bytes(), &m) != nil {
			return m, errSkip
		}
		return m, nil
	})
}

func (s *Server) handleWS(ws *websocket.Conn) {
	ws.SetReadLimit(1 << 20)
	idle := s.IdleTimeout
	extend := func() { ws.SetReadDeadline(time.Now().Add(idle)) }
	extend()
	ws.SetPongHandler(func(string) error { extend(); return nil })
	done := make(chan struct{})
	defer close(done)
	go func() { // pings are control frames: safe next to the writer goroutine
		t := time.NewTicker(s.PingEvery)
		defer t.Stop()
		for {
			select {
			case <-done:
				return
			case <-t.C:
				if ws.WriteControl(websocket.PingMessage, nil, time.Now().Add(time.Second)) != nil {
					return
				}
			}
		}
	}()
	k := newConn(proto.MarshalPB, func(b []byte) error { return ws.WriteMessage(websocket.BinaryMessage, b) }, func() { ws.Close() })
	s.session(k, func() (proto.Msg, error) {
		typ, data, err := ws.ReadMessage()
		if err != nil {
			return proto.Msg{}, err
		}
		extend()
		if typ != websocket.BinaryMessage {
			return proto.Msg{}, errSkip
		}
		m, err := proto.UnmarshalPB(data)
		if err == proto.ErrVersion {
			return m, err
		}
		if err != nil {
			return m, errSkip
		}
		return m, nil
	})
}

// session runs one client connection: join or rejoin first, then shots, until the connection ends.
func (s *Server) session(k *conn, next func() (proto.Msg, error)) {
	defer k.close()
	var room *Room
	seatNo := -1
	for {
		m, err := next()
		if err == proto.ErrVersion {
			k.send(errMsg(proto.CodeBadVersion, fmt.Sprintf("protocol version %d is not supported (need %d)", m.Seq, proto.Version), 0))
			time.Sleep(50 * time.Millisecond) // let the queued error reach the client before the socket closes
			break
		}
		if err == errSkip {
			k.send(errMsg(proto.CodeBadMsg, "message could not be decoded", 0))
			continue
		}
		if err != nil {
			break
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
	// Reserve public rooms for the matcher. Rejoin uses its normal seat token.
	if strings.HasPrefix(m.Room, "Q-") {
		k.send(errMsg(proto.CodeBadMsg, "use Play Now to join a public table", 0))
		return nil, -1
	}
	s.mu.Lock()
	r := s.rooms[m.Room]
	if m.Room == "@quick" {
		r = s.waiting
		if r == nil {
			r = &Room{srv: s, code: "Q-" + token()[:10], match: game.NewMatch()}
			s.rooms[r.code] = r
			s.waiting = r
		} else {
			s.waiting = nil
		}
	} else if r == nil {
		r = &Room{srv: s, code: m.Room, match: game.NewMatch()}
		s.rooms[m.Room] = r
	}
	r.mu.Lock()
	s.mu.Unlock()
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
	s.event(map[string]any{"ev": "join", "room": r.code, "seat": n, "name": m.Name})
	k.send(proto.Msg{T: "joined", Room: r.code, Seat: n, Token: r.seats[n].token, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version()})
	if r.full() {
		r.broadcast(proto.Msg{T: "start", Room: r.code, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version(), State: r.view(), Online: true})
	}
	return r, n
}

func (s *Server) rejoin(k *conn, m proto.Msg) (*Room, int) {
	s.mu.Lock()
	r := s.rooms[m.Room]
	if r == nil {
		s.mu.Unlock()
		k.send(errMsg(proto.CodeNoRoom, "no such room", 0))
		return nil, -1
	}
	r.mu.Lock()
	s.mu.Unlock()
	defer r.mu.Unlock()
	for i, st := range r.seats {
		if st != nil && m.Token != "" && st.token == m.Token {
			if st.conn != nil {
				st.conn.close() // the old connection is dead or stale
			}
			st.conn = k
			s.Log.Printf("room %s: %s rejoined seat %d", r.code, st.name, i)
			s.event(map[string]any{"ev": "rejoin", "room": r.code, "seat": i, "name": st.name, "history": r.match.Seq(), "digest": r.match.Digest()})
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
	// Lock in the same order as join so a cancellation cannot strand the next player.
	r.srv.mu.Lock()
	r.mu.Lock()
	if r.srv.waiting == r && r.seats[seatNo] != nil && r.seats[seatNo].conn == k {
		r.srv.waiting = nil
		delete(r.srv.rooms, r.code)
		r.match.Close()
	}
	r.srv.mu.Unlock()

	defer r.mu.Unlock()
	if st := r.seats[seatNo]; st != nil && st.conn == k {
		st.conn = nil
		r.srv.event(map[string]any{"ev": "disconnect", "room": r.code, "seat": seatNo, "name": st.name})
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
		r.srv.event(map[string]any{"ev": "shot_rejected", "room": r.code, "seat": seatNo, "seq": m.Seq, "code": err.Code})
		k.send(errMsg(err.Code, err.Msg, m.Seq))
		return
	}
	r.srv.event(map[string]any{"ev": "shot_accepted", "room": r.code, "seat": seatNo, "seq": res.Seq, "pots": res.Pots, "foul": res.Foul,
		"why": res.Why, "next_turn": res.Turn, "winner": res.Winner, "digest": res.Digest})
	r.broadcast(proto.Msg{T: "result", Room: r.code, Seq: res.Seq, Seat: seatNo, Result: res, State: r.view(), Digest: res.Digest, Online: true})
}
