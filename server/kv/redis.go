package kv

import (
	"bufio"
	"fmt"
	"net"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Redis is a minimal RESP2 client (no third-party module): a small pool of connections, one command at a time each.
type Redis struct {
	addr string
	mu   sync.Mutex
	idle []*rconn
}
type rconn struct {
	c net.Conn
	r *bufio.Reader
}

func NewRedis(addr string) (*Redis, error) {
	r := &Redis{addr: addr}
	if v, err := r.Do("PING"); err != nil || v != "PONG" {
		return nil, fmt.Errorf("redis %s: %v %v", addr, v, err)
	}
	return r, nil
}

func (r *Redis) get() (*rconn, error) {
	r.mu.Lock()
	if n := len(r.idle); n > 0 {
		c := r.idle[n-1]
		r.idle = r.idle[:n-1]
		r.mu.Unlock()
		return c, nil
	}
	r.mu.Unlock()
	c, err := net.DialTimeout("tcp", r.addr, 3*time.Second)
	if err != nil {
		return nil, err
	}
	return &rconn{c, bufio.NewReader(c)}, nil
}
func (r *Redis) put(c *rconn) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.idle) < 16 {
		r.idle = append(r.idle, c)
		return
	}
	c.c.Close()
}

// Do sends one command and returns the reply: string, int64, nil or []any. Server errors come back as error.
func (r *Redis) Do(args ...string) (any, error) {
	c, err := r.get()
	if err != nil {
		return nil, err
	}
	var b strings.Builder
	fmt.Fprintf(&b, "*%d\r\n", len(args))
	for _, a := range args {
		fmt.Fprintf(&b, "$%d\r\n%s\r\n", len(a), a)
	}
	c.c.SetDeadline(time.Now().Add(70 * time.Second))
	if _, err := c.c.Write([]byte(b.String())); err != nil {
		c.c.Close()
		return nil, err
	}
	v, err := read(c.r)
	if err != nil && err != errReply {
		c.c.Close()
		return nil, err
	}
	r.put(c)
	if err == errReply {
		return nil, fmt.Errorf("%w: %v", ErrRedis, v)
	}
	return v, nil
}

var errReply = fmt.Errorf("reply error")

func read(br *bufio.Reader) (any, error) {
	line, err := br.ReadString('\n')
	if err != nil {
		return nil, err
	}
	if len(line) < 3 {
		return nil, fmt.Errorf("short reply %q", line)
	}
	body := line[1 : len(line)-2]
	switch line[0] {
	case '+':
		return body, nil
	case '-':
		return body, errReply
	case ':':
		return strconv.ParseInt(body, 10, 64)
	case '$':
		n, _ := strconv.Atoi(body)
		if n < 0 {
			return nil, nil
		}
		buf := make([]byte, n+2)
		if _, err := ioReadFull(br, buf); err != nil {
			return nil, err
		}
		return string(buf[:n]), nil
	case '*':
		n, _ := strconv.Atoi(body)
		if n < 0 {
			return nil, nil
		}
		out := make([]any, n)
		for i := range out {
			if out[i], err = read(br); err != nil && err != errReply {
				return nil, err
			}
		}
		return out, nil
	}
	return nil, fmt.Errorf("unknown reply %q", line)
}

func ioReadFull(br *bufio.Reader, buf []byte) (int, error) {
	n := 0
	for n < len(buf) {
		m, err := br.Read(buf[n:])
		n += m
		if err != nil {
			return n, err
		}
	}
	return n, nil
}

func (r *Redis) Set(key, val string, ttl time.Duration) error {
	_, err := r.Do("SET", key, val, "PX", strconv.FormatInt(ttl.Milliseconds(), 10))
	return err
}
func (r *Redis) Get(key string) (string, bool, error) {
	v, err := r.Do("GET", key)
	if err != nil || v == nil {
		return "", false, err
	}
	s, _ := v.(string)
	return s, true, nil
}
func (r *Redis) Del(key string) error { _, err := r.Do("DEL", key); return err }

// Pair across processes: waiting tickets sit in list "queue:<q>"; whoever finds one creates the room code and pushes it to
// "pair:<ticket>", where the waiter blocks with BLPOP.
// takeOrWait atomically takes the oldest waiting ticket or, if there is none, queues ours: two players arriving together
// can never both decide to wait.
const takeOrWait = `local t = redis.call('LPOP', KEYS[1]) if t then return t end redis.call('RPUSH', KEYS[1], ARGV[1]) return false`

func (r *Redis) Pair(q string, wait time.Duration, newCode func() string) (string, error) {
	me := ticket()
	v, err := r.Do("EVAL", takeOrWait, "1", "queue:"+q, me)
	if err != nil {
		return "", err
	}
	if t, ok := v.(string); ok {
		code := newCode()
		if _, err := r.Do("RPUSH", "pair:"+t, code); err != nil {
			return "", err
		}
		r.Do("PEXPIRE", "pair:"+t, "60000")
		return code, nil
	}
	secs := strconv.FormatFloat(wait.Seconds(), 'f', 3, 64)
	v, err = r.Do("BLPOP", "pair:"+me, secs)
	if err != nil {
		return "", err
	}
	if arr, ok := v.([]any); ok && len(arr) == 2 {
		return arr[1].(string), nil
	}
	// Timed out: leave the queue. If someone took the ticket in the meantime, the code is already waiting for us.
	r.Do("LREM", "queue:"+q, "0", me)
	if v, err := r.Do("LPOP", "pair:"+me); err == nil && v != nil {
		return v.(string), nil
	}
	return "", nil
}
