package account

import (
	"context"
	"errors"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"
)

var (
	ErrNoPlayer = errors.New("no such player")
	ErrBanned   = errors.New("player is banned")
	ErrName     = errors.New("name must be 1 to 24 printable characters")
	ErrAuth     = errors.New("wrong id or secret")
)

// Rewards for a rated online rack, decided only here (the client cannot influence them).
const (
	WinCoins      = 40
	WinXP         = 60
	LossXP        = 20
	MinShotsRated = 5 // a rack shorter than this (instant resign, walkover) changes no rating and pays nothing
	MaxRatedPair  = 5 // rated racks between the same two players per 24 hours; more are played unrated (win-trading guard)
)

type Store struct{ pool *pgxpool.Pool }

func Open(ctx context.Context, url string) (*Store, error) {
	pool, err := pgxpool.New(ctx, url)
	if err != nil {
		return nil, err
	}
	if err := pool.Ping(ctx); err != nil {
		pool.Close()
		return nil, err
	}
	if err := Migrate(ctx, pool); err != nil {
		pool.Close()
		return nil, err
	}
	return &Store{pool}, nil
}

func (s *Store) Close() { s.pool.Close() }

type Player struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Region string `json:"region"`
	Rating int    `json:"rating"`
	Games  int    `json:"games"`
	Wins   int    `json:"wins"`
	Losses int    `json:"losses"`
	XP     int    `json:"xp"`
	Coins  int    `json:"coins"`
}

func cleanName(n string) (string, error) {
	n = strings.TrimSpace(n)
	if n == "" || utf8.RuneCountInString(n) > 24 {
		return "", ErrName
	}
	for _, r := range n {
		if r < 32 || r == 127 {
			return "", ErrName
		}
	}
	return n, nil
}

func cleanRegion(r string) string {
	r = strings.ToLower(strings.TrimSpace(r))
	if len(r) != 2 || r[0] < 'a' || r[0] > 'z' || r[1] < 'a' || r[1] > 'z' {
		return "xx"
	}
	return r
}

const playerCols = `id, name, region, rating, games, wins, losses, xp, coins`

func scanPlayer(row pgx.Row) (Player, error) {
	var p Player
	err := row.Scan(&p.ID, &p.Name, &p.Region, &p.Rating, &p.Games, &p.Wins, &p.Losses, &p.XP, &p.Coins)
	if errors.Is(err, pgx.ErrNoRows) {
		return p, ErrNoPlayer
	}
	return p, err
}

// Register creates a player with a fresh id and returns the device secret, which is shown exactly once.
func (s *Store) Register(ctx context.Context, name, region string) (Player, string, error) {
	name, err := cleanName(name)
	if err != nil {
		return Player{}, "", err
	}
	id, secret := NewID(), NewSecret()
	p, err := scanPlayer(s.pool.QueryRow(ctx,
		`INSERT INTO players(id,name,secret_hash,region) VALUES($1,$2,$3,$4) RETURNING `+playerCols, id, name, HashSecret(secret), cleanRegion(region)))
	if err != nil {
		return p, "", err
	}
	return p, secret, nil
}

// Authenticate checks the device secret (constant-time on the stored hash) and returns the player.
func (s *Store) Authenticate(ctx context.Context, id, secret string) (Player, error) {
	var hash string
	var banned bool
	err := s.pool.QueryRow(ctx, `SELECT secret_hash, banned FROM players WHERE id=$1`, id).Scan(&hash, &banned)
	if errors.Is(err, pgx.ErrNoRows) {
		HashSecret(secret) // keep timing similar for unknown ids
		return Player{}, ErrAuth
	}
	if err != nil {
		return Player{}, err
	}
	if !constEq(hash, HashSecret(secret)) {
		return Player{}, ErrAuth
	}
	if banned {
		return Player{}, ErrBanned
	}
	return s.Get(ctx, id)
}

func constEq(a, b string) bool {
	if len(a) != len(b) {
		return false
	}
	var d byte
	for i := 0; i < len(a); i++ {
		d |= a[i] ^ b[i]
	}
	return d == 0
}

func (s *Store) Get(ctx context.Context, id string) (Player, error) {
	return scanPlayer(s.pool.QueryRow(ctx, `SELECT `+playerCols+` FROM players WHERE id=$1`, id))
}

func (s *Store) IsBanned(ctx context.Context, id string) bool {
	var b bool
	s.pool.QueryRow(ctx, `SELECT banned FROM players WHERE id=$1`, id).Scan(&b)
	return b
}

func (s *Store) Ban(ctx context.Context, id string, banned bool) error {
	_, err := s.pool.Exec(ctx, `UPDATE players SET banned=$2 WHERE id=$1`, id, banned)
	return err
}

// Post appends one ledger entry atomically and returns the new balance. The same (player, ref) is never applied twice.
func (s *Store) Post(ctx context.Context, player string, kind Kind, delta int, ref string) (int, error) {
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return 0, err
	}
	defer tx.Rollback(ctx)
	bal, err := post(ctx, tx, player, kind, delta, ref)
	if err != nil {
		return bal, err
	}
	return bal, tx.Commit(ctx)
}

func post(ctx context.Context, tx pgx.Tx, player string, kind Kind, delta int, ref string) (int, error) {
	if !validKind(kind) {
		return 0, ErrKind
	}
	if ref == "" {
		return 0, ErrDuplicate
	}
	var bal int
	if err := tx.QueryRow(ctx, `SELECT coins FROM players WHERE id=$1 FOR UPDATE`, player).Scan(&bal); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return 0, ErrNoPlayer
		}
		return 0, err
	}
	if bal+delta < 0 {
		return bal, ErrFunds
	}
	if _, err := tx.Exec(ctx, `INSERT INTO ledger(player,kind,delta,ref,balance) VALUES($1,$2,$3,$4,$5)`, player, string(kind), delta, ref, bal+delta); err != nil {
		var pe *pgconn.PgError
		if errors.As(err, &pe) && pe.Code == "23505" {
			return bal, ErrDuplicate
		}
		return bal, err
	}
	if _, err := tx.Exec(ctx, `UPDATE players SET coins=$2 WHERE id=$1`, player, bal+delta); err != nil {
		return bal, err
	}
	return bal + delta, nil
}

func (s *Store) History(ctx context.Context, player string, limit int) ([]Entry, error) {
	rows, err := s.pool.Query(ctx, `SELECT player,kind,delta,ref,balance FROM ledger WHERE player=$1 ORDER BY id DESC LIMIT $2`, player, limit)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Entry
	for rows.Next() {
		var e Entry
		var k string
		if err := rows.Scan(&e.Player, &k, &e.Delta, &e.Ref, &e.Balance); err != nil {
			return nil, err
		}
		e.Kind = Kind(k)
		out = append(out, e)
	}
	return out, rows.Err()
}

// Result is one finished online rack, reported by the room that ran it.
type Result struct {
	Ref    string    // "room:game", unique
	Player [2]string // player ids by seat; "" for an anonymous seat (such a rack is never rated)
	Winner int       // seat
	Reason string    // "", "resign", "timeouts", "abandoned"
	Shots  int
	Digest string
}

type Outcome struct {
	Rated  bool
	Rating [2]int // new ratings by seat
	Delta  [2]int
	Coins  int // paid to the winner
	Reason string
}

// Apply records a finished rack: match row, rating, stats, xp and the winner's coins, in one transaction. Applying the same
// Ref twice returns ErrDuplicate and changes nothing.
func (s *Store) Apply(ctx context.Context, r Result) (Outcome, error) {
	var out Outcome
	if r.Winner < 0 || r.Winner > 1 {
		return out, errors.New("no winner")
	}
	tx, err := s.pool.Begin(ctx)
	if err != nil {
		return out, err
	}
	defer tx.Rollback(ctx)
	both := r.Player[0] != "" && r.Player[1] != "" && r.Player[0] != r.Player[1]
	// lock both rows in a fixed order so two racks finishing together cannot deadlock (before any insert that references them)
	ids := []string{r.Player[0], r.Player[1]}
	if ids[0] > ids[1] {
		ids[0], ids[1] = ids[1], ids[0]
	}
	type row struct{ rating, games int }
	rows := map[string]row{}
	if both {
		for _, id := range ids {
			var x row
			if err := tx.QueryRow(ctx, `SELECT rating, games FROM players WHERE id=$1 FOR UPDATE`, id).Scan(&x.rating, &x.games); err != nil {
				return out, err
			}
			rows[id] = x
		}
	}
	rated := both && r.Shots >= MinShotsRated
	if rated {
		var n int
		if err := tx.QueryRow(ctx, `SELECT count(*) FROM matches WHERE rated AND created_at > now() - interval '24 hours'
			AND ((p0=$1 AND p1=$2) OR (p0=$2 AND p1=$1))`, r.Player[0], r.Player[1]).Scan(&n); err != nil {
			return out, err
		}
		if n >= MaxRatedPair {
			rated, out.Reason = false, "pair_limit"
		}
	} else if both {
		out.Reason = "too_short"
	}
	p0, p1 := nullable(r.Player[0]), nullable(r.Player[1])
	var matchID int64
	err = tx.QueryRow(ctx, `INSERT INTO matches(ref,p0,p1,winner,reason,shots,rated,digest) VALUES($1,$2,$3,$4,$5,$6,false,$7) RETURNING id`,
		r.Ref, p0, p1, r.Winner, r.Reason, r.Shots, r.Digest).Scan(&matchID)
	if err != nil {
		var pe *pgconn.PgError
		if errors.As(err, &pe) && pe.Code == "23505" {
			return out, ErrDuplicate
		}
		return out, err
	}
	if !rated {
		out.Rated = false
		return out, tx.Commit(ctx)
	}
	w, l := r.Player[r.Winner], r.Player[1-r.Winner]
	nw, nl := Elo(rows[w].rating, rows[l].rating, rows[w].games, rows[l].games)
	upd := func(id string, rating int, won bool, xp int) error {
		wi, li := 0, 1
		if won {
			wi, li = 1, 0
		}
		_, err := tx.Exec(ctx, `UPDATE players SET rating=$2, games=games+1, wins=wins+$3, losses=losses+$4, xp=xp+$5, last_seen=now() WHERE id=$1`, id, rating, wi, li, xp)
		return err
	}
	if err := upd(w, nw, true, WinXP); err != nil {
		return out, err
	}
	if err := upd(l, nl, false, LossXP); err != nil {
		return out, err
	}
	if _, err := post(ctx, tx, w, KindMatchWin, WinCoins, "match:"+r.Ref); err != nil {
		return out, err
	}
	out.Rated, out.Coins = true, WinCoins
	out.Rating[r.Winner], out.Rating[1-r.Winner] = nw, nl
	out.Delta[r.Winner], out.Delta[1-r.Winner] = nw-rows[w].rating, nl-rows[l].rating
	if _, err := tx.Exec(ctx, `UPDATE matches SET rated=true, rating_d0=$2, rating_d1=$3 WHERE id=$1`, matchID, out.Delta[0], out.Delta[1]); err != nil {
		return out, err
	}
	return out, tx.Commit(ctx)
}

func nullable(s string) any {
	if s == "" {
		return nil
	}
	return s
}

type Rank struct {
	Pos    int    `json:"pos"`
	ID     string `json:"id"`
	Name   string `json:"name"`
	Rating int    `json:"rating"`
	Games  int    `json:"games"`
	Region string `json:"region"`
}

// Leaderboard lists the best rated players; region "" is global. Players with fewer than 5 rated games are not listed.
func (s *Store) Leaderboard(ctx context.Context, region string, limit int) ([]Rank, error) {
	if limit < 1 || limit > 100 {
		limit = 50
	}
	q := `SELECT id,name,rating,games,region FROM players WHERE games>=5 AND NOT banned`
	args := []any{limit}
	if region != "" {
		q += ` AND region=$2`
		args = append(args, cleanRegion(region))
	}
	rows, err := s.pool.Query(ctx, q+` ORDER BY rating DESC, games DESC, id LIMIT $1`, args...)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []Rank
	for rows.Next() {
		var r Rank
		if err := rows.Scan(&r.ID, &r.Name, &r.Rating, &r.Games, &r.Region); err != nil {
			return nil, err
		}
		r.Pos = len(out) + 1
		out = append(out, r)
	}
	return out, rows.Err()
}

var _ = time.Second
