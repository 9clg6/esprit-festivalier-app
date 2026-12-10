CREATE TABLE devices (
  token      TEXT PRIMARY KEY,
  platform   TEXT NOT NULL CHECK (platform IN ('ios')),
  created_at TEXT NOT NULL DEFAULT (datetime('now'))
);
