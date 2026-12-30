-- Stage 1 sync: one row per learning item (last writer wins) and app sessions.
-- study_snapshots and sync_receipts are no longer written. They stay in place
-- so an applied migration never removes data.
CREATE TABLE sessions (
  token_hash TEXT PRIMARY KEY,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at INTEGER NOT NULL,
  renewed_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE INDEX sessions_user ON sessions(user_id);

-- generation changes when an account is deleted and created again, so a phone
-- with an old cursor knows it must send everything once more.
CREATE TABLE sync_accounts (
  user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  generation TEXT NOT NULL,
  seq INTEGER NOT NULL DEFAULT 0,
  quota_day TEXT NOT NULL DEFAULT '',
  quota_used INTEGER NOT NULL DEFAULT 0,
  updated_at INTEGER NOT NULL
);

-- value is NULL for a deleted item. The row remains so the deletion spreads.
CREATE TABLE sync_items (
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  item TEXT NOT NULL,
  value TEXT CHECK (value IS NULL OR json_valid(value)),
  changed_at INTEGER NOT NULL,
  seq INTEGER NOT NULL,
  PRIMARY KEY (user_id, item)
) WITHOUT ROWID;
CREATE INDEX sync_items_changes ON sync_items(user_id, seq, item);

UPDATE app_metadata SET value = '2' WHERE key = 'schema_version';
