package account

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"strconv"
	"strings"
	"time"
)

var ErrToken = errors.New("invalid or expired token")

// NewID returns a random 128-bit player id (32 hex characters). Ids are never derived from names.
func NewID() string {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return hex.EncodeToString(b)
}

// NewSecret returns the random device secret a client keeps to prove it owns a player id.
func NewSecret() string {
	b := make([]byte, 32)
	if _, err := rand.Read(b); err != nil {
		panic(err)
	}
	return base64.RawURLEncoding.EncodeToString(b)
}

// HashSecret is what the server stores instead of the secret.
func HashSecret(secret string) string {
	h := sha256.Sum256([]byte(secret))
	return hex.EncodeToString(h[:])
}

// Signer issues and checks short-lived session tokens: id.expiry.signature (HMAC-SHA256).
type Signer struct {
	key []byte
	now func() time.Time
}

func NewSigner(key []byte) *Signer {
	if len(key) < 32 {
		panic("account: signing key must be at least 32 bytes")
	}
	return &Signer{key: key, now: time.Now}
}

func (s *Signer) mac(msg string) string {
	m := hmac.New(sha256.New, s.key)
	m.Write([]byte(msg))
	return base64.RawURLEncoding.EncodeToString(m.Sum(nil))
}

func (s *Signer) Issue(id string, ttl time.Duration) string {
	body := id + "." + strconv.FormatInt(s.now().Add(ttl).Unix(), 10)
	return body + "." + s.mac(body)
}

// Verify returns the player id of a valid, unexpired token.
func (s *Signer) Verify(tok string) (string, error) {
	i := strings.LastIndex(tok, ".")
	if i < 0 {
		return "", ErrToken
	}
	body, sig := tok[:i], tok[i+1:]
	if !hmac.Equal([]byte(sig), []byte(s.mac(body))) {
		return "", ErrToken
	}
	parts := strings.Split(body, ".")
	if len(parts) != 2 || len(parts[0]) != 32 {
		return "", ErrToken
	}
	exp, err := strconv.ParseInt(parts[1], 10, 64)
	if err != nil || s.now().Unix() > exp {
		return "", ErrToken
	}
	return parts[0], nil
}
