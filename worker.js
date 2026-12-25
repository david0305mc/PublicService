function response(body, status = 200) {
  return Response.json(body, {status, headers:{'Cache-Control':'private, no-store'}});
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname !== '/api/progress') return env.ASSETS.fetch(request);
    const owner = request.headers.get('oai-authenticated-user-id');
    if (!owner) return response({error:'login'},401);
    // Echo a site-scoped account tag. Compare it again on write in case the
    // visitor signed into a different account between the read and the PUT.
    const account = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(owner))),
      byte=>byte.toString(16).padStart(2,'0')).join('');
    if (request.method === 'GET') {
      const row = await env.DB.prepare('SELECT revision, updated, payload FROM study_progress WHERE owner = ?').bind(owner).first();
      return response(row ? {account,revision:row.revision, updated:row.updated, state:JSON.parse(row.payload)} : {account,revision:0});
    }
    if (request.method !== 'PUT') return response({},405);
    if (request.headers.get('origin') !== url.origin || request.headers.get('content-type') !== 'application/json') return response({},403);
    const data = await request.json().catch(()=>null);
    if (!data || !Number.isSafeInteger(data.revision) || data.revision<0 || data.state?.version!==1 ||
        !Array.isArray(data.state.attempts) || !data.state.progress || !data.state.settings) return response({},400);
    if (data.account!==account) return response({},403);
    const payload = JSON.stringify(data.state);
    if (new TextEncoder().encode(payload).length>1800000) return response({},413);
    const updated = new Date().toISOString();
    const result = data.revision===0
      ? await env.DB.prepare('INSERT OR IGNORE INTO study_progress(owner,revision,updated,payload) VALUES (?,1,?,?)').bind(owner,updated,payload).run()
      : await env.DB.prepare('UPDATE study_progress SET revision=revision+1,updated=?,payload=? WHERE owner=? AND revision=?').bind(updated,payload,owner,data.revision).run();
    return result.meta.changes === 1 ? response({updated,revision:data.revision+1}) : response({},409);
  }
};
