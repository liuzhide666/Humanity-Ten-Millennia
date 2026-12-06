-- Cloudflare D1 Migration 0001 (Hardened v2.5.1 / DEC-0009)
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
  user_id TEXT PRIMARY KEY CHECK(length(trim(user_id)) > 0),
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE IF NOT EXISTS worlds (
  world_id TEXT PRIMARY KEY CHECK(length(trim(world_id)) > 0),
  owner_user_id TEXT NOT NULL REFERENCES users(user_id),
  title TEXT NOT NULL CHECK(length(trim(title)) > 0),
  game_version TEXT NOT NULL,
  engine_version TEXT NOT NULL,
  model_version TEXT NOT NULL,
  save_schema_version INTEGER NOT NULL DEFAULT 1 CHECK(save_schema_version >= 1),
  world_seed TEXT NOT NULL,
  current_tick INTEGER NOT NULL DEFAULT 0 CHECK(current_tick >= 0),
  current_revision INTEGER NOT NULL DEFAULT 1 CHECK(current_revision >= 1),
  model_config_hash TEXT NOT NULL,
  data_pack_hash TEXT NOT NULL,
  world_state_hash TEXT NOT NULL,
  snapshot_hash TEXT NOT NULL,
  payload_storage TEXT NOT NULL CHECK(payload_storage IN ('D1_INLINE', 'R2_OBJECT')),
  payload_json TEXT,
  r2_object_key TEXT,
  updated_at TEXT NOT NULL DEFAULT (datetime('now')),
  UNIQUE(world_id, owner_user_id),
  CHECK(
    (payload_storage = 'D1_INLINE' AND payload_json IS NOT NULL AND length(trim(payload_json)) > 0)
    OR
    (payload_storage = 'R2_OBJECT' AND r2_object_key IS NOT NULL AND length(trim(r2_object_key)) > 0)
  )
);

CREATE TABLE IF NOT EXISTS world_conflict_branches (
  branch_id TEXT PRIMARY KEY CHECK(length(trim(branch_id)) > 0),
  source_world_id TEXT NOT NULL,
  owner_user_id TEXT NOT NULL,
  base_revision INTEGER NOT NULL CHECK(base_revision >= 1),
  client_snapshot_hash TEXT NOT NULL,
  payload_json TEXT NOT NULL CHECK(length(trim(payload_json)) > 0),
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  FOREIGN KEY (source_world_id, owner_user_id) REFERENCES worlds(world_id, owner_user_id)
);

CREATE INDEX IF NOT EXISTS idx_worlds_owner ON worlds(owner_user_id, updated_at DESC);
