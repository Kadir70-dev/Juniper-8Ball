// Package proto defines the wire messages between game clients and the Go server: one JSON object per line over TCP.
// (First slice only: the release design is versioned Protobuf over binary WebSocket; see docs/milestone.md.)
package proto

import "juniper/server/game"

// Client to server: join, rejoin, shot, rematch, resign.   Server to client: joined, start, result, error, peer, sync,
// clock, timeout, gameover, rematch_state.
type Msg struct {
	T       string          `json:"t"`
	Room    string          `json:"room,omitempty"`
	Name    string          `json:"name,omitempty"`
	Token   string          `json:"token,omitempty"`
	Seat    int             `json:"seat"`
	Seq     int             `json:"seq"`
	Shot    *game.ShotInput `json:"shot,omitempty"`
	Result  *game.Result    `json:"result,omitempty"`
	History []game.Result   `json:"history,omitempty"`
	State   *StateView      `json:"state,omitempty"`
	Players [2]string       `json:"players"`
	Digest  string          `json:"digest,omitempty"`
	Sim     int             `json:"sim,omitempty"`
	Code    string          `json:"code,omitempty"`
	Text    string          `json:"text,omitempty"`
	Online  bool            `json:"online"`
	Secs    int             `json:"secs,omitempty"`   // clock: seconds left for Seat
	Ready   [2]bool         `json:"ready"`            // rematch_state: who wants a rematch
	Phrase  int             `json:"phrase,omitempty"` // chat / chat_seen: index into the fixed phrase list (no free text)
	Game    int             `json:"game,omitempty"`   // join: 0 or 8 = 8-ball, 9 = 9-ball (fixed by the first player into the room)
}

// StateView is the turn state a client needs to decide its next move; the server computes it, clients never re-derive rules.
type StateView struct {
	Turn    int    `json:"turn"`
	Hand    bool   `json:"hand"`
	OnBlack bool   `json:"on_black"`
	Opening bool   `json:"opening"`
	Groups  [2]int `json:"groups"`
	Winner  int    `json:"winner"`
	Seq     int    `json:"seq"`
	Game    int    `json:"game,omitempty"` // 0 = 8-ball, 9 = 9-ball
}

const (
	CodeRoomFull  = "room_full"
	CodeNoRoom    = "no_room"
	CodeBadToken  = "bad_token"
	CodeWaiting   = "waiting_for_opponent"
	CodeNotSeated = "not_joined"
	CodeBadMsg    = "bad_message"
	CodeSlowDown  = "slow_down" // chat sent again inside ChatGap
)
