import {test} from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {readFile} from 'node:fs/promises';
import {generateKeyPair, SignJWT} from 'jose';
import {createAuthenticator, authConfig} from '../src/auth.js';
import {createWorker} from '../src/worker.js';
import {push, pull, MAX_BODY_BYTES} from '../src/sync.js';

const state = () => ({version:1,settings:{name:'수험생'},progress:{q1:{stage:1,due:'2027-01-01',correct:true,count:1}},attempts:[{questionId:'q1',correct:true,day:'2026-12-26',confidence:'sure'}],bookmarks:['q1'],session:{private:'local-screen'},mobileSession:{ids:['q1']}});
const alice = {id:'a'.repeat(64),provider:'google',subject:'alice'};
const bob = {id:'b'.repeat(64),provider:'apple',subject:'bob'};
const body = (user=alice,overrides={}) => ({account:user.id,baseRevision:0,deviceId:'device-1',mutationId:crypto.randomUUID(),state:state(),...overrides});
const request = (path,options={}) => new Request(`https://api.example.com${path}`,options);
async function database() {
  const db = new DatabaseSync(':memory:'); db.exec('PRAGMA foreign_keys=ON');
  db.exec(await readFile(new URL('../migrations/0001_sync.sql',import.meta.url),'utf8'));
  const binding = {
    withSession(mode) {assert.equal(mode,'first-primary');return this;},
    prepare(sql) {
      let args=[];
      return {bind(...values){args=values;return this;},
        async first(){return db.prepare(sql).get(...args) || null;},
        execute(){const result=db.prepare(sql).run(...args);return {meta:{changes:result.changes}};},
      };
    },
    async batch(statements){db.exec('BEGIN');try{const result=statements.map(s=>s.execute());db.exec('COMMIT');return result;}catch(error){db.exec('ROLLBACK');throw error;}},
  };
  return {db,binding};
}

test('real migration and readiness distinguish environments; health is not DB readiness',async()=>{
  const {db,binding}=await database();const worker=createWorker();
  for(const environment of ['development','production']){
    const env={DB:binding,APP_ENV:environment,APP_VERSION:'0.1.0'};
    const response=await worker.fetch(request('/readyz'),env);assert.equal(response.status,200);
    assert.deepEqual(await response.json(),{ok:true,environment,database:'ready',schemaVersion:1});
  }
  assert.equal((await worker.fetch(request('/healthz'),{APP_ENV:'development'})).status,200);
  db.close();
});
test('private endpoints reject missing identity without touching the database or trusting identity headers',async()=>{
  const worker=createWorker();
  for(const path of ['/v1/me','/v1/sync/pull','/v1/sync/push']){
    const response=await worker.fetch(request(path,{method:path.endsWith('push')?'POST':'GET',headers:{'oai-authenticated-user-id':'forged','cf-access-authenticated-user-email':'owner@example.com'}}),{});
    assert.equal(response.status,401);assert.equal((await response.json()).error,'LOGIN_REQUIRED');
  }
  const blocked=await worker.fetch(request('/v1/me',{headers:{authorization:'Bearer fake'}}),{});
  assert.equal(blocked.status,503);assert.equal((await blocked.json()).error,'AUTH_NOT_CONFIGURED');
  assert.deepEqual(authConfig({}),{google:{enabled:false},apple:{enabled:false}});
});
test('Google and Apple signatures, issuer, audience, algorithm and expiry are verified',async()=>{
  const good=await generateKeyPair('RS256');const bad=await generateKeyPair('RS256');
  const verify=createAuthenticator({google:good.publicKey,apple:good.publicKey});
  const env={GOOGLE_CLIENT_IDS:'google-client',APPLE_CLIENT_IDS:'apple-client'};
  const sign=async({issuer='https://accounts.google.com',audience='google-client',expires='1h',key=good.privateKey,subject='123',extra={}}={})=>new SignJWT(extra).setProtectedHeader({alg:'RS256'}).setIssuer(issuer).setAudience(audience).setSubject(subject).setIssuedAt().setExpirationTime(expires).sign(key);
  const auth=token=>verify(request('/v1/me',{headers:{authorization:`Bearer ${token}`}}),env);
  const google=await auth(await sign());const apple=await auth(await sign({issuer:'https://appleid.apple.com',audience:'apple-client'}));
  assert.equal(google.provider,'google');assert.equal(apple.provider,'apple');assert.notEqual(google.id,apple.id);
  assert.equal((await auth(await sign({issuer:'accounts.google.com'}))).id,google.id);
  for(const options of [{audience:'evil-client'},{issuer:'https://evil.example'},{expires:'-1h'},{key:bad.privateKey},{extra:{azp:'evil-client'}}])await assert.rejects(auth(await sign(options)),{code:'INVALID_TOKEN'});
  const unsigned='eyJhbGciOiJub25lIn0.eyJpc3MiOiJodHRwczovL2FjY291bnRzLmdvb2dsZS5jb20ifQ.';
  await assert.rejects(auth(unsigned),{code:'INVALID_TOKEN'});
});
test('revisioned snapshots round trip, preserve backup fields and keep active screens local',async()=>{
  const {db,binding}=await database();
  assert.deepEqual(await pull(binding,alice),{account:alice.id,revision:0,state:null});
  const first=body(alice);first.state.customField={preserved:true};
  first.state.mobileBeforeMerge={deviceOnly:'previous-merge'};
  first.state.mobileBeforeRestore={deviceOnly:'previous-restore'};
  assert.equal((await push(binding,alice,first)).revision,1);
  const received=await pull(binding,alice);assert.equal(received.state.session,null);assert.equal(received.state.mobileSession,null);assert.equal(received.state.customField.preserved,true);
  assert.equal(received.state.mobileBeforeMerge,undefined);assert.equal(received.state.mobileBeforeRestore,undefined);
  const second=body(alice,{baseRevision:1});second.state.bookmarks=[];
  assert.equal((await push(binding,alice,second)).revision,2);
  assert.deepEqual((await pull(binding,alice)).state.bookmarks,[]);db.close();
});
test('idempotent retries cannot duplicate writes; stale devices receive conflict',async()=>{
  const {db,binding}=await database();const first=body();
  const result=await push(binding,alice,first);assert.equal((await push(binding,alice,first)).replayed,true);
  await assert.rejects(push(binding,alice,body()),{code:'REVISION_CONFLICT'});
  assert.equal((await pull(binding,alice)).revision,1);
  await push(binding,alice,body(alice,{baseRevision:1}));
  assert.equal((await push(binding,alice,first)).revision,result.revision);
  await assert.rejects(push(binding,alice,{...first,baseRevision:2}),{code:'MUTATION_REUSED'});
  assert.equal((await pull(binding,alice)).revision,2);db.close();
});
test('simultaneous devices cannot both win the same revision',async()=>{
  const {db,binding}=await database();
  const results=await Promise.allSettled([push(binding,alice,body()),push(binding,alice,body())]);
  assert.equal(results.filter(r=>r.status==='fulfilled').length,1);
  assert.equal(results.find(r=>r.status==='rejected').reason.code,'REVISION_CONFLICT');
  assert.equal((await pull(binding,alice)).revision,1);db.close();
});
test('users are isolated; account spoofing and invalid snapshots cannot write',async()=>{
  const {db,binding}=await database();
  await push(binding,alice,body());assert.equal((await pull(binding,bob)).revision,0);
  await assert.rejects(push(binding,bob,body()),{code:'ACCOUNT_MISMATCH'});
  for(const invalid of [null,{}, {...state(),attempts:[{questionId:'q1'}]}, {...state(),bookmarks:[23]}])await assert.rejects(push(binding,bob,body(bob,{state:invalid})),{code:'INVALID_STATE'});
  await assert.rejects(push(binding,bob,body(bob,{baseRevision:5})),{code:'REVISION_CONFLICT'});
  assert.equal((await pull(binding,alice)).revision,1);db.close();
});
test('request parsing enforces bounded bytes, JSON, origin and route restrictions',async()=>{
  const {db,binding}=await database();const worker=createWorker(async()=>alice);const env={DB:binding};
  const post=(content,headers={})=>worker.fetch(request('/v1/sync/push',{method:'POST',headers:{'content-type':'application/json',...headers},body:content}),env);
  assert.equal((await post('{')).status,400);
  assert.equal((await post('{}',{'content-type':'text/plain'})).status,415);
  assert.equal((await post(' '.repeat(MAX_BODY_BYTES+1))).status,413);
  assert.equal((await post(JSON.stringify(body()),{origin:'https://evil.example'})).status,403);
  assert.equal((await worker.fetch(request('/v1/sync/push',{method:'GET'}),env)).status,405);
  assert.equal((await worker.fetch(request('/api/proxy'),env)).status,404);
  assert.equal((await worker.fetch(request('/v1/sync/pull?user=bob'),env)).status,400);
  const response=await post(JSON.stringify(body()));assert.equal(response.status,200);assert.equal(response.headers.get('cache-control'),'private, no-store');
  assert(!JSON.stringify(await response.json()).includes('subject'));db.close();
});
test('environment config has separate DBs and no credentials',async()=>{
  const config=JSON.parse(await readFile(new URL('../wrangler.jsonc',import.meta.url),'utf8'));
  assert.notEqual(config.env.development.d1_databases[0].database_id,config.env.production.d1_databases[0].database_id);
  for(const stage of ['development','production']){assert.equal(config.env[stage].vars.GOOGLE_CLIENT_IDS,'');assert.equal(config.env[stage].vars.APPLE_CLIENT_IDS,'');}
  assert(!JSON.stringify(config).includes('CF_API_TOKEN'));assert.equal(config.preview_urls,false);
});
