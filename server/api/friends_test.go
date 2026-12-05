package api_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"os"
	"strings"
	"testing"

	"juniper/server/client"
	"juniper/server/kv"
)

func call(t *testing.T, method, url, tok string, body any) (int, map[string]any) {
	var rd *bytes.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		rd = bytes.NewReader(b)
	} else {
		rd = bytes.NewReader(nil)
	}
	req, _ := http.NewRequest(method, url, rd)
	req.Header.Set("Content-Type", "application/json")
	if tok != "" {
		req.Header.Set("Authorization", "Bearer "+tok)
	}
	r, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer r.Body.Close()
	var out map[string]any
	json.NewDecoder(r.Body).Decode(&out)
	return r.StatusCode, out
}

func friendStatus(t *testing.T, base, tok, id string) (string, bool) {
	code, out := call(t, "GET", base+"/friends", tok, nil)
	if code != 200 {
		t.Fatalf("/friends %d %v", code, out)
	}
	for _, f := range out["friends"].([]any) {
		m := f.(map[string]any)
		if m["id"] == id {
			return m["status"].(string), m["online"].(bool)
		}
	}
	return "", false
}

// Friends, invitations to a private room, presence and logout, on the memory store and (JUNIPER_TEST_REDIS) on Redis.
func TestFriendsInvitesPresenceAndLogout(t *testing.T) {
	kinds := []string{"memory"}
	if os.Getenv("JUNIPER_TEST_REDIS") != "" {
		kinds = append(kinds, "redis")
	}
	for _, kind := range kinds {
		t.Run(kind, func(t *testing.T) {
			s, a, base := env(t)
			if kind == "redis" {
				r, err := kv.NewRedis(os.Getenv("JUNIPER_TEST_REDIS"))
				if err != nil {
					t.Fatal(err)
				}
				a.KV = r
			}
			ida, toka := register(t, base, "Ana")
			idb, tokb := register(t, base, "Ben")
			if code, _ := call(t, "POST", base+"/invite", toka, map[string]any{"ID": idb, "Game": 9}); code != 403 {
				t.Fatalf("invite before friendship: %d, want 403", code)
			}
			if code, _ := call(t, "POST", base+"/friends/add", toka, map[string]string{"Code": ida[:10]}); code != 400 {
				t.Fatal("adding yourself was not refused")
			}
			if code, _ := call(t, "POST", base+"/friends/add", toka, map[string]string{"Code": "0123"}); code != 400 {
				t.Fatal("a too-short code was not refused")
			}
			code, out := call(t, "POST", base+"/friends/add", toka, map[string]string{"Code": strings.ToUpper(idb[:10])})
			if code != 200 || out["status"] != "pending" {
				t.Fatalf("add by code: %d %v", code, out)
			}
			if st, _ := friendStatus(t, base, tokb, ida); st != "incoming" {
				t.Fatalf("Ben sees %q, want incoming", st)
			}
			if st, _ := friendStatus(t, base, toka, idb); st != "outgoing" {
				t.Fatalf("Ana sees %q, want outgoing", st)
			}
			if code, out = call(t, "POST", base+"/friends/add", tokb, map[string]string{"Code": ida[:12]}); out["status"] != "accepted" {
				t.Fatalf("accept: %d %v", code, out)
			}
			// Presence: Ben signed something just now, so Ana sees him online; a player who never shows up is offline.
			if st, on := friendStatus(t, base, toka, idb); st != "friends" || !on {
				t.Fatalf("Ana sees Ben %q online=%v", st, on)
			}
			kv.Seen(a.KV, idb) // and stays online while active
			code, out = call(t, "POST", base+"/invite", toka, map[string]any{"ID": idb, "Game": 9})
			if code != 201 || out["room"] == "" {
				t.Fatalf("invite: %d %v", code, out)
			}
			room := out["room"].(string)
			_, inv := call(t, "GET", base+"/invites", tokb, nil)
			list := inv["invites"].([]any)
			if len(list) != 1 || list[0].(map[string]any)["room"] != room || list[0].(map[string]any)["game"].(float64) != 9 || list[0].(map[string]any)["name"] != "Ana" {
				t.Fatalf("Ben's invites: %v", inv)
			}
			// The invitation is a private 9-ball room both can join with their accounts.
			ws := "ws" + strings.TrimPrefix(base, "http") + "/ws"
			ca, err := client.DialWS(ws+"?token="+toka, "Ana")
			if err != nil {
				t.Fatal(err)
			}
			cb, err := client.DialWS(ws+"?token="+tokb, "Ben")
			if err != nil {
				t.Fatal(err)
			}
			defer ca.Close()
			defer cb.Close()
			ca.Game, cb.Game = 9, 9
			if err := ca.Join(room); err != nil {
				t.Fatal(err)
			}
			if err := cb.Join(room); err != nil {
				t.Fatal(err)
			}
			if err := ca.WaitStart(); err != nil || ca.State.Game != 9 {
				t.Fatalf("private 9-ball room did not start: %v", err)
			}
			_ = s
			// Logout revokes the token for the API and for /ws.
			if code, _ := call(t, "POST", base+"/auth/logout", toka, nil); code != 200 {
				t.Fatal("logout failed")
			}
			if code, _ := call(t, "GET", base+"/me", toka, nil); code != 401 {
				t.Fatalf("revoked token still reads /me: %d", code)
			}
			if c, err := client.DialWS(ws+"?token="+toka, "Ana"); err == nil {
				c.Close()
				t.Fatal("revoked token still opens /ws")
			}
			// Unfriending ends invitations.
			call(t, "POST", base+"/friends/remove", tokb, map[string]string{"ID": ida})
			_, tokb2 := tokb, tokb
			if code, _ := call(t, "POST", base+"/invite", tokb2, map[string]any{"ID": ida}); code != 403 {
				t.Fatalf("invite after unfriending: %d", code)
			}
		})
	}
}
