import {ApiError, authenticate, authConfig, values} from './auth.js';
import {createSession, deleteAccount, deleteAccountByLogin, deleteInactiveAccounts, endSession, readSession, SESSION_DAYS} from './session.js';
import {DAILY_ITEMS, MAX_BODY_BYTES, MAX_ITEMS, readBody, sync} from './sync.js';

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
      const methods = {'/healthz':'GET','/readyz':'GET','/v1/config':'GET','/v1/session':'POST','/v1/session/end':'POST','/v1/me':'GET','/v1/sync':'POST','/v1/account/delete':'POST','/v1/account/delete-by-login':'POST'};
      if (!methods[pathname]) throw new ApiError(404, 'NOT_FOUND');
      if (request.method === 'OPTIONS') return new Response(null,{status:204,headers:{...headers,'access-control-allow-methods':methods[pathname],'access-control-allow-headers':'Authorization, Content-Type','access-control-max-age':'600'}});
      if (request.method !== methods[pathname]) return Response.json({error:'METHOD_NOT_ALLOWED',requestId},{status:405,headers:{...headers,allow:methods[pathname]}});
      if (search) throw new ApiError(400, 'QUERY_NOT_SUPPORTED');
      if (pathname === '/healthz') return json({ok:true,service:'gongbu-api',environment:env.APP_ENV,version:env.APP_VERSION});
      if (pathname === '/v1/config') return json({environment:env.APP_ENV,auth:authConfig(env),sessionDays:SESSION_DAYS,sync:{schemaVersion:3,mode:'changed-items',maxItems:MAX_ITEMS,maxBodyBytes:MAX_BODY_BYTES,dailyItems:DAILY_ITEMS}});
      if (pathname === '/readyz') {
        const db = env.DB.withSession('first-primary');
        const schema = await db.prepare("SELECT value FROM app_metadata WHERE key = 'schema_version'").first();
        if (schema?.value !== '2') throw new ApiError(503,'DATABASE_NOT_READY');
        return json({ok:true,environment:env.APP_ENV,database:'ready',schemaVersion:2});
      }
      const db = () => env.DB.withSession('first-primary');
      // Google/Apple ID tokens are accepted here and for deletion from the web
      // page. Everything else needs the app session this returns.
      if (pathname === '/v1/session') {
        const user = await verify(request, env);
        return json(await createSession(db(),user));
      }
      if (pathname === '/v1/account/delete-by-login') {
        const user = await verify(request, env);
        if ((await readBody(request))?.confirm !== 'DELETE') throw new ApiError(400,'CONFIRMATION_REQUIRED');
        return json(await deleteAccountByLogin(db(),user));
      }
      if (!request.headers.get('authorization')) throw new ApiError(401,'LOGIN_REQUIRED');
      const store = db();
      const user = await readSession(store,request);
      if (pathname === '/v1/me') return json({account:user.id,provider:user.provider});
      if (pathname === '/v1/session/end') return json(await endSession(store,user));
      const body = await readBody(request);
      if (pathname === '/v1/account/delete') {
        if (body?.account !== user.id || body?.confirm !== 'DELETE') throw new ApiError(400,'CONFIRMATION_REQUIRED');
        return json(await deleteAccount(store,user));
      }
      return json(await sync(store,user,body));
    } catch (error) {
      const known = error instanceof ApiError;
      const code = known ? error.code : 'INTERNAL_ERROR';
      // Never log credentials, request bodies, user identities or raw errors.
      if (!known) console.error(JSON.stringify({event:'gongbu_api_failed',code,requestId}));
      return json({error:code,requestId},known ? error.status : 500);
    }
  }, async scheduled(event, env) {
    try {
      const deleted = await deleteInactiveAccounts(env.DB.withSession('first-primary'));
      console.log(JSON.stringify({event:'gongbu_inactive_accounts_deleted',deleted}));
    } catch {
      console.error(JSON.stringify({event:'gongbu_cleanup_failed'}));
      throw new Error('CLEANUP_FAILED');
    }
  }};
}
export default createWorker();
