package account

import (
	"context"
	"errors"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
)

var (
	ErrSelf       = errors.New("that is your own code")
	ErrAmbiguous  = errors.New("code matches more than one player")
	ErrNotFriends = errors.New("you are not friends")
)

// FriendCodeLen is how much of a player id is shown and accepted as a friend code.
const FriendCodeLen = 10

const InviteTTL = 5 * time.Minute

type Friend struct {
	ID     string `json:"id"`
	Name   string `json:"name"`
	Rating int    `json:"rating"`
	Status string `json:"status"` // friends, incoming (they asked you), outgoing (you asked them)
	Online bool   `json:"online"`
}

type Invite struct {
	ID      int64     `json:"id"`
	From    string    `json:"from"`
	Name    string    `json:"name"`
	Room    string    `json:"room"`
	Game    int       `json:"game"`
	Expires time.Time `json:"expires"`
}

// FindByCode resolves a friend code (a prefix of the player id, at least FriendCodeLen characters).
func (s *Store) FindByCode(ctx context.Context, code string) (string, error) {
	code = strings.ToLower(strings.TrimSpace(code))
	if len(code) < FriendCodeLen || len(code) > 32 {
		return "", ErrNoPlayer
	}
	rows, err := s.pool.Query(ctx, `SELECT id FROM players WHERE id LIKE $1 AND NOT banned LIMIT 2`, code+"%")
	if err != nil {
		return "", err
	}
	ids, err := pgx.CollectRows(rows, pgx.RowTo[string])
	switch {
	case err != nil:
		return "", err
	case len(ids) == 0:
		return "", ErrNoPlayer
	case len(ids) > 1:
		return "", ErrAmbiguous
	}
	return ids[0], nil
}

// AddFriend: me asks other. If other already asked me, the friendship is accepted. Returns the resulting status.
// Uses the directional friends table from 001_init.sql (row a->b means a asked b).
func (s *Store) AddFriend(ctx context.Context, me, other string) (string, error) {
	if me == other {
		return "", ErrSelf
	}
	tag, err := s.pool.Exec(ctx, `UPDATE friends SET status='accepted' WHERE a=$1 AND b=$2`, other, me)
	if err != nil {
		return "", err
	}
	if tag.RowsAffected() == 1 {
		return "accepted", nil
	}
	var status string
	err = s.pool.QueryRow(ctx, `INSERT INTO friends(a,b,status) VALUES($1,$2,'pending')
		ON CONFLICT (a,b) DO UPDATE SET status=friends.status RETURNING status`, me, other).Scan(&status)
	return status, err
}

func (s *Store) RemoveFriend(ctx context.Context, me, other string) error {
	_, err := s.pool.Exec(ctx, `DELETE FROM friends WHERE (a=$1 AND b=$2) OR (a=$2 AND b=$1)`, me, other)
	return err
}

func (s *Store) Friends(ctx context.Context, me string) ([]Friend, error) {
	rows, err := s.pool.Query(ctx, `SELECT p.id, p.name, p.rating,
		CASE WHEN f.status='accepted' THEN 'friends' WHEN f.a=$1 THEN 'outgoing' ELSE 'incoming' END
		FROM friends f JOIN players p ON p.id = CASE WHEN f.a=$1 THEN f.b ELSE f.a END
		WHERE (f.a=$1 OR f.b=$1) AND NOT p.banned ORDER BY 4, p.name`, me)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(r pgx.CollectableRow) (Friend, error) {
		var f Friend
		return f, r.Scan(&f.ID, &f.Name, &f.Rating, &f.Status)
	})
}

// AddInvite records an invitation from me to a friend for a private room.
func (s *Store) AddInvite(ctx context.Context, me, friend, room string, game int) error {
	var ok bool
	if err := s.pool.QueryRow(ctx, `SELECT EXISTS(SELECT 1 FROM friends WHERE ((a=$1 AND b=$2) OR (a=$2 AND b=$1)) AND status='accepted')`, me, friend).Scan(&ok); err != nil {
		return err
	}
	if !ok {
		return ErrNotFriends
	}
	_, err := s.pool.Exec(ctx, `INSERT INTO invites(from_id,to_id,room,game,expires_at) VALUES($1,$2,$3,$4,now()+$5::interval)`,
		me, friend, room, game, InviteTTL.String())
	return err
}

func (s *Store) Invites(ctx context.Context, me string) ([]Invite, error) {
	rows, err := s.pool.Query(ctx, `SELECT i.id, i.from_id, p.name, i.room, i.game, i.expires_at FROM invites i
		JOIN players p ON p.id=i.from_id WHERE i.to_id=$1 AND i.expires_at > now() ORDER BY i.id DESC LIMIT 10`, me)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(r pgx.CollectableRow) (Invite, error) {
		var v Invite
		return v, r.Scan(&v.ID, &v.From, &v.Name, &v.Room, &v.Game, &v.Expires)
	})
}
