CREATE TABLE players (
  id          char(32) PRIMARY KEY,
  name        text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 24),
  secret_hash char(64) NOT NULL,
  region      text NOT NULL DEFAULT 'xx',
  rating      int  NOT NULL DEFAULT 1200 CHECK (rating >= 100),
  games       int  NOT NULL DEFAULT 0,
  wins        int  NOT NULL DEFAULT 0,
  losses      int  NOT NULL DEFAULT 0,
  xp          int  NOT NULL DEFAULT 0,
  coins       int  NOT NULL DEFAULT 500 CHECK (coins >= 0),
  banned      boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now(),
  last_seen   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX players_rating ON players (rating DESC);
CREATE INDEX players_region_rating ON players (region, rating DESC);

-- Append-only. One row per (player, ref) makes every credit idempotent. No update or delete is ever issued by the server.
CREATE TABLE ledger (
  id         bigserial PRIMARY KEY,
  player     char(32) NOT NULL REFERENCES players(id),
  kind       text NOT NULL CHECK (kind IN ('match_win','daily','mission','tournament','shop','refill')),
  delta      int  NOT NULL,
  ref        text NOT NULL,
  balance    int  NOT NULL CHECK (balance >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (player, ref)
);

CREATE TABLE matches (
  id         bigserial PRIMARY KEY,
  ref        text NOT NULL UNIQUE,            -- room:game, makes result processing idempotent
  p0         char(32) REFERENCES players(id),
  p1         char(32) REFERENCES players(id),
  winner     smallint NOT NULL,
  reason     text NOT NULL,
  shots      int NOT NULL,
  rated      boolean NOT NULL,
  rating_d0  int NOT NULL DEFAULT 0,
  rating_d1  int NOT NULL DEFAULT 0,
  digest     text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX matches_p0 ON matches (p0, created_at DESC);
CREATE INDEX matches_p1 ON matches (p1, created_at DESC);

CREATE TABLE inventory (
  player char(32) NOT NULL REFERENCES players(id),
  item   text NOT NULL,
  kind   text NOT NULL,
  equipped boolean NOT NULL DEFAULT false,
  source text NOT NULL DEFAULT 'shop',
  PRIMARY KEY (player, item)
);

CREATE TABLE friends (
  a      char(32) NOT NULL REFERENCES players(id),
  b      char(32) NOT NULL REFERENCES players(id),
  status text NOT NULL CHECK (status IN ('pending','accepted')),  -- a asked b
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (a, b),
  CHECK (a <> b)
);
