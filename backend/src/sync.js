import {ApiError, sha256} from './auth.js';

export const MAX_BODY_BYTES = 1200000;
const object = v => !!v && typeof v === 'object' && !Array.isArray(v);
const id = v => typeof v === 'string' && /^[A-Za-z0-9:_-]{1,160}$/.test(v);
const day = v => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v));
export function validatePush(body, account) {
  if (!object(body) || body.account !== account) throw new ApiError(403, 'ACCOUNT_MISMATCH');
  if (!Number.isSafeInteger(body.baseRevision) || body.baseRevision < 0 || body.baseRevision >= Number.MAX_SAFE_INTEGER || !id(body.deviceId) || !id(body.mutationId)) throw new ApiError(400, 'INVALID_SYNC');
  const s = body.state;
  if (!object(s) || s.version !== 1 || !object(s.settings) || !object(s.progress) || !Array.isArray(s.attempts) || !Array.isArray(s.bookmarks) ||
      s.attempts.length > 50000 || Object.keys(s.progress).length > 20000 || s.bookmarks.length > 20000 || !s.bookmarks.every(id) ||
      !Object.entries(s.progress).every(([key,p]) => id(key) && object(p) && Number.isInteger(p.stage) && p.stage >= 0 && p.stage <= 4 && day(p.due) && typeof p.correct === 'boolean' && Number.isSafeInteger(p.count) && p.count >= 0) ||
      !s.attempts.every(a => object(a) && id(a.questionId) && typeof a.correct === 'boolean' && day(a.day) && ['sure','unsure','unknown'].includes(a.confidence))) throw new ApiError(400, 'INVALID_STATE');
  // Preserve shared backup fields but keep in-progress screens device-local.
  const state = {...s, session: null, mobileSession: null, mock: s.mock?.finished ? s.mock : null};
  delete state.mobileBeforeRestore;
  delete state.mobileBeforeMerge;
  const payload = JSON.stringify(state);
  if (new TextEncoder().encode(payload).length > 1048576) throw new ApiError(413, 'STATE_TOO_LARGE');
  return {...body, payload};
}
export async function readBody(request) {
  if (request.headers.get('content-type')?.split(';')[0].trim().toLowerCase() !== 'application/json') throw new ApiError(415, 'JSON_REQUIRED');
  const declared = request.headers.get('content-length');
  if (declared && (!/^\d+$/.test(declared) || Number(declared) > MAX_BODY_BYTES)) throw new ApiError(413, 'BODY_TOO_LARGE');
  if (!request.body) throw new ApiError(400, 'INVALID_JSON');
  const reader = request.body.getReader();
  const chunks = []; let size = 0;
  for (;;) {
    const {done,value} = await reader.read(); if (done) break;
    size += value.byteLength;
    if (size > MAX_BODY_BYTES) { await reader.cancel(); throw new ApiError(413, 'BODY_TOO_LARGE'); }
    chunks.push(value);
  }
  const joined = new Uint8Array(size); let offset = 0;
  for (const chunk of chunks) { joined.set(chunk, offset); offset += chunk.length; }
  try { return JSON.parse(new TextDecoder('utf-8', {fatal:true}).decode(joined)); } catch { throw new ApiError(400, 'INVALID_JSON'); }
}
export async function pull(db, user) {
  const row = await db.prepare('SELECT revision,payload,updated_at FROM study_snapshots WHERE user_id = ?').bind(user.id).first();
  return row ? {account:user.id,revision:row.revision,updatedAt:row.updated_at,state:JSON.parse(row.payload)} : {account:user.id,revision:0,state:null};
}
export async function push(db, user, raw, now = new Date().toISOString()) {
  const body = validatePush(raw, user.id);
  const hash = await sha256(JSON.stringify([body.baseRevision,body.deviceId,body.payload]));
  const receiptQuery = () => db.prepare('SELECT request_hash,revision,updated_at FROM sync_receipts WHERE user_id = ? AND mutation_id = ?').bind(user.id,body.mutationId).first();
  const reply = row => {
    if (row.request_hash !== hash) throw new ApiError(409, 'MUTATION_REUSED');
    return {account:user.id,mutationId:body.mutationId,revision:row.revision,updatedAt:row.updated_at};
  };
  const existing = await receiptQuery();
  if (existing) return {...reply(existing),replayed:true};
  // D1 batch is atomic. The revision comparison and receipt guard also live in
  // SQL, so concurrent devices cannot silently overwrite each other.
  await db.batch([
    db.prepare('INSERT OR IGNORE INTO users(id,provider,subject,created_at) VALUES (?,?,?,?)').bind(user.id,user.provider,user.subject,now),
    db.prepare(`INSERT INTO study_snapshots(user_id,revision,payload,updated_at,device_id,last_mutation_id,last_request_hash)
      SELECT ?,1,?,?,?,?,? WHERE (? = 0 OR EXISTS (SELECT 1 FROM study_snapshots WHERE user_id = ?))
        AND NOT EXISTS (SELECT 1 FROM sync_receipts WHERE user_id = ? AND mutation_id = ?)
      ON CONFLICT(user_id) DO UPDATE SET revision=study_snapshots.revision+1,payload=excluded.payload,updated_at=excluded.updated_at,
        device_id=excluded.device_id,last_mutation_id=excluded.last_mutation_id,last_request_hash=excluded.last_request_hash
      WHERE study_snapshots.revision = ? AND NOT EXISTS (SELECT 1 FROM sync_receipts WHERE user_id = ? AND mutation_id = ?)`)
      .bind(user.id,body.payload,now,body.deviceId,body.mutationId,hash,body.baseRevision,user.id,user.id,body.mutationId,body.baseRevision,user.id,body.mutationId),
    db.prepare(`INSERT OR IGNORE INTO sync_receipts(user_id,mutation_id,request_hash,revision,updated_at)
      SELECT user_id,last_mutation_id,last_request_hash,revision,updated_at FROM study_snapshots
      WHERE user_id = ? AND revision = ? AND last_mutation_id = ? AND last_request_hash = ?`)
      .bind(user.id,body.baseRevision+1,body.mutationId,hash),
  ]);
  const saved = await receiptQuery();
  if (saved) return {...reply(saved),replayed:false};
  throw new ApiError(409, 'REVISION_CONFLICT');
}
