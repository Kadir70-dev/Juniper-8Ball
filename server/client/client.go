// Package client is a game client for the online server: it holds its own copy of the shared C++ engine, checks that the
// rack matches the server's, replays every authoritative result locally and compares digests. It trusts the server for rules.
package client

import (
	"bufio"
	"encoding/json"
	"fmt"
	"net"
	"time"

	"github.com/gorilla/websocket"

	"juniper/server/engine"
	"juniper/server/game"
	"juniper/server/proto"
)

type Client struct {
	send   func(proto.Msg) error
	drop   func()
	in     chan proto.Msg
	Table  *engine.Table
	Name   string
	Room   string
	Token  string
	Seat   int
	State  proto.StateView
	Played int // results replayed locally
	Final  *game.Result
	Game   int // 8 (default) or 9: asked for on Join
}

func newClient(name string) *Client {
	return &Client{in: make(chan proto.Msg, 1024), Table: engine.New(), Name: name, Seat: -1}
}

// Dial connects over JSON lines on TCP (the headless regression transport).
func Dial(addr, name string) (*Client, error) {
	nc, err := net.Dial("tcp", addr)
	if err != nil {
		return nil, err
	}
	c := newClient(name)
	c.drop = func() { nc.Close() }
	c.send = func(m proto.Msg) error {
		b, _ := json.Marshal(m)
		_, err := nc.Write(append(b, '\n'))
		return err
	}
	go func() {
		sc := bufio.NewScanner(nc)
		sc.Buffer(make([]byte, 64*1024), 1<<20)
		for sc.Scan() {
			var m proto.Msg
			if json.Unmarshal(sc.Bytes(), &m) == nil {
				c.in <- m
			}
		}
		close(c.in)
	}()
	return c, nil
}

// DialWS connects over binary WebSocket with the protobuf protocol, e.g. ws://127.0.0.1:7778/ws.
func DialWS(url, name string) (*Client, error) {
	ws, _, err := websocket.DefaultDialer.Dial(url, nil)
	if err != nil {
		return nil, err
	}
	c := newClient(name)
	c.drop = func() { ws.Close() }
	c.send = func(m proto.Msg) error {
		b, err := proto.MarshalPB(m)
		if err != nil {
			return err
		}
		return ws.WriteMessage(websocket.BinaryMessage, b)
	}
	go func() {
		for {
			_, data, err := ws.ReadMessage()
			if err != nil {
				close(c.in)
				return
			}
			if m, err := proto.UnmarshalPB(data); err == nil {
				c.in <- m
			}
		}
	}()
	return c, nil
}

func (c *Client) Close() { c.drop(); c.Table.Close() }

// Drop closes the connection without touching local state (a simulated network loss).
func (c *Client) Drop() { c.drop() }

func (c *Client) Send(m proto.Msg) error { return c.send(m) }

// Recv waits for the next server message.
func (c *Client) Recv(timeout time.Duration) (proto.Msg, error) {
	select {
	case m, ok := <-c.in:
		if !ok {
			return proto.Msg{}, fmt.Errorf("connection closed")
		}
		return m, nil
	case <-time.After(timeout):
		return proto.Msg{}, fmt.Errorf("timed out waiting for the server")
	}
}

// ServerError is an error message from the server (a rejected input, never a state change).
type ServerError struct{ Code, Text string }

func (e *ServerError) Error() string { return "server error " + e.Code + ": " + e.Text }

// Expect reads messages until one of type t arrives, applying each to local state on the way. A server error is returned
// as a *ServerError unless t is "error".
func (c *Client) Expect(t string, timeout time.Duration) (proto.Msg, error) {
	deadline := time.Now().Add(timeout)
	for {
		m, err := c.Recv(time.Until(deadline))
		if err != nil {
			return m, fmt.Errorf("waiting for %q: %w", t, err)
		}
		if m.T == "error" {
			if t == "error" {
				return m, nil
			}
			return m, &ServerError{m.Code, m.Text}
		}
		if err := c.handle(m); err != nil {
			return m, err
		}
		if m.T == t {
			return m, nil
		}
	}
}

// Join enters a private room and verifies the rack and simulation version.
func (c *Client) Join(room string) error {
	if c.Game == 9 {
		game.RackNine(c.Table)
	}
	if err := c.Send(proto.Msg{T: "join", Room: room, Name: c.Name, Game: c.Game}); err != nil {
		return err
	}
	m, err := c.Expect("joined", 5*time.Second)
	if err != nil {
		return err
	}
	c.Room, c.Token, c.Seat = room, m.Token, m.Seat
	return c.checkRack(m)
}

func (c *Client) checkRack(m proto.Msg) error {
	if m.Sim != engine.Version() {
		return fmt.Errorf("simulation version mismatch: server %d, client %d", m.Sim, engine.Version())
	}
	if m.Digest != c.Table.Digest() {
		return fmt.Errorf("rack mismatch: server %s, local %s", m.Digest, c.Table.Digest())
	}
	return nil
}

// Rejoin reattaches to the seat with the saved token, then rebuilds the table from the server's history (replay recovery)
// and checks the digest.
func (c *Client) Rejoin() error {
	if err := c.Send(proto.Msg{T: "rejoin", Room: c.Room, Token: c.Token}); err != nil {
		return err
	}
	_, err := c.Expect("sync", 5*time.Second)
	return err
}

// WaitStart blocks until both seats are filled.
func (c *Client) WaitStart() error {
	_, err := c.Expect("start", 30*time.Second)
	return err
}

// handle applies one server message to local state.
func (c *Client) handle(m proto.Msg) error {
	switch m.T {
	case "start":
		if m.State != nil && m.State.Seq == 0 {
			c.Table.Rack() // a fresh rack (the first one, or a rematch)
			if m.State.Game == 9 {
				game.RackNine(c.Table)
			}
			c.Played = 0
			c.Final = nil
		}
		if err := c.checkRack(m); err != nil {
			return err
		}
		c.State = *m.State
	case "sync":
		c.Table.Rack()
		if m.State != nil && m.State.Game == 9 {
			game.RackNine(c.Table)
		}
		c.Played = 0
		c.Final = nil
		for i := range m.History {
			if err := c.replay(&m.History[i]); err != nil {
				return err
			}
		}
		if got := c.Table.Digest(); got != m.Digest {
			return fmt.Errorf("recovery mismatch: server %s, local %s", m.Digest, got)
		}
		c.Seat = m.Seat
		c.State = *m.State
	case "timeout", "gameover":
		if m.State != nil {
			c.State = *m.State
		}
	case "result":
		if m.Result.Seq != c.Played {
			return fmt.Errorf("result %d out of order (expected %d)", m.Result.Seq, c.Played)
		}
		if err := c.replay(m.Result); err != nil {
			return err
		}
		c.State = *m.State
	}
	return nil
}

// replay runs a shot on the local engine and compares the final digest with the server's.
func (c *Client) replay(r *game.Result) error {
	in := r.Input
	if in.Place != nil && !c.Table.Place(in.Place[0], in.Place[1]) {
		return fmt.Errorf("shot %d: local engine rejected the placement", r.Seq)
	}
	if !c.Table.Strike(in.Angle, in.Power, in.Spin, in.Vert) {
		return fmt.Errorf("shot %d: local engine rejected the strike", r.Seq)
	}
	for n := 0; n < 20000 && c.Table.Moving(); n++ {
		c.Table.Step()
	}
	if r.Respot8 {
		c.Table.RespotEight()
	}
	if r.Respot9 {
		game.RespotNine(c.Table)
	}
	if got := c.Table.Digest(); got != r.Digest {
		return fmt.Errorf("DESYNC at shot %d: server %s, local %s", r.Seq, r.Digest, got)
	}
	c.Played++
	if r.Winner >= 0 {
		c.Final = r
	}
	return nil
}

// Shoot sends a shot with the next sequence number and waits for its result (or an error).
func (c *Client) Shoot(in game.ShotInput) (*game.Result, error) {
	if err := c.Send(proto.Msg{T: "shot", Seq: c.Played, Shot: &in}); err != nil {
		return nil, err
	}
	m, err := c.Expect("result", 30*time.Second)
	if err != nil {
		return nil, err
	}
	return m.Result, nil
}

// WaitResult waits for the opponent's result.
func (c *Client) WaitResult() (*game.Result, error) {
	m, err := c.Expect("result", 60*time.Second)
	if err != nil {
		return nil, err
	}
	return m.Result, nil
}
