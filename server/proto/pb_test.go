package proto

import (
	"encoding/hex"
	"encoding/json"
	"os"
	"reflect"
	"testing"

	"google.golang.org/protobuf/encoding/protowire"

	"juniper/server/game"
)

const vectorsPath = "../../tests/proto_vectors.json"

func sampleMessages(t *testing.T) []struct {
	Name string
	Msg  Msg
} {
	t.Helper()
	m := game.NewMatch()
	defer m.Close()
	first, err := m.Apply(0, 0, game.ShotInput{Angle: 0.037, Power: 0.97, Spin: -0.25, Vert: 0.5, Called: -1})
	if err != nil {
		t.Fatal(err)
	}
	second, err := m.Apply(1, 1, game.ShotInput{Angle: -0.157, Power: 0.44, Called: -1, Place: &[2]float64{80, 202}})
	if err != nil {
		t.Fatal(err)
	}
	r9 := *first
	r9.Respot9, r9.Foul, r9.Why = true, true, "first"
	respot9 := &r9
	state := &StateView{Turn: 1, Hand: true, OnBlack: false, Opening: false, Groups: [2]int{1, 2}, Winner: -1, Seq: 2}
	return []struct {
		Name string
		Msg  Msg
	}{
		{"join", Msg{T: "join", Room: "demo", Name: "alice"}},
		{"rejoin", Msg{T: "rejoin", Room: "demo", Token: "0123456789abcdef0123456789abcdef"}},
		{"shot with placement and negative call", Msg{T: "shot", Seq: 7, Shot: &game.ShotInput{Angle: -2.5, Power: 0.5, Spin: 0.25, Vert: -1, Called: 4, Place: &[2]float64{123.5, 200}}}},
		{"shot break", Msg{T: "shot", Seq: 0, Shot: &game.ShotInput{Angle: 0.037, Power: 0.97, Called: -1}}},
		{"joined", Msg{T: "joined", Room: "demo", Seat: 1, Token: "abc", Players: [2]string{"alice", "bob"}, Digest: "486379772b61ba1e", Sim: 10}},
		{"joined first player alone", Msg{T: "joined", Room: "demo", Seat: 0, Token: "abc", Players: [2]string{"alice", ""}, Digest: "486379772b61ba1e", Sim: 10}},
		{"start", Msg{T: "start", Room: "demo", Players: [2]string{"alice", "bob"}, Digest: "486379772b61ba1e", Sim: 10, State: &StateView{Turn: 0, Opening: true, Winner: -1}}},
		{"result", Msg{T: "result", Result: first, State: state, Seq: first.Seq, Seat: first.Seat, Digest: first.Digest}},
		{"error", Msg{T: "error", Code: "not_your_turn", Text: "seat 1 tried to shoot on seat 0's turn", Seq: 3}},
		{"peer offline", Msg{T: "peer", Seat: 1, Online: false}},
		{"peer online", Msg{T: "peer", Seat: 0, Online: true}},
		{"rematch", Msg{T: "rematch"}},
		{"resign", Msg{T: "resign"}},
		{"clock", Msg{T: "clock", Room: "", Seat: 1, Secs: 45}},
		{"timeout", Msg{T: "timeout", Seat: 0, State: &StateView{Turn: 1, Hand: true, Opening: true, Winner: -1, Seq: 0}}},
		{"gameover resign", Msg{T: "gameover", State: &StateView{Turn: 0, Winner: 1, Seq: 9, Groups: [2]int{1, 2}}, Text: "resign"}},
		{"rematch_state", Msg{T: "rematch_state", Ready: [2]bool{true, false}}},
		{"chat", Msg{T: "chat", Phrase: 3}},
		{"chat_seen", Msg{T: "chat_seen", Seat: 1, Phrase: 5}},
		{"join 9-ball", Msg{T: "join", Room: "demo", Name: "alice", Game: 9}},
		{"start 9-ball", Msg{T: "start", Room: "demo", Players: [2]string{"alice", "bob"}, Digest: "486379772b61ba1e", Sim: 10, State: &StateView{Turn: 0, Opening: true, Winner: -1, Game: 9}}},
		{"result 9-ball respot", Msg{T: "result", Result: respot9, State: &StateView{Turn: 1, Hand: true, Winner: -1, Seq: 1, Game: 9}, Seq: respot9.Seq, Seat: respot9.Seat, Digest: respot9.Digest}},
		{"sync", Msg{T: "sync", Room: "demo", Seat: 1, Players: [2]string{"alice", "bob"}, Digest: second.Digest, Sim: 10, State: state, History: []game.Result{*first, *second}}},
	}
}

// normalise drops fields the protobuf form does not carry (a JSON-era convenience flag) so both forms compare.
func normalise(m Msg) Msg {
	m.Online = m.T == "peer" && m.Online
	if m.Result != nil && m.Result.Pots == nil {
		m.Result.Pots = []int{}
	}
	return m
}

func TestRoundTrip(t *testing.T) {
	for _, s := range sampleMessages(t) {
		b, err := MarshalPB(s.Msg)
		if err != nil {
			t.Fatalf("%s: %v", s.Name, err)
		}
		got, err := UnmarshalPB(b)
		if err != nil {
			t.Fatalf("%s: %v", s.Name, err)
		}
		if !reflect.DeepEqual(normalise(got), normalise(s.Msg)) {
			gj, _ := json.Marshal(normalise(got))
			wj, _ := json.Marshal(normalise(s.Msg))
			t.Errorf("%s: round trip differs\n got %s\nwant %s", s.Name, gj, wj)
		}
	}
}

type golden struct {
	Name string `json:"name"`
	Hex  string `json:"hex"`
	Msg  Msg    `json:"msg"`
}

// The golden bytes are also decoded (and for client messages re-encoded) by the Godot codec: client/pb_test.gd.
func TestGoldenVectors(t *testing.T) {
	var cur []golden
	for _, s := range sampleMessages(t) {
		b, _ := MarshalPB(s.Msg)
		cur = append(cur, golden{s.Name, hex.EncodeToString(b), normalise(s.Msg)})
	}
	if os.Getenv("UPDATE_VECTORS") != "" {
		out, _ := json.MarshalIndent(map[string]any{"version": 1, "description": "Golden protobuf Envelope bytes (hex) with the message each decodes to. Checked by Go (server/proto) and Godot (client/pb_test.gd).", "cases": cur}, "", " ")
		if err := os.WriteFile(vectorsPath, out, 0o644); err != nil {
			t.Fatal(err)
		}
		return
	}
	raw, err := os.ReadFile(vectorsPath)
	if err != nil {
		t.Fatal(err)
	}
	var file struct {
		Cases []golden `json:"cases"`
	}
	if err := json.Unmarshal(raw, &file); err != nil {
		t.Fatal(err)
	}
	if len(file.Cases) != len(cur) {
		t.Fatalf("%d golden cases, %d samples", len(file.Cases), len(cur))
	}
	for i, g := range file.Cases {
		if g.Hex != cur[i].Hex {
			t.Errorf("%s: encoding changed\n got %s\nwant %s", g.Name, cur[i].Hex, g.Hex)
		}
		b, _ := hex.DecodeString(g.Hex)
		m, err := UnmarshalPB(b)
		if err != nil || !reflect.DeepEqual(normalise(m), normalise(g.Msg)) {
			t.Errorf("%s: golden bytes decode differently (%v)", g.Name, err)
		}
	}
}

func TestVersionAndForwardCompatibility(t *testing.T) {
	var env enc
	env.u(1, 2) // a future version
	env.sub(10, nil)
	if _, err := UnmarshalPB(env.b); err != ErrVersion {
		t.Fatalf("version 2 must be refused with ErrVersion, got %v", err)
	}
	// Unknown fields, unknown message numbers and unpacked repeated varints are tolerated.
	var body enc
	body.str(1, "room")
	body.str(2, "name")
	body.tag(99, protowire.VarintType)
	body.b = protowire.AppendVarint(body.b, 5)
	var ok enc
	ok.u(1, 1)
	ok.sub(10, body.b)
	ok.sub(77, []byte("future"))
	m, err := UnmarshalPB(ok.b)
	if err != nil || m.T != "join" || m.Room != "room" || m.Name != "name" {
		t.Fatalf("forward compatibility: %v %+v", err, m)
	}
	var st enc
	for _, g := range []uint64{1, 2} { // groups written unpacked
		st.tag(5, protowire.VarintType)
		st.b = protowire.AppendVarint(st.b, g)
	}
	s, err := decState(st.b)
	if err != nil || s.Groups != [2]int{1, 2} {
		t.Fatalf("unpacked repeated field: %v %+v", err, s)
	}
	if _, err := UnmarshalPB([]byte{0xff, 0xff}); err == nil {
		t.Fatal("garbage must not decode")
	}
	if _, err := UnmarshalPB(nil); err == nil {
		t.Fatal("an empty envelope must not decode")
	}
}
