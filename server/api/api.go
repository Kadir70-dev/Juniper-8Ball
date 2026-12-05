// Package api serves account HTTP endpoints (register, login, profile, leaderboard) and bridges finished racks to the store.
package api

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"juniper/server/kv"
	"log"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"juniper/server/account"
	"juniper/server/room"
)

const TokenTTL = 24 * time.Hour

type API struct {
	KV     kv.Store // presence and revoked sessions (memory unless JUNIPER_REDIS_ADDR)
	inv    *limiter
	Store  *account.Store
	Signer *account.Signer
	Log    *log.Logger
	reg    *limiter
	login  *limiter
	read   *limiter
}

func New(store *account.Store, signer *account.Signer, logger *log.Logger) *API {
	return &API{Store: store, Signer: signer, Log: logger, KV: kv.NewMemory(),
		reg: newLimiter(5, time.Minute), login: newLimiter(20, time.Minute), read: newLimiter(120, time.Minute), inv: newLimiter(10, time.Minute)}
}

// Routes returns the handlers to mount next to /ws.
func (a *API) Routes() map[string]http.Handler {
	return map[string]http.Handler{
		"/auth/register":  http.HandlerFunc(a.register),
		"/auth/login":     http.HandlerFunc(a.loginH),
		"/me":             http.HandlerFunc(a.me),
		"/leaderboard":    http.HandlerFunc(a.leaderboard),
		"/healthz":        http.HandlerFunc(a.health),
		"/auth/logout":    http.HandlerFunc(a.logout),
		"/friends":        http.HandlerFunc(a.friends),
		"/friends/add":    http.HandlerFunc(a.friendAdd),
		"/friends/remove": http.HandlerFunc(a.friendRemove),
		"/invite":         http.HandlerFunc(a.invite),
		"/invites":        http.HandlerFunc(a.invites),
	}
}

// Authenticate is room.Server.Auth: it accepts a session token for a player that exists and is not banned.
func (a *API) Authenticate(tok string) (room.Identity, error) {
	id, err := a.Signer.Verify(tok)
	if err != nil {
		return room.Identity{}, err
	}
	if kv.Revoked(a.KV, tokenID(tok)) {
		return room.Identity{}, account.ErrAuth
	}
	kv.Seen(a.KV, id)
	p, err := a.Store.Get(context.Background(), id)
	if err != nil {
		return room.Identity{}, err
	}
	if a.Store.IsBanned(context.Background(), id) {
		return room.Identity{}, account.ErrBanned
	}
	return room.Identity{ID: p.ID, Name: p.Name}, nil
}

// Finished is room.ResultSink: it records a rack once; failures are logged, never shown to players as a game error.
func (a *API) Finished(f room.Finished) {
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	o, err := a.Store.Apply(ctx, account.Result{Ref: f.Ref, Player: f.Players, Winner: f.Winner, Reason: f.Reason, Shots: f.Shots, Digest: f.Digest})
	if err != nil && !errors.Is(err, account.ErrDuplicate) {
		a.Log.Printf("result %s: %v", f.Ref, err)
		return
	}
	a.Log.Printf("result %s: winner seat %d rated=%v delta=%v", f.Ref, f.Winner, o.Rated, o.Delta)
}

func (a *API) health(w http.ResponseWriter, r *http.Request) {
	ctx, cancel := context.WithTimeout(r.Context(), 2*time.Second)
	defer cancel()
	if _, err := a.Store.Leaderboard(ctx, "", 1); err != nil {
		http.Error(w, "db", http.StatusServiceUnavailable)
		return
	}
	w.Write([]byte("ok"))
}

func ip(r *http.Request) string {
	h, _, err := net.SplitHostPort(r.RemoteAddr)
	if err != nil {
		return r.RemoteAddr
	}
	return h
}

func reply(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(code)
	json.NewEncoder(w).Encode(v)
}

func fail(w http.ResponseWriter, code int, msg string) {
	reply(w, code, map[string]string{"error": msg})
}

func decode(w http.ResponseWriter, r *http.Request, v any) bool {
	if r.Method != http.MethodPost {
		fail(w, http.StatusMethodNotAllowed, "POST only")
		return false
	}
	r.Body = http.MaxBytesReader(w, r.Body, 4096)
	if json.NewDecoder(r.Body).Decode(v) != nil {
		fail(w, http.StatusBadRequest, "bad json")
		return false
	}
	return true
}

func (a *API) register(w http.ResponseWriter, r *http.Request) {
	if !a.reg.allow(ip(r)) {
		fail(w, http.StatusTooManyRequests, "slow down")
		return
	}
	var in struct{ Name, Region string }
	if !decode(w, r, &in) {
		return
	}
	p, secret, err := a.Store.Register(r.Context(), in.Name, in.Region)
	if errors.Is(err, account.ErrName) {
		fail(w, http.StatusBadRequest, err.Error())
		return
	}
	if err != nil {
		a.Log.Printf("register: %v", err)
		fail(w, http.StatusInternalServerError, "try again")
		return
	}
	reply(w, http.StatusCreated, map[string]any{"player": p, "secret": secret, "token": a.Signer.Issue(p.ID, TokenTTL)})
}

func (a *API) loginH(w http.ResponseWriter, r *http.Request) {
	if !a.login.allow(ip(r)) {
		fail(w, http.StatusTooManyRequests, "slow down")
		return
	}
	var in struct{ ID, Secret string }
	if !decode(w, r, &in) {
		return
	}
	p, err := a.Store.Authenticate(r.Context(), in.ID, in.Secret)
	switch {
	case errors.Is(err, account.ErrAuth):
		fail(w, http.StatusUnauthorized, "wrong id or secret")
	case errors.Is(err, account.ErrBanned):
		fail(w, http.StatusForbidden, "account suspended")
	case err != nil:
		a.Log.Printf("login: %v", err)
		fail(w, http.StatusInternalServerError, "try again")
	default:
		reply(w, http.StatusOK, map[string]any{"player": p, "token": a.Signer.Issue(p.ID, TokenTTL)})
	}
}

// Who returns the player behind a Bearer token.
func (a *API) Who(r *http.Request) (string, bool) {
	h := r.Header.Get("Authorization")
	if !strings.HasPrefix(h, "Bearer ") {
		return "", false
	}
	id, err := a.Signer.Verify(h[7:])
	return id, err == nil && !kv.Revoked(a.KV, tokenID(h[7:]))
}

func (a *API) me(w http.ResponseWriter, r *http.Request) {
	id, ok := a.Who(r)
	if !ok {
		fail(w, http.StatusUnauthorized, "sign in")
		return
	}
	if !a.read.allow(id) {
		fail(w, http.StatusTooManyRequests, "slow down")
		return
	}
	p, err := a.Store.Get(r.Context(), id)
	if err != nil {
		fail(w, http.StatusUnauthorized, "sign in")
		return
	}
	h, _ := a.Store.History(r.Context(), id, 20)
	reply(w, http.StatusOK, map[string]any{"player": p, "ledger": h})
}

func (a *API) leaderboard(w http.ResponseWriter, r *http.Request) {
	if !a.read.allow(ip(r)) {
		fail(w, http.StatusTooManyRequests, "slow down")
		return
	}
	n, _ := strconv.Atoi(r.URL.Query().Get("limit"))
	top, err := a.Store.Leaderboard(r.Context(), r.URL.Query().Get("region"), n)
	if err != nil {
		fail(w, http.StatusInternalServerError, "try again")
		return
	}
	reply(w, http.StatusOK, map[string]any{"top": top})
}

// limiter is a fixed-window counter per key; the map is pruned as windows pass.
type limiter struct {
	mu     sync.Mutex
	max    int
	window time.Duration
	m      map[string]*bucket
}
type bucket struct {
	n     int
	reset time.Time
}

func newLimiter(max int, w time.Duration) *limiter {
	return &limiter{max: max, window: w, m: map[string]*bucket{}}
}

func (l *limiter) allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := time.Now()
	if len(l.m) > 10000 {
		for k, b := range l.m {
			if now.After(b.reset) {
				delete(l.m, k)
			}
		}
	}
	b := l.m[key]
	if b == nil || now.After(b.reset) {
		b = &bucket{reset: now.Add(l.window)}
		l.m[key] = b
	}
	b.n++
	return b.n <= l.max
}

func randomHex() string {
	b := make([]byte, 8)
	rand.Read(b)
	return hex.EncodeToString(b)
}
