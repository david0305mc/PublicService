import {ApiError} from './auth.js';

export const MAX_BODY_BYTES = 600000;
export const MAX_ITEMS = 500;
export const PAGE_SIZE = 1000;
export const DAILY_ITEMS = 30000;
const FUTURE_MS = 60000;
const MAX_VALUE_CHARS = 8000;
export const MAX_DAY_POINTS = 700;

const object = v => !!v && typeof v === 'object' && !Array.isArray(v);
const whole = (v, max = Number.MAX_SAFE_INTEGER) => Number.isSafeInteger(v) && v >= 0 && v <= max;
const day = v => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v)) && new Date(v).toISOString().startsWith(v);
const text = (v, max) => typeof v === 'string' && v.length <= max;
const only = (v, keys) => Object.keys(v).every(k => keys.includes(k));
const number = (v, max) => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= max;

const settings = {
  programId: v => text(v, 80), trackId: v => text(v, 80), year: v => whole(v, 9999),
  dailyGoal: v => whole(v, 1000), targetScore: v => number(v, 1000), targetDate: v => text(v, 20),
  historyCertified: v => typeof v === 'boolean', mobileExamConfigured: v => typeof v === 'boolean',
  mobileExamSources: v => Array.isArray(v) && v.length <= 30 && v.every(s => text(s, 60)),
};
// Only what the next phone needs. Answers, names and e-mail are not accepted.
const kinds = {
  review: v => object(v) && only(v, ['s', 'd', 'c', 'f', 'n', 'l', 'w']) && whole(v.s, 4) && day(v.d) &&
    typeof v.c === 'boolean' && ['sure', 'unsure', 'unknown'].includes(v.f) && whole(v.n, 1e6) && (v.w === undefined || whole(v.w, v.n)) && (v.l === undefined || day(v.l)),
  star: v => v === true,
  // Short codes of the questions that earned a point on one day.
  points: (v, key) => day(key) && Array.isArray(v) && v.length > 0 && v.length <= MAX_DAY_POINTS &&
    v.every(c => typeof c === 'string' && /^[\w-]{8}$/.test(c)) && new Set(v).size === v.length,
  pin: v => v === true,
  resume: v => object(v) && only(v, ['i', 'h']) && whole(v.i, 9999) && typeof v.h === 'string' && /^[\w-]{8}$/.test(v.h),
  day: (v, key) => day(key.slice(0, 10)) && /^:[\w-]{8}$/.test(key.slice(10)) &&
    object(v) && only(v, ['n', 'c', 'u']) && whole(v.n, 1e6) && v.n > 0 && whole(v.c, v.n) && whole(v.u, v.n),
  paper: v => v === true,
  setting: (v, key) => Object.hasOwn(settings, key) && settings[key](v),
  mock: v => object(v) && only(v, ['title', 'profile', 'paperId', 'finishedAt', 'score', 'thresholdMet', 'expired', 'usedMs', 'subjects']) &&
    text(v.title, 200) && text(v.profile, 60) && text(v.paperId, 240) && whole(v.finishedAt) && number(v.score, 100) &&
    typeof v.thresholdMet === 'boolean' && typeof v.expired === 'boolean' && whole(v.usedMs, 9000000) &&
    object(v.subjects) && Object.keys(v.subjects).length <= 20 && Object.entries(v.subjects).every(([k, s]) =>
      text(k, 80) && object(s) && only(s, ['score', 'total', 'correct']) && number(s.score, 100) && whole(s.total, 200) && whole(s.correct, s.total)),
};

export function validateItem(row) {
  if (!object(row) || !text(row.item, 260) || !whole(row.changedAt) || row.changedAt < 1 || row.value === undefined) return false;
  const split = row.item.indexOf(':');
  const kind = row.item.slice(0, split), key = row.item.slice(split + 1);
  if (split < 1 || !Object.hasOwn(kinds, kind) || !/^[^\s\p{Cc}]+$/u.test(key)) return false;
  // Points are only ever added, so no phone can take them from the others.
  return row.value === null ? kind !== 'points' && (kind !== 'setting' || Object.hasOwn(settings, key))
    : kinds[kind](row.value, key) && JSON.stringify(row.value).length <= MAX_VALUE_CHARS;
}

export function validateSync(body) {
  if (!object(body) || !whole(body.cursor) || !(body.generation === null || text(body.generation, 60)) ||
      (body.generation === null && body.cursor !== 0) || !Array.isArray(body.items) || body.items.length > MAX_ITEMS ||
      !body.items.every(validateItem) || new Set(body.items.map(r => r.item)).size !== body.items.length) {
    throw new ApiError(400, 'INVALID_SYNC');
  }
  return body;
}

export async function readBody(request) {
  if (request.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'application/json') throw new ApiError(415, 'JSON_REQUIRED');
  const declared = request.headers.get('content-length');
  if (declared && (!/^\d+$/.test(declared) || Number(declared) > MAX_BODY_BYTES)) throw new ApiError(413, 'BODY_TOO_LARGE');
  if (!request.body) throw new ApiError(400, 'INVALID_JSON');
  const reader = request.body.getReader();
  const chunks = []; let size = 0;
  for (;;) {
    const {done, value} = await reader.read(); if (done) break;
    size += value.byteLength;
    if (size > MAX_BODY_BYTES) { await reader.cancel(); throw new ApiError(413, 'BODY_TOO_LARGE'); }
    chunks.push(value);
  }
  const joined = new Uint8Array(size); let offset = 0;
  for (const chunk of chunks) { joined.set(chunk, offset); offset += chunk.length; }
  try { return JSON.parse(new TextDecoder('utf-8', {fatal: true}).decode(joined)); } catch { throw new ApiError(400, 'INVALID_JSON'); }
}

/// Stores the changed items, then returns everything after the phone's cursor.
/// Sending the same request again changes nothing, so retries are safe.
export async function sync(db, user, raw, now = Date.now()) {
  const body = validateSync(raw);
  const account = () => db.prepare('SELECT generation,seq,quota_day,quota_used FROM sync_accounts WHERE user_id = ?').bind(user.id).first();
  let state = await account();
  if (!state) throw new ApiError(401, 'INVALID_SESSION');
  if (body.generation !== null && (body.generation !== state.generation || body.cursor > state.seq)) throw new ApiError(409, 'RESYNC_REQUIRED');
  if (body.items.length) {
    const today = new Date(now).toISOString().slice(0, 10);
    if ((state.quota_day === today ? state.quota_used : 0) + body.items.length > DAILY_ITEMS) throw new ApiError(429, 'DAILY_LIMIT');
    // A phone clock set in the future must not win forever.
    const rows = JSON.stringify(body.items.map(r => [r.item, r.value === null ? null : JSON.stringify(r.value), Math.min(r.changedAt, now + FUTURE_MS)]));
    // D1 runs a batch as one transaction: the new seq and its rows appear together.
    await db.batch([
      db.prepare(`UPDATE sync_accounts SET seq = seq + 1, updated_at = ?,
        quota_used = CASE WHEN quota_day = ? THEN quota_used ELSE 0 END + ?, quota_day = ? WHERE user_id = ?`)
        .bind(now, today, body.items.length, today, user.id),
      db.prepare(`INSERT INTO sync_items(user_id,item,value,changed_at,seq)
        SELECT a.user_id, json_extract(j.value,'$[0]'), json_extract(j.value,'$[1]'), json_extract(j.value,'$[2]'), a.seq
        FROM json_each(?) j JOIN sync_accounts a ON a.user_id = ? WHERE true
        ON CONFLICT(user_id,item) DO UPDATE SET
          value = CASE WHEN excluded.item GLOB 'points:*' THEN (SELECT json_group_array(code) FROM (
            SELECT value AS code FROM json_each(sync_items.value) UNION SELECT value FROM json_each(excluded.value) ORDER BY code LIMIT ${MAX_DAY_POINTS}))
            ELSE excluded.value END,
          changed_at = max(excluded.changed_at, sync_items.changed_at), seq = excluded.seq
        WHERE CASE WHEN excluded.item GLOB 'points:*'
          THEN EXISTS (SELECT 1 FROM json_each(excluded.value) WHERE value NOT IN (SELECT value FROM json_each(sync_items.value)))
          ELSE excluded.changed_at > sync_items.changed_at END`).bind(rows, user.id),
    ]);
    state = await account();
    if (!state) throw new ApiError(401, 'INVALID_SESSION');
  }
  const {results} = await db.prepare(`SELECT item,value,changed_at,seq FROM sync_items INDEXED BY sync_items_changes
    WHERE user_id = ? AND seq > ? ORDER BY seq, item LIMIT ?`).bind(user.id, body.cursor, PAGE_SIZE + 1).all();
  const more = results.length > PAGE_SIZE;
  // Rows saved together share a seq. Never cut such a group: one request saves
  // at most MAX_ITEMS rows, so a full page always holds a complete group.
  const last = more ? results[PAGE_SIZE].seq : null;
  const page = more ? results.filter(r => r.seq < last) : results;
  return {
    account: user.id, generation: state.generation, serverTime: now, more,
    cursor: more ? page.at(-1).seq : Math.max(state.seq, body.cursor),
    items: page.map(r => ({item: r.item, value: r.value === null ? null : JSON.parse(r.value), changedAt: r.changed_at})),
  };
}
