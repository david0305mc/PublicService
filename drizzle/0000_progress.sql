CREATE TABLE study_progress (
  owner TEXT PRIMARY KEY NOT NULL,
  revision INTEGER NOT NULL,
  updated TEXT NOT NULL,
  payload TEXT NOT NULL
);
