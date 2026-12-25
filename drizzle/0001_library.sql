CREATE TABLE question_versions (
  question_id TEXT NOT NULL,
  revision INTEGER NOT NULL,
  subject TEXT NOT NULL,
  exam TEXT NOT NULL,
  year INTEGER,
  unit TEXT NOT NULL,
  record TEXT NOT NULL CHECK(json_valid(record)),
  reason TEXT NOT NULL,
  created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY(question_id,revision)
);
--> statement-breakpoint
CREATE INDEX question_search ON question_versions(subject,exam,year,unit);
--> statement-breakpoint
CREATE TABLE reports (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  question_id TEXT NOT NULL,
  reporter TEXT NOT NULL,
  message TEXT NOT NULL,
  response TEXT,
  created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  resolved TEXT
);
--> statement-breakpoint
CREATE INDEX report_status ON reports(resolved,question_id);
