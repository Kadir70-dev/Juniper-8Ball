package room

import (
	"crypto/rand"
	"encoding/json"
	"net/http"
	"strconv"
	"sync"
	"time"
)

// queue pairs strangers: GET /queue?wait=SECONDS holds the request until a second player asks, then both get the same
// four-character room code and join it over the WebSocket like any private room. A request that waits out its time gets
// an empty room and may ask again. Players are not authenticated; the queue only hands out room codes.
type queue struct {
	mu      sync.Mutex
	waiting []chan string
}

const codeChars = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

func newCode() string {
	b := make([]byte, 4)
	rand.Read(b)
	for i := range b {
		b[i] = codeChars[int(b[i])%len(codeChars)]
	}
	return string(b)
}

// Match waits up to wait for an opponent. It returns the room code, or "" if nobody came.
func (q *queue) Match(wait time.Duration, cancel <-chan struct{}) string {
	q.mu.Lock()
	if len(q.waiting) > 0 {
		ch := q.waiting[0]
		q.waiting = q.waiting[1:]
		code := newCode()
		ch <- code // buffered: the waiter takes it when it wakes
		q.mu.Unlock()
		return code
	}
	ch := make(chan string, 1)
	q.waiting = append(q.waiting, ch)
	q.mu.Unlock()
	select {
	case code := <-ch:
		return code
	case <-time.After(wait):
	case <-cancel:
	}
	q.mu.Lock()
	for i, c := range q.waiting {
		if c == ch {
			q.waiting = append(q.waiting[:i], q.waiting[i+1:]...)
			q.mu.Unlock()
			return ""
		}
	}
	q.mu.Unlock()
	return <-ch // someone matched us just as we gave up: the code is already there
}

func (q *queue) Waiting() int {
	q.mu.Lock()
	defer q.mu.Unlock()
	return len(q.waiting)
}

func (s *Server) handleQueue(w http.ResponseWriter, r *http.Request) {
	secs, _ := strconv.Atoi(r.URL.Query().Get("wait"))
	if secs <= 0 || secs > 60 {
		secs = 25
	}
	game := "8"
	if r.URL.Query().Get("game") == "9" {
		game = "9"
	}
	var code string
	if s.KV != nil { // shared queue (Redis) when configured: players on different server processes can be paired
		code, _ = s.KV.Pair(game, time.Duration(secs)*time.Second, newCode)
	} else if game == "9" {
		code = s.queue9.Match(time.Duration(secs)*time.Second, r.Context().Done())
	} else {
		code = s.queue.Match(time.Duration(secs)*time.Second, r.Context().Done())
	}
	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")
	json.NewEncoder(w).Encode(map[string]string{"room": code})
}
