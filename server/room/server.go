// Package room is the authoritative online server: private rooms of two seats, one shared C++ engine per room. Clients only
// send intentions (join, rejoin, shot); the server validates turn, sequence and input, simulates, and broadcasts results.
package room

import (
	"bufio"
	"context"
	"crypto/rand"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"juniper/server/kv"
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
	mu    sync.Mutex
	ln    net.Listener // JSON lines over TCP (the headless regression transport); nil when disabled
	web   *http.Server // protobuf over binary WebSocket
	webLn net.Listener
	rooms map[string]*Room
	Log   *log.Logger
	trace io.Writer
	tmu   sync.Mutex
	// WebSocket liveness: the server pings every PingEvery and drops a connection that has been silent for IdleTimeout, so a
	// phone that slept or lost Wi-Fi is noticed (its opponent is told, its seat stays reserved for a rejoin).
	PingEvery   time.Duration
	IdleTimeout time.Duration
	// TurnTime is the shot clock (0 disables it); three timeouts in a row forfeit the rack. AbandonAfter is how long a seat may
	// stay disconnected during a live rack before the opponent wins (0 disables it).
	TurnTime     time.Duration
	AbandonAfter time.Duration
	queue        queue
	queue9       queue    // quick match for 9-ball (GET /queue?game=9)
	KV           kv.Store // when set, quick match pairs through it (Redis shares the queue between processes)
	wg           sync.WaitGroup
	// Auth, when set, makes /ws require a valid session token: the seat is bound to the returned player id and display name.
	// Results, when set, receives every finished rack (rating, coins and history are decided there, not by clients).
	Auth    func(token string) (Identity, error)
	Results ResultSink
	// Extra HTTP routes (auth, profile, leaderboard) served next to /ws and /queue.
	Routes map[string]http.Handler
	// TLSCert and TLSKey (file paths), when both set, serve /ws, /queue and the API over HTTPS (wss://).
	TLSCert, TLSKey string
}

// Identity is an authenticated player.
type Identity struct{ ID, Name string }

// Finished describes one decided rack. Players holds player ids by seat ("" when a seat is anonymous).
type Finished struct {
	Ref     string
	Players [2]string
	Winner  int
	Reason  string
	Shots   int
	Digest  string
}

type ResultSink interface{ Finished(Finished) }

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
	s := &Server{rooms: map[string]*Room{}, Log: logger, PingEvery: 10 * time.Second, IdleTimeout: 30 * time.Second, TurnTime: 45 * time.Second, AbandonAfter: 60 * time.Second}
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
	mux.HandleFunc("/queue", s.handleQueue)
	for p, h := range s.Routes {
		mux.Handle(p, h)
	}
	mux.HandleFunc("/ws", func(w http.ResponseWriter, r *http.Request) {
		var who Identity
		if s.Auth != nil {
			tok := r.URL.Query().Get("token")
			if h := r.Header.Get("Authorization"); strings.HasPrefix(h, "Bearer ") {
				tok = h[7:]
			}
			var err error
			if who, err = s.Auth(tok); err != nil {
				http.Error(w, "authentication required", http.StatusUnauthorized)
				return
			}
		}
		ws, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			return
		}
		s.wg.Add(1)
		defer s.wg.Done()
		s.handleWS(ws, who)
	})
	s.webLn = ln
	s.web = &http.Server{Handler: mux}
	if s.TLSCert != "" && s.TLSKey != "" {
		s.web.TLSConfig = &tls.Config{MinVersion: tls.VersionTLS12}
		go s.web.ServeTLS(ln, s.TLSCert, s.TLSKey)
	} else {
		go s.web.Serve(ln)
	}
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
	name   string
	token  string
	conn   *conn
	player string // authenticated player id, "" when anonymous
}

type Room struct {
	srv   *Server
	mu    sync.Mutex
	code  string
	uid   string // unique per room instance: room codes are reused, result references must not be
	match *game.Match
	seats [2]*seat
	// shot clock, forfeits and rematches
	gen      int // bumped whenever the clock is re-armed, so a stale timer does nothing
	timer    *time.Timer
	deadline time.Time
	timeouts [2]int
	abandon  [2]*time.Timer
	ready    [2]bool
	games    int
	shots    int // accepted shots in the current rack
	reported bool
	closed   bool
	lastChat [2]time.Time
}

func (r *Room) closeAll() {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.closed = true
	r.stopTimers()
	for _, st := range r.seats {
		if st != nil && st.conn != nil {
			st.conn.close()
			st.conn = nil
		}
	}
}

// CodeGameMismatch: a Join asked for a different game (8 or 9) than the room was created with.
const CodeGameMismatch = "game_mismatch"

// gameField is the wire value of State.game: 0 for 8-ball (so 8-ball messages stay byte-identical), 9 for 9-ball.
func gameField(g int) int {
	if g == 9 {
		return 9
	}
	return 0
}

func (r *Room) gameType() int {
	r.mu.Lock()
	defer r.mu.Unlock()
	return r.match.Game()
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
	return &proto.StateView{Turn: st.Turn, Hand: st.Hand, OnBlack: r.match.OnBlack(), Opening: st.Opening, Groups: st.Groups, Winner: st.Winner, Seq: r.match.Seq(), Game: gameField(r.match.Game())}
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
	s.session(k, Identity{}, func() (proto.Msg, error) {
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

func (s *Server) handleWS(ws *websocket.Conn, who Identity) {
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
	s.session(k, who, func() (proto.Msg, error) {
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
func (s *Server) session(k *conn, who Identity, next func() (proto.Msg, error)) {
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
			room, seatNo = s.join(k, m, who)
		case "rejoin":
			if room != nil {
				k.send(errMsg(proto.CodeBadMsg, "already joined", 0))
				continue
			}
			room, seatNo = s.rejoin(k, m)
		case "chat":
			if room == nil {
				k.send(errMsg(proto.CodeNotSeated, "join a room first", 0))
				continue
			}
			room.chat(k, seatNo, m.Phrase)
		case "rematch", "resign":
			if room == nil {
				k.send(errMsg(proto.CodeNotSeated, "join a room first", 0))
				continue
			}
			room.control(k, seatNo, m.T)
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

func (s *Server) join(k *conn, m proto.Msg, who Identity) (*Room, int) {
	if who.ID != "" {
		m.Name = who.Name
	}
	if m.Room == "" || m.Name == "" {
		k.send(errMsg(proto.CodeBadMsg, "room and name are required", 0))
		return nil, -1
	}
	want := 8
	if m.Game == 9 {
		want = 9
	}
	s.mu.Lock()
	r := s.rooms[m.Room]
	if r == nil {
		r = &Room{srv: s, code: m.Room, uid: token(), match: game.NewGame(want, 0)}
		s.rooms[m.Room] = r
	}
	s.mu.Unlock()
	if r.gameType() != want {
		k.send(errMsg(CodeGameMismatch, fmt.Sprintf("room %s plays %d-ball", m.Room, r.gameType()), 0))
		return nil, -1
	}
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
	for i := 0; i < 2; i++ { // one account cannot hold both seats of a room
		if who.ID != "" && r.seats[i] != nil && r.seats[i].player == who.ID {
			k.send(errMsg(proto.CodeBadMsg, "this account already holds a seat in the room", 0))
			return nil, -1
		}
	}
	r.seats[n] = &seat{name: m.Name, token: token(), conn: k, player: who.ID}
	s.Log.Printf("room %s: %s joined seat %d", r.code, m.Name, n)
	s.event(map[string]any{"ev": "join", "room": r.code, "seat": n, "name": m.Name})
	k.send(proto.Msg{T: "joined", Room: r.code, Seat: n, Token: r.seats[n].token, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version()})
	if r.full() {
		r.broadcast(proto.Msg{T: "start", Room: r.code, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version(), State: r.view(), Online: true})
		r.armClock()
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
			s.event(map[string]any{"ev": "rejoin", "room": r.code, "seat": i, "name": st.name, "history": r.match.Seq(), "digest": r.match.Digest()})
			k.send(r.sync(i))
			r.stopAbandon(i)
			r.sendClock(k)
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
		r.srv.event(map[string]any{"ev": "disconnect", "room": r.code, "seat": seatNo, "name": st.name})
		r.peerNotify(seatNo, false)
		r.startAbandon(seatNo)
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
	r.timeouts[seatNo] = 0
	r.shots++
	if res.Winner >= 0 {
		r.report(res.Winner, "", res.Digest)
	}
	r.armClock()
}

// report hands a decided rack to the result sink once (called with r.mu held; the sink runs on its own goroutine).
func (r *Room) report(winner int, reason, digest string) {
	if r.reported || r.srv.Results == nil {
		return
	}
	r.reported = true
	// Anti-cheat: replay the whole rack from its inputs before anything is rated.
	if err := game.Verify(r.match.Game(), r.match.Breaker(), r.match.Log()); err != nil {
		r.srv.Log.Printf("room %s: rack %d failed replay verification, not rated: %v", r.code, r.games, err)
		r.srv.event(map[string]any{"ev": "verify_failed", "room": r.code, "game": r.games, "err": err.Error()})
		return
	}
	r.srv.event(map[string]any{"ev": "verified", "room": r.code, "game": r.games, "steps": len(r.match.Log())})
	f := Finished{Ref: fmt.Sprintf("%s:%d", r.uid, r.games), Winner: winner, Reason: reason, Shots: r.shots, Digest: digest}
	for i, st := range r.seats {
		if st != nil {
			f.Players[i] = st.player
		}
	}
	go r.srv.Results.Finished(f)
}

// ---- shot clock, resignation, abandonment and rematch (all called with r.mu held unless noted) ---------------------------

func (r *Room) stopTimers() {
	if r.timer != nil {
		r.timer.Stop()
	}
	for _, t := range r.abandon {
		if t != nil {
			t.Stop()
		}
	}
}

// armClock starts the shot clock for the seat to shoot and tells both players. It does nothing once the rack is over.
func (r *Room) armClock() {
	if r.timer != nil {
		r.timer.Stop()
		r.timer = nil
	}
	r.gen++
	if r.srv.TurnTime <= 0 || !r.full() || r.match.State().Winner >= 0 || r.closed {
		r.deadline = time.Time{}
		return
	}
	g := r.gen
	r.deadline = time.Now().Add(r.srv.TurnTime)
	r.timer = time.AfterFunc(r.srv.TurnTime, func() { r.expire(g) })
	r.broadcast(proto.Msg{T: "clock", Room: r.code, Seat: r.match.State().Turn, Secs: int(r.srv.TurnTime.Seconds())})
}

// sendClock tells one connection how long the seat to shoot has left (after a rejoin).
func (r *Room) sendClock(k *conn) {
	if r.deadline.IsZero() {
		return
	}
	left := int(time.Until(r.deadline).Seconds() + 0.5)
	if left < 0 {
		left = 0
	}
	k.send(proto.Msg{T: "clock", Room: r.code, Seat: r.match.State().Turn, Secs: left})
}

func (r *Room) expire(g int) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if g != r.gen || r.closed || r.match.State().Winner >= 0 {
		return
	}
	seat := r.match.State().Turn
	r.timeouts[seat]++
	r.srv.event(map[string]any{"ev": "timeout", "room": r.code, "seat": seat, "in_a_row": r.timeouts[seat]})
	if r.timeouts[seat] >= 3 {
		r.endGame(1-seat, "timeouts")
		return
	}
	r.match.Timeout()
	r.broadcast(proto.Msg{T: "timeout", Room: r.code, Seat: seat, State: r.view(), Online: true})
	r.armClock()
}

func (r *Room) endGame(winner int, reason string) {
	r.match.End(winner)
	r.gen++
	if r.timer != nil {
		r.timer.Stop()
		r.timer = nil
	}
	r.deadline = time.Time{}
	r.report(winner, reason, r.match.Digest())
	r.srv.event(map[string]any{"ev": "gameover", "room": r.code, "winner": winner, "reason": reason})
	r.broadcast(proto.Msg{T: "gameover", Room: r.code, State: r.view(), Text: reason, Online: true})
}

func (r *Room) startAbandon(seatNo int) {
	if r.srv.AbandonAfter <= 0 || !r.full() || r.match.State().Winner >= 0 || r.closed {
		return
	}
	if r.abandon[seatNo] != nil {
		r.abandon[seatNo].Stop()
	}
	r.abandon[seatNo] = time.AfterFunc(r.srv.AbandonAfter, func() {
		r.mu.Lock()
		defer r.mu.Unlock()
		if st := r.seats[seatNo]; r.closed || st == nil || st.conn != nil || r.match.State().Winner >= 0 {
			return
		}
		r.endGame(1-seatNo, "abandoned")
	})
}

func (r *Room) stopAbandon(seatNo int) {
	if r.abandon[seatNo] != nil {
		r.abandon[seatNo].Stop()
		r.abandon[seatNo] = nil
	}
}

// Quick chat: an index into a fixed phrase list the clients translate. No free text, so nothing to moderate; one phrase per
// ChatGap per seat, relayed to both seats (the sender sees its own bubble from the server, like everything else).
const (
	ChatPhrases = 6
	ChatGap     = 2 * time.Second
)

func (r *Room) chat(k *conn, seatNo, phrase int) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if st := r.seats[seatNo]; st == nil || st.conn != k {
		k.send(errMsg(proto.CodeNotSeated, "this connection no longer holds the seat", 0))
		return
	}
	if phrase < 0 || phrase >= ChatPhrases {
		k.send(errMsg(proto.CodeBadMsg, "unknown chat phrase", 0))
		return
	}
	now := time.Now()
	if now.Sub(r.lastChat[seatNo]) < ChatGap {
		k.send(errMsg(proto.CodeSlowDown, "one chat message every two seconds", 0))
		return
	}
	r.lastChat[seatNo] = now
	r.broadcast(proto.Msg{T: "chat_seen", Room: r.code, Seat: seatNo, Phrase: phrase})
}

// control handles resign and rematch from a seated, current connection.
func (r *Room) control(k *conn, seatNo int, what string) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if st := r.seats[seatNo]; st == nil || st.conn != k {
		k.send(errMsg(proto.CodeNotSeated, "this connection no longer holds the seat", 0))
		return
	}
	if !r.full() {
		k.send(errMsg(proto.CodeWaiting, "waiting for the opponent to join", 0))
		return
	}
	over := r.match.State().Winner >= 0
	switch what {
	case "resign":
		if over {
			k.send(errMsg(game.ErrGameOver, "the rack is finished", 0))
			return
		}
		r.endGame(1-seatNo, "resign")
	case "rematch":
		if !over {
			k.send(errMsg(proto.CodeBadMsg, "the rack is not finished", 0))
			return
		}
		r.ready[seatNo] = true
		r.broadcast(proto.Msg{T: "rematch_state", Room: r.code, Ready: r.ready, Online: true})
		if r.ready[0] && r.ready[1] {
			r.games++
			r.shots, r.reported = 0, false
			r.match.Close()
			r.match = game.NewGame(r.match.Game(), r.games)
			r.ready = [2]bool{}
			r.timeouts = [2]int{}
			r.srv.event(map[string]any{"ev": "rematch", "room": r.code, "game": r.games})
			r.broadcast(proto.Msg{T: "start", Room: r.code, Players: r.players(), Digest: r.match.Digest(), Sim: engine.Version(), State: r.view(), Online: true})
			r.armClock()
		}
	}
}
