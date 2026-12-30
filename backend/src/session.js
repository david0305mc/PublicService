import {ApiError, sha256} from './auth.js';

const DAY = 86400000;
export const SESSION_DAYS = 90;
// Published in the privacy policy. Change both together.
export const INACTIVE_DAYS = 730;
const CLEANUP_ACCOUNTS = 50;
const PREFIX = 'gs_';

function newToken() {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return PREFIX + btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}
const hashOf = token => sha256(`session\0${token}`);

// The Google/Apple ID token is checked once by the caller. Later requests use
// this opaque token; only its hash is stored.
export async function createSession(db, user, now = Date.now()) {
  const token = newToken();
  const expiresAt = now + SESSION_DAYS * DAY;
  await db.batch([
    db.prepare('INSERT OR IGNORE INTO users(id,provider,subject,created_at) VALUES (?,?,?,?)').bind(user.id, user.provider, user.subject, new Date(now).toISOString()),
    // updated_at is the account's last use: a login, a renewed session or a sync.
    db.prepare('INSERT INTO sync_accounts(user_id,generation,updated_at) VALUES (?,?,?) ON CONFLICT(user_id) DO UPDATE SET updated_at = excluded.updated_at').bind(user.id, crypto.randomUUID(), now),
    db.prepare('DELETE FROM sessions WHERE user_id = ? AND expires_at <= ?').bind(user.id, now),
    db.prepare('INSERT INTO sessions(token_hash,user_id,created_at,renewed_at,expires_at) VALUES (?,?,?,?,?)').bind(await hashOf(token), user.id, now, now, expiresAt),
  ]);
  return {account: user.id, provider: user.provider, token, expiresAt};
}

export async function readSession(db, request, now = Date.now()) {
  const header = request.headers.get('authorization') || '';
  if (!header) throw new ApiError(401, 'LOGIN_REQUIRED');
  const token = header.startsWith('Bearer ') ? header.slice(7) : '';
  if (!/^gs_[A-Za-z0-9_-]{43}$/.test(token)) throw new ApiError(401, 'INVALID_SESSION');
  const hash = await hashOf(token);
  const row = await db.prepare(`SELECT s.user_id,s.renewed_at,u.provider FROM sessions s JOIN users u ON u.id = s.user_id
    WHERE s.token_hash = ? AND s.expires_at > ?`).bind(hash, now).first();
  if (!row) throw new ApiError(401, 'INVALID_SESSION');
  // Used sessions stay alive. Renew at most once a day to limit writes.
  if (now - row.renewed_at > DAY) {
    await db.batch([
      db.prepare('UPDATE sessions SET renewed_at = ?, expires_at = ? WHERE token_hash = ?').bind(now, now + SESSION_DAYS * DAY, hash),
      db.prepare('UPDATE sync_accounts SET updated_at = ? WHERE user_id = ?').bind(now, row.user_id),
    ]);
  }
  return {id: row.user_id, provider: row.provider, sessionHash: hash};
}

export async function endSession(db, user) {
  await db.prepare('DELETE FROM sessions WHERE token_hash = ?').bind(user.sessionHash).run();
  return {ok: true};
}

// Explicit deletes do not depend on foreign keys being enforced.
export async function deleteAccount(db, user) {
  await db.batch(['sync_items', 'sync_accounts', 'sync_receipts', 'study_snapshots', 'sessions']
    .map(table => db.prepare(`DELETE FROM ${table} WHERE user_id = ?`).bind(user.id))
    .concat(db.prepare('DELETE FROM users WHERE id = ?').bind(user.id)));
  return {ok: true};
}

// For the web page used without the app. A fresh ID token is enough, so no
// session is opened and asking never creates an account.
export async function deleteAccountByLogin(db, user) {
  const known = await db.prepare('SELECT 1 AS found FROM users WHERE id = ?').bind(user.id).first();
  if (known) await deleteAccount(db, user);
  return {ok: true, deleted: Boolean(known)};
}

// Runs daily. A large backlog is finished over the following days.
export async function deleteInactiveAccounts(db, now = Date.now()) {
  const cutoff = now - INACTIVE_DAYS * DAY;
  const {results} = await db.prepare('SELECT user_id FROM sync_accounts WHERE updated_at <= ? ORDER BY updated_at LIMIT ?').bind(cutoff, CLEANUP_ACCOUNTS).all();
  if (!results.length) return 0;
  const ids = JSON.stringify(results.map(r => r.user_id));
  // The cutoff is checked again inside the transaction, so someone who comes
  // back after the query above keeps the account.
  const removed = await db.batch(['sync_items', 'sync_receipts', 'study_snapshots', 'sessions', 'sync_accounts']
    .map(table => db.prepare(`DELETE FROM ${table} WHERE user_id IN (
      SELECT a.user_id FROM json_each(?) j JOIN sync_accounts a ON a.user_id = j.value WHERE a.updated_at <= ?)`).bind(ids, cutoff))
    .concat(db.prepare(`DELETE FROM users WHERE id IN (SELECT value FROM json_each(?))
      AND NOT EXISTS (SELECT 1 FROM sync_accounts a WHERE a.user_id = users.id)`).bind(ids)));
  return removed.at(-1).meta.changes;
}
