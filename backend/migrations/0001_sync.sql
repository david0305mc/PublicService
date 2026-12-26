CREATE TABLE app_metadata (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
INSERT INTO app_metadata (key,value) VALUES ('schema_version','1');

CREATE TABLE users (
  id TEXT PRIMARY KEY,
  provider TEXT NOT NULL CHECK (provider IN ('google','apple')),
  subject TEXT NOT NULL,
  created_at TEXT NOT NULL,
  UNIQUE (provider,subject)
);

CREATE TABLE study_snapshots (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  revision INTEGER NOT NULL CHECK (revision > 0),
  payload TEXT NOT NULL CHECK (json_valid(payload)),
  updated_at TEXT NOT NULL,
  device_id TEXT NOT NULL,
  last_mutation_id TEXT NOT NULL,
  last_request_hash TEXT NOT NULL
);

CREATE TABLE sync_receipts (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  mutation_id TEXT NOT NULL,
  request_hash TEXT NOT NULL,
  revision INTEGER NOT NULL CHECK (revision > 0),
  updated_at TEXT NOT NULL,
  PRIMARY KEY (user_id,mutation_id)
);
CREATE INDEX sync_receipts_user_updated ON sync_receipts(user_id,updated_at);
