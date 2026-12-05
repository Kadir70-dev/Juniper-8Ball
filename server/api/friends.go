package api

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net/http"
	"strings"

	"juniper/server/account"
	"juniper/server/kv"
)

// tokenID is what revocation stores: a hash, never the token itself.
func tokenID(tok string) string { s := sha256.Sum256([]byte(tok)); return hex.EncodeToString(s[:16]) }

func bearer(r *http.Request) string {
	if h := r.Header.Get("Authorization"); strings.HasPrefix(h, "Bearer ") {
		return h[7:]
	}
	return ""
}

// signedIn returns the caller's player id, refreshes their presence, and applies the per-player read limit.
func (a *API) signedIn(w http.ResponseWriter, r *http.Request) (string, bool) {
	id, ok := a.Who(r)
	if !ok {
		fail(w, http.StatusUnauthorized, "sign in")
		return "", false
	}
	if !a.read.allow(id) {
		fail(w, http.StatusTooManyRequests, "slow down")
		return "", false
	}
	kv.Seen(a.KV, id)
	return id, true
}

func (a *API) logout(w http.ResponseWriter, r *http.Request) {
	if _, ok := a.signedIn(w, r); !ok {
		return
	}
	kv.Revoke(a.KV, tokenID(bearer(r)), TokenTTL)
	reply(w, http.StatusOK, map[string]any{"ok": true})
}

func (a *API) friends(w http.ResponseWriter, r *http.Request) {
	me, ok := a.signedIn(w, r)
	if !ok {
		return
	}
	list, err := a.Store.Friends(r.Context(), me)
	if err != nil {
		fail(w, http.StatusInternalServerError, "try again")
		return
	}
	for i := range list {
		list[i].Online = list[i].Status == "friends" && kv.Online(a.KV, list[i].ID)
	}
	if list == nil {
		list = []account.Friend{}
	}
	reply(w, http.StatusOK, map[string]any{"friends": list, "code": me[:account.FriendCodeLen]})
}

func (a *API) friendAdd(w http.ResponseWriter, r *http.Request) {
	me, ok := a.signedIn(w, r)
	if !ok {
		return
	}
	var in struct{ Code string }
	if !decode(w, r, &in) {
		return
	}
	other, err := a.Store.FindByCode(r.Context(), in.Code)
	if err == nil {
		var st string
		st, err = a.Store.AddFriend(r.Context(), me, other)
		if err == nil {
			reply(w, http.StatusOK, map[string]any{"status": st, "id": other})
			return
		}
	}
	switch {
	case errors.Is(err, account.ErrSelf), errors.Is(err, account.ErrNoPlayer), errors.Is(err, account.ErrAmbiguous):
		fail(w, http.StatusBadRequest, err.Error())
	default:
		fail(w, http.StatusInternalServerError, "try again")
	}
}

func (a *API) friendRemove(w http.ResponseWriter, r *http.Request) {
	me, ok := a.signedIn(w, r)
	if !ok {
		return
	}
	var in struct{ ID string }
	if !decode(w, r, &in) {
		return
	}
	if err := a.Store.RemoveFriend(r.Context(), me, in.ID); err != nil {
		fail(w, http.StatusInternalServerError, "try again")
		return
	}
	reply(w, http.StatusOK, map[string]any{"ok": true})
}

// invite creates a private room code and offers it to an accepted friend; both then join it over /ws.
func (a *API) invite(w http.ResponseWriter, r *http.Request) {
	me, ok := a.signedIn(w, r)
	if !ok {
		return
	}
	if !a.inv.allow(me) {
		fail(w, http.StatusTooManyRequests, "slow down")
		return
	}
	var in struct {
		ID   string
		Game int
	}
	if !decode(w, r, &in) {
		return
	}
	if in.Game != 9 {
		in.Game = 8
	}
	room := "F" + strings.ToUpper(tokenID(me + in.ID + randomHex())[:5])
	err := a.Store.AddInvite(r.Context(), me, in.ID, room, in.Game)
	switch {
	case errors.Is(err, account.ErrNotFriends):
		fail(w, http.StatusForbidden, err.Error())
	case err != nil:
		fail(w, http.StatusInternalServerError, "try again")
	default:
		reply(w, http.StatusCreated, map[string]any{"room": room, "game": in.Game})
	}
}

func (a *API) invites(w http.ResponseWriter, r *http.Request) {
	me, ok := a.signedIn(w, r)
	if !ok {
		return
	}
	list, err := a.Store.Invites(r.Context(), me)
	if err != nil {
		fail(w, http.StatusInternalServerError, "try again")
		return
	}
	if list == nil {
		list = []account.Invite{}
	}
	reply(w, http.StatusOK, map[string]any{"invites": list})
}
