package room_test

import (
	"testing"
	"time"

	"juniper/server/proto"
)

func TestQuickChatIsRelayedValidatedAndRateLimited(t *testing.T) {
	each(t, func(t *testing.T, tr string) {
		s := start(t)
		a, b := pair(t, s, tr, "chat")
		if err := a.Send(proto.Msg{T: "chat", Phrase: 2}); err != nil {
			t.Fatal(err)
		}
		for _, c := range []interface {
			Expect(string, time.Duration) (proto.Msg, error)
		}{a, b} {
			m, err := c.Expect("chat_seen", 3*time.Second)
			if err != nil || m.Seat != 0 || m.Phrase != 2 {
				t.Fatalf("chat_seen %+v, %v", m, err)
			}
		}
		if err := a.Send(proto.Msg{T: "chat", Phrase: 1}); err != nil {
			t.Fatal(err)
		}
		if _, err := a.Expect("chat_seen", 2*time.Second); code(t, err) != proto.CodeSlowDown {
			t.Fatal("a second phrase inside two seconds was not refused")
		}
		if err := b.Send(proto.Msg{T: "chat", Phrase: 99}); err != nil {
			t.Fatal(err)
		}
		if _, err := b.Expect("chat_seen", 2*time.Second); code(t, err) != proto.CodeBadMsg {
			t.Fatal("an unknown phrase was not refused")
		}
	})
}
