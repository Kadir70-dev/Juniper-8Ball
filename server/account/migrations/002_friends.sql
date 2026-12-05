-- friends exists since 001_init.sql (row a->b: a asked b; status pending until b asks back or accepts).
CREATE INDEX friends_b ON friends (b);

-- Invitations to a private room. Only between accepted friends; expire after a few minutes.
CREATE TABLE invites (
  id         bigserial PRIMARY KEY,
  from_id    char(32) NOT NULL REFERENCES players(id),
  to_id      char(32) NOT NULL REFERENCES players(id),
  room       text NOT NULL,
  game       int NOT NULL CHECK (game IN (8, 9)),
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL
);
CREATE INDEX invites_to ON invites (to_id, expires_at);
