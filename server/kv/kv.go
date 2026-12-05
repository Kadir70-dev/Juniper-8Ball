// Package kv holds the server's short-lived shared state: presence, revoked sessions and the quick-match queue. Memory is
// the single-process default; Redis (JUNIPER_REDIS_ADDR) shares it between several juniperd processes. Nothing here is
// durable game data: losing it only logs players out of presence or empties a queue.
package kv

import (
	"crypto/rand"
	"encoding/hex"
	"errors"
	"sync"
	"time"
)

// Store is the small set of operations the server needs.
type Store interface {
	Set(key, val string, ttl time.Duration) error
	Get(key string) (string, bool, error)
	Del(key string) error
	// Pair is the quick-match primitive for queue q: if a ticket is waiting, take it, hand it code and return code; otherwise
	// wait up to wait for someone to pair with us. Returns "" if nobody came.
	Pair(q string, wait time.Duration, newCode func() string) (string, error)
}

func ticket() string {
	b := make([]byte, 12)
	rand.Read(b)
	return hex.EncodeToString(b)
}

// ---- memory --------------------------------------------------------------------------------------------------------------

type Memory struct {
	mu   sync.Mutex
	vals map[string]memVal
	q    map[string][]chan string
}
type memVal struct {
	v   string
	exp time.Time
}

func NewMemory() *Memory { return &Memory{vals: map[string]memVal{}, q: map[string][]chan string{}} }

func (m *Memory) Set(key, val string, ttl time.Duration) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.vals[key] = memVal{val, time.Now().Add(ttl)}
	return nil
}
func (m *Memory) Get(key string) (string, bool, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	v, ok := m.vals[key]
	if !ok || time.Now().After(v.exp) {
		delete(m.vals, key)
		return "", false, nil
	}
	return v.v, true, nil
}
func (m *Memory) Del(key string) error {
	m.mu.Lock()
	defer m.mu.Unlock()
	delete(m.vals, key)
	return nil
}
func (m *Memory) Pair(q string, wait time.Duration, newCode func() string) (string, error) {
	m.mu.Lock()
	if w := m.q[q]; len(w) > 0 {
		ch := w[0]
		m.q[q] = w[1:]
		code := newCode()
		ch <- code
		m.mu.Unlock()
		return code, nil
	}
	ch := make(chan string, 1)
	m.q[q] = append(m.q[q], ch)
	m.mu.Unlock()
	select {
	case c := <-ch:
		return c, nil
	case <-time.After(wait):
	}
	m.mu.Lock()
	for i, c := range m.q[q] {
		if c == ch {
			m.q[q] = append(m.q[q][:i], m.q[q][i+1:]...)
			m.mu.Unlock()
			return "", nil
		}
	}
	m.mu.Unlock()
	return <-ch, nil
}

// ---- presence and sessions built on Store ---------------------------------------------------------------------------------

// PresenceTTL is how long a player counts as online after their last sign of life (API call or open game connection).
const PresenceTTL = 60 * time.Second

func Seen(s Store, player string) error  { return s.Set("presence:"+player, "1", PresenceTTL) }
func Online(s Store, player string) bool { _, ok, _ := s.Get("presence:" + player); return ok }
func Revoke(s Store, tokenID string, ttl time.Duration) error {
	return s.Set("revoked:"+tokenID, "1", ttl)
}
func Revoked(s Store, tokenID string) bool { _, ok, _ := s.Get("revoked:" + tokenID); return ok }

var ErrRedis = errors.New("redis error")
