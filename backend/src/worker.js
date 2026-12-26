import {ApiError, authenticate, authConfig, values} from './auth.js';
import {pull, push, readBody} from './sync.js';

const security = {
  'cache-control':'private, no-store', 'x-content-type-options':'nosniff',
  'referrer-policy':'no-referrer', 'content-security-policy':"default-src 'none'; frame-ancestors 'none'",
};
export function createWorker(verify = authenticate) {
  return {async fetch(request, env) {
    const requestId = crypto.randomUUID();
    const origin = request.headers.get('origin');
    const allowed = !origin || origin === new URL(request.url).origin || values(env.ALLOWED_ORIGINS).includes(origin);
    const headers = {...security, 'x-request-id':requestId, vary:'Origin'};
    if (origin && allowed) headers['access-control-allow-origin'] = origin;
    const json = (value,status=200) => Response.json(value,{status,headers});
    try {
      if (!allowed || origin === 'null') throw new ApiError(403, 'ORIGIN_NOT_ALLOWED');
      const {pathname,search} = new URL(request.url);
      const methods = {'/healthz':'GET','/readyz':'GET','/v1/config':'GET','/v1/me':'GET','/v1/sync/pull':'GET','/v1/sync/push':'POST'};
      if (!methods[pathname]) throw new ApiError(404, 'NOT_FOUND');
      if (request.method === 'OPTIONS') return new Response(null,{status:204,headers:{...headers,'access-control-allow-methods':methods[pathname],'access-control-allow-headers':'Authorization, Content-Type','access-control-max-age':'600'}});
      if (request.method !== methods[pathname]) return Response.json({error:'METHOD_NOT_ALLOWED',requestId},{status:405,headers:{...headers,allow:methods[pathname]}});
      if (search) throw new ApiError(400, 'QUERY_NOT_SUPPORTED');
      if (pathname === '/healthz') return json({ok:true,service:'gongbu-api',environment:env.APP_ENV,version:env.APP_VERSION});
      if (pathname === '/v1/config') return json({environment:env.APP_ENV,auth:authConfig(env),sync:{schemaVersion:1,maxStateBytes:1048576,mode:'revisioned-snapshot'}});
      if (pathname === '/readyz') {
        const db = env.DB.withSession('first-primary');
        const schema = await db.prepare("SELECT value FROM app_metadata WHERE key = 'schema_version'").first();
        if (schema?.value !== '1') throw new ApiError(503,'DATABASE_NOT_READY');
        return json({ok:true,environment:env.APP_ENV,database:'ready',schemaVersion:1});
      }
      const user = await verify(request, env);
      if (pathname === '/v1/me') return json({account:user.id,provider:user.provider});
      const db = env.DB.withSession('first-primary');
      if (pathname === '/v1/sync/pull') return json(await pull(db,user));
      return json(await push(db,user,await readBody(request)));
    } catch (error) {
      const known = error instanceof ApiError;
      const code = known ? error.code : 'INTERNAL_ERROR';
      // Never log credentials, request bodies, user identities or raw errors.
      if (!known) console.error(JSON.stringify({event:'gongbu_api_failed',code,requestId}));
      return json({error:code,requestId},known ? error.status : 500);
    }
  }};
}
export default createWorker();
