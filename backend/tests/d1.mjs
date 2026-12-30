import {readdir, readFile} from 'node:fs/promises';
import {DatabaseSync} from 'node:sqlite';

// Node's SQLite behind the part of the D1 interface the API uses.
export async function database() {
  const db = new DatabaseSync(':memory:'); db.exec('PRAGMA foreign_keys=ON');
  const folder = new URL('../migrations/', import.meta.url);
  for (const file of (await readdir(folder)).filter(f => f.endsWith('.sql')).sort()) db.exec(await readFile(new URL(file, folder), 'utf8'));
  const binding = {
    withSession(mode) { if (mode !== 'first-primary') throw Error(`Unexpected session ${mode}`); return this; },
    prepare(sql) {
      let args = [];
      return {
        bind(...values) { args = values; return this; },
        async first() { return db.prepare(sql).get(...args) || null; },
        async all() { return {results: db.prepare(sql).all(...args)}; },
        async run() { return this.execute(); },
        execute() { const result = db.prepare(sql).run(...args); return {meta: {changes: result.changes}}; },
      };
    },
    async batch(statements) {
      db.exec('BEGIN');
      try { const result = statements.map(s => s.execute()); db.exec('COMMIT'); return result; } catch (error) { db.exec('ROLLBACK'); throw error; }
    },
  };
  return {db, binding};
}
