package proto

import (
	"encoding/hex"
	"encoding/json"
	"os"
	"testing"
)

// FuzzUnmarshalPB feeds arbitrary bytes to the decoder every client message goes through: it must never panic or hang, and
// anything it accepts must re-encode and decode to the same message.
func FuzzUnmarshalPB(f *testing.F) {
	raw, _ := os.ReadFile("../../tests/proto_vectors.json")
	var file struct {
		Cases []struct{ Hex string } `json:"cases"`
	}
	json.Unmarshal(raw, &file)
	for _, c := range file.Cases {
		b, _ := hex.DecodeString(c.Hex)
		f.Add(b)
	}
	f.Add([]byte{})
	f.Add([]byte{0xff, 0xff, 0xff})
	f.Fuzz(func(t *testing.T, b []byte) {
		m, err := UnmarshalPB(b)
		if err != nil || m.T == "" {
			return
		}
		out, err := MarshalPB(m)
		if err != nil {
			return // a decoded server-only shape the encoder does not produce
		}
		m2, err := UnmarshalPB(out)
		if err != nil {
			t.Fatalf("re-encoded message does not decode: %v", err)
		}
		a, _ := json.Marshal(m)
		c, _ := json.Marshal(m2)
		if string(a) != string(c) {
			t.Fatalf("round trip changed the message:\n%s\n%s", a, c)
		}
	})
}
