package api_test

import (
	"bytes"
	"context"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"os"
	"strings"
	"sync"
	"testing"
	"time"

	"juniper/server/account"
	"juniper/server/api"
	"juniper/server/client"
	"juniper/server/room"
)

func env(t *testing.T) (*room.Server, *api.API, string) {
	url := os.Getenv("JUNIPER_TEST_PG")
	if url == "" {
		t.Skip("JUNIPER_TEST_PG not set")
	}
	store, err := account.Open(context.Background(), url)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(store.Close)
	a := api.New(store, account.NewSigner([]byte(strings.Repeat("s", 32))), log.New(io.Discard, "", 0))
	s, err := room.Listen("", nil)
	if err != nil {
		t.Fatal(err)
	}
	s.Auth, s.Results, s.Routes = a.Authenticate, a, a.Routes()
	if err := s.ListenWS("127.0.0.1:0"); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(s.Close)
	return s, a, "http://" + s.WSAddr()
}

func post(t *testing.T, url string, body any) (int, map[string]any) {
	b, _ := json.Marshal(body)
	r, err := http.Post(url, "application/json", bytes.NewReader(b))
	if err != nil {
		t.Fatal(err)
	}
	defer r.Body.Close()
	var out map[string]any
	json.NewDecoder(r.Body).Decode(&out)
	return r.StatusCode, out
}

func register(t *testing.T, base, name string) (id, token string) {
	code, out := post(t, base+"/auth/register", map[string]string{"name": name, "region": "ae"})
	if code != 201 {
		t.Fatalf("register %d %v", code, out)
	}
	p := out["player"].(map[string]any)
	return p["id"].(string), out["token"].(string)
}

func TestWebSocketRequiresAToken(t *testing.T) {
	_, _, base := env(t)
	ws := "ws" + strings.TrimPrefix(base, "http") + "/ws"
	if c, err := client.DialWS(ws, "x"); err == nil {
		c.Close()
		t.Fatal("anonymous connection accepted")
	}
	if c, err := client.DialWS(ws+"?token=garbage", "x"); err == nil {
		c.Close()
		t.Fatal("bad token accepted")
	}
}

func TestLoginAndProfile(t *testing.T) {
	_, _, base := env(t)
	code, out := post(t, base+"/auth/register", map[string]string{"name": "Mona"})
	if code != 201 {
		t.Fatal(code, out)
	}
	id := out["player"].(map[string]any)["id"].(string)
	secret := out["secret"].(string)
	if code, _ := post(t, base+"/auth/login", map[string]string{"id": id, "secret": "wrong"}); code != 401 {
		t.Fatalf("wrong secret: %d", code)
	}
	code, out = post(t, base+"/auth/login", map[string]string{"id": id, "secret": secret})
	if code != 200 {
		t.Fatal(code, out)
	}
	req, _ := http.NewRequest("GET", base+"/me", nil)
	req.Header.Set("Authorization", "Bearer "+out["token"].(string))
	r, _ := http.DefaultClient.Do(req)
	if r.StatusCode != 200 {
		t.Fatalf("/me %d", r.StatusCode)
	}
	r2, _ := http.Get(base + "/me")
	if r2.StatusCode != 401 {
		t.Fatalf("/me without token %d", r2.StatusCode)
	}
	if code, _ := post(t, base+"/auth/register", map[string]string{"name": ""}); code != 400 {
		t.Fatalf("empty name: %d", code)
	}
}

func TestRegisterIsRateLimited(t *testing.T) {
	_, _, base := env(t)
	limited := false
	for i := 0; i < 12; i++ {
		if code, _ := post(t, base+"/auth/register", map[string]string{"name": "Spam"}); code == 429 {
			limited = true
		}
	}
	if !limited {
		t.Fatal("no rate limit after 12 registrations from one address")
	}
}

// Two authenticated players play a whole rack over WebSocket; the server rates it and pays the winner.
func TestRatedRackThroughTheWholeStack(t *testing.T) {
	s, a, base := env(t)
	ida, toka := register(t, base, "Alice")
	idb, tokb := register(t, base, "Bob")
	ws := "ws://" + s.WSAddr() + "/ws?token="
	ca, err := client.DialWS(ws+toka, "ignored")
	if err != nil {
		t.Fatal(err)
	}
	cb, err := client.DialWS(ws+tokb, "ignored")
	if err != nil {
		t.Fatal(err)
	}
	defer ca.Close()
	defer cb.Close()
	if err := ca.Join("RATED"); err != nil {
		t.Fatal(err)
	}
	if err := cb.Join("RATED"); err != nil {
		t.Fatal(err)
	}
	var wg sync.WaitGroup
	var ea, eb error
	wg.Add(2)
	go func() { defer wg.Done(); _, ea = ca.Play(io.Discard, 400) }()
	go func() { defer wg.Done(); _, eb = cb.Play(io.Discard, 400) }()
	wg.Wait()
	if ea != nil || eb != nil {
		t.Fatal(ea, eb)
	}
	winner, loser := ida, idb
	if ca.Final.Winner == 1 {
		winner, loser = idb, ida
	}
	var pw, pl account.Player
	for i := 0; i < 50; i++ { // the result is recorded asynchronously
		pw, _ = a.Store.Get(context.Background(), winner)
		pl, _ = a.Store.Get(context.Background(), loser)
		if pw.Games == 1 {
			break
		}
		time.Sleep(100 * time.Millisecond)
	}
	if pw.Games != 1 || pw.Wins != 1 || pw.Rating <= 1200 || pw.Coins != 500+account.WinCoins || pl.Losses != 1 || pl.Rating >= 1200 || pl.Coins != 500 {
		t.Fatalf("winner %+v loser %+v", pw, pl)
	}
	t.Logf("rack of %d shots rated: winner %d, loser %d", ca.Played, pw.Rating, pl.Rating)
}
