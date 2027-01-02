import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {generateKeyPair, SignJWT} from 'jose';
import {database} from './d1.mjs';
import {createAuthenticator, authConfig} from '../src/auth.js';
import {createWorker} from '../src/worker.js';
import {createSession, deleteAccount, deleteInactiveAccounts, endSession, INACTIVE_DAYS, readSession, SESSION_DAYS} from '../src/session.js';
import {DAILY_ITEMS, MAX_BODY_BYTES, MAX_DAY_POINTS, MAX_ITEMS, PAGE_SIZE, sync, validateItem} from '../src/sync.js';

const NOW = Date.parse('2026-12-30T03:00:00Z');
const review = (over={}) => ({s:1,d:'2027-01-01',c:true,f:'sure',n:1,l:'2026-12-30',...over});
const mock = (over={}) => ({title:'모의고사',profile:'hann-advanced',paperId:'p',finishedAt:NOW,score:80,thresholdMet:true,expired:false,usedMs:1000,subjects:{history:{score:80,total:50,correct:40}},...over});
const row = (item,value,changedAt=NOW-1000) => ({item,value,changedAt});
const call = (items=[],over={}) => ({cursor:0,generation:null,items,...over});
const alice = {id:'a'.repeat(64),provider:'google',subject:'alice'};
const bob = {id:'b'.repeat(64),provider:'apple',subject:'bob'};
const request = (path,options={}) => new Request(`https://api.example.com${path}`,options);
test('real migration and readiness distinguish environments; health is not DB readiness',async()=>{
  const {db,binding}=await database();const worker=createWorker();
  for(const environment of ['development','production']){
    const env={DB:binding,APP_ENV:environment,APP_VERSION:'0.1.0'};
    const response=await worker.fetch(request('/readyz'),env);assert.equal(response.status,200);
    assert.deepEqual(await response.json(),{ok:true,environment,database:'ready',schemaVersion:2});
  }
  assert.equal((await worker.fetch(request('/healthz'),{APP_ENV:'development'})).status,200);
  db.close();
});
test('private endpoints reject missing identity without touching the database or trusting identity headers',async()=>{
  const worker=createWorker();
  for(const [path,method] of [['/v1/me','GET'],['/v1/sync','POST'],['/v1/session','POST'],['/v1/session/end','POST'],['/v1/account/delete','POST'],['/v1/account/delete-by-login','POST']]){
    const response=await worker.fetch(request(path,{method,headers:{'oai-authenticated-user-id':'forged','cf-access-authenticated-user-email':'owner@example.com'}}),{DB:{withSession(){throw Error('database touched');}}});
    assert.equal(response.status,401);assert.equal((await response.json()).error,'LOGIN_REQUIRED');
  }
  const blocked=await worker.fetch(request('/v1/session',{method:'POST',headers:{authorization:'Bearer fake'}}),{});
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
  const android={GOOGLE_CLIENT_IDS:'google-client,android-client'};
  const phone=request('/v1/session',{headers:{authorization:`Bearer ${await sign({extra:{azp:'android-client'}})}`}});
  assert.equal((await verify(phone,android)).id,google.id);
  await assert.rejects(verify(phone,env),{code:'INVALID_TOKEN'});
  const unsigned='eyJhbGciOiJub25lIn0.eyJpc3MiOiJodHRwczovL2FjY291bnRzLmdvb2dsZS5jb20ifQ.';
  await assert.rejects(auth(unsigned),{code:'INVALID_TOKEN'});
});
async function member(binding,user=alice,now=NOW){return createSession(binding,user,now);}
const as = token => request('/v1/me',{headers:{authorization:`Bearer ${token}`}});

test('a session is stored only as a hash, renews while used, expires and can be ended',async()=>{
  const {db,binding}=await database();
  const s=await member(binding);assert.equal(s.account,alice.id);
  assert(!JSON.stringify(db.prepare('SELECT * FROM sessions').all()).includes(s.token));
  const other=await member(binding);assert.notEqual(other.token,s.token);
  const DAY=86400000;
  assert.equal((await readSession(binding,as(s.token),NOW+80*DAY)).id,alice.id);
  assert.equal((await readSession(binding,as(s.token),NOW+160*DAY)).id,alice.id);
  await assert.rejects(readSession(binding,as(other.token),NOW+(SESSION_DAYS+1)*DAY),{code:'INVALID_SESSION'});
  for(const bad of ['gs_short','gs_'+'A'.repeat(43),'eyJ.a.b'])await assert.rejects(readSession(binding,as(bad),NOW),{code:'INVALID_SESSION'});
  await endSession(binding,await readSession(binding,as(s.token),NOW+161*DAY));
  await assert.rejects(readSession(binding,as(s.token),NOW+161*DAY),{code:'INVALID_SESSION'});db.close();
});
test('two phones exchange only changed items; the newer change wins in either order',async()=>{
  const {db,binding}=await database();await member(binding);
  const a=await sync(binding,alice,call([row('review:q1',review()),row('star:q1',true),row('mock:m1',mock())]),NOW);
  assert.equal(a.items.length,3);assert.equal(a.more,false);
  const b=await sync(binding,alice,call([row('review:q1',review({n:9}),NOW-5000),row('star:q2',true)]),NOW);
  const byItem=Object.fromEntries(b.items.map(r=>[r.item,r]));
  assert.equal(byItem['review:q1'].value.n,1);assert.equal(byItem['mock:m1'].value.title,'모의고사');assert.equal(byItem['star:q2'].value,true);
  const next=await sync(binding,alice,call([],{cursor:a.cursor,generation:a.generation}),NOW);
  assert.deepEqual(next.items.map(r=>r.item),['star:q2']);
  const idle=await sync(binding,alice,call([],{cursor:next.cursor,generation:a.generation}),NOW);
  assert.deepEqual(idle.items,[]);assert.equal(idle.cursor,next.cursor);db.close();
});
test('a repeated request changes nothing and deletions reach other phones',async()=>{
  const {db,binding}=await database();await member(binding);
  const first=call([row('star:q1',true)]);
  const a=await sync(binding,alice,first,NOW);await sync(binding,alice,first,NOW);
  assert.deepEqual((await sync(binding,alice,call([],{cursor:a.cursor,generation:a.generation}),NOW)).items,[]);
  await sync(binding,alice,call([row('star:q1',null,NOW-10)]),NOW);
  const seen=await sync(binding,alice,call([],{cursor:a.cursor,generation:a.generation}),NOW);
  assert.deepEqual(seen.items,[{item:'star:q1',value:null,changedAt:NOW-10}]);
  await sync(binding,alice,first,NOW);
  assert.equal((await sync(binding,alice,call(),NOW)).items[0].value,null);db.close();
});
test('a clock in the future is limited so later edits still win',async()=>{
  const {db,binding}=await database();await member(binding);
  const a=await sync(binding,alice,call([row('setting:dailyGoal',30,NOW+1e10)]),NOW);
  assert.equal(a.items[0].changedAt,NOW+60000);
  const b=await sync(binding,alice,call([row('setting:dailyGoal',5,NOW+120000)]),NOW+120000);
  assert.equal(b.items[0].value,5);db.close();
});
test('large accounts arrive in pages without a missing or repeated item',async()=>{
  const {db,binding}=await database();await member(binding);
  const total=2300;
  for(let i=0;i<total;i+=MAX_ITEMS)await sync(binding,alice,call(Array.from({length:Math.min(MAX_ITEMS,total-i)},(_,n)=>row(`review:q${i+n}`,review()))),NOW);
  const seen=[];let cursor=0,generation=null,more=true,rounds=0;
  while(more){const page=await sync(binding,alice,call([],{cursor,generation}),NOW);assert(page.items.length<=PAGE_SIZE&&page.items.length>0);seen.push(...page.items.map(r=>r.item));({cursor,generation,more}=page);assert(++rounds<20);}
  assert.equal(seen.length,total);assert.equal(new Set(seen).size,total);db.close();
});
test('accounts are isolated and deletion removes everything, including other phones sessions',async()=>{
  const {db,binding}=await database();
  const s1=await member(binding);const s2=await member(binding);await member(binding,bob);
  const mine=await sync(binding,alice,call([row('star:mine',true)]),NOW);
  await sync(binding,bob,call([row('star:his',true)]),NOW);
  assert.deepEqual((await sync(binding,bob,call(),NOW)).items.map(r=>r.item),['star:his']);
  await deleteAccount(binding,await readSession(binding,as(s1.token),NOW));
  for(const s of [s1,s2])await assert.rejects(readSession(binding,as(s.token),NOW),{code:'INVALID_SESSION'});
  for(const [table,column] of [['users','id'],['sessions','user_id'],['sync_items','user_id'],['sync_accounts','user_id']])
    assert.equal(db.prepare(`SELECT COUNT(*) n FROM ${table} WHERE ${column} = ?`).get(alice.id).n,0,table);
  assert.equal((await sync(binding,bob,call(),NOW)).items.length,1);
  // A request that was already past the session check cannot recreate data.
  await assert.rejects(sync(binding,alice,call([row('star:late',true)]),NOW),{code:'INVALID_SESSION'});
  await member(binding);
  await assert.rejects(sync(binding,alice,call([],{cursor:mine.cursor,generation:mine.generation}),NOW),{code:'RESYNC_REQUIRED'});
  assert.deepEqual((await sync(binding,alice,call(),NOW)).items,[]);db.close();
});
test('points of one day are united, never replaced or removed, and repeats change nothing',async()=>{
  const {db,binding}=await database();await member(binding);
  const code=n=>String(n).padStart(8,'0'),day='points:2026-12-30';
  const a=await sync(binding,alice,call([row(day,[code(1),code(2)])]),NOW);
  const b=await sync(binding,alice,call([row(day,[code(2),code(3)],NOW-5000)]),NOW);
  assert.deepEqual(b.items,[{item:day,value:[code(1),code(2),code(3)],changedAt:NOW-1000}]);
  const next=await sync(binding,alice,call([],{cursor:a.cursor,generation:a.generation}),NOW);
  assert.equal(next.items[0].value.length,3);
  const again=await sync(binding,alice,call([row(day,[code(3)],NOW+1)],{cursor:next.cursor,generation:a.generation}),NOW);
  assert.deepEqual(again.items,[]);
  const many=from=>Array.from({length:MAX_DAY_POINTS},(_,i)=>code(from+i));
  await sync(binding,alice,call([row(day,many(10))]),NOW);
  const full=(await sync(binding,alice,call(),NOW)).items[0].value;
  assert.equal(full.length,MAX_DAY_POINTS);assert(full.includes(code(1)));
  for(const bad of [row(day,null),row(day,[]),row(day,[code(1),code(1)]),row(day,['short']),row(day,'00000001'),row('points:2026-13-40',[code(1)]),row('points:x',[code(1)]),row(day,[...many(1),code(9999)])])
    await assert.rejects(sync(binding,alice,call([bad]),NOW),{code:'INVALID_SYNC'},JSON.stringify(bad).slice(0,80));
  // Other kinds keep the later value.
  await sync(binding,alice,call([row('star:q1',true)]),NOW);await sync(binding,alice,call([row('star:q1',null,NOW+5)]),NOW+5);
  assert.equal((await sync(binding,alice,call(),NOW)).items.find(r=>r.item==='star:q1').value,null);db.close();
});
test('invalid, private and oversized items are refused before anything is stored',async()=>{
  const {db,binding}=await database();await member(binding);
  const bad=[row('review:q1',review({s:9})),row('review:q1',{...review(),answer:2}),row('review:q1',review({d:'2026-13-40'})),
    row('setting:name','홍길동'),row('setting:email','a@b.c'),row('setting:constructor',1),row('star:q1',false),row('other:q1',true),row('constructor:q1',true),
    row('star:',true),row('star:a b',true),row('star:q1',true,0),row('star:q1',true,1.5),{item:'star:q1',changedAt:1},
    row('mock:m1',mock({answers:{q1:1}})),row('mock:m1',mock({score:101})),row('mock:m1',mock({title:'가'.repeat(201)}))];
  for(const item of bad)await assert.rejects(sync(binding,alice,call([row('star:good',true),item]),NOW),{code:'INVALID_SYNC'},JSON.stringify(item));
  for(const body of [null,{},call([row('star:a',true),row('star:a',null)]),call([],{cursor:5}),call([],{cursor:-1}),call(Array.from({length:MAX_ITEMS+1},(_,i)=>row(`star:${i}`,true)))])
    await assert.rejects(sync(binding,alice,body,NOW),{code:'INVALID_SYNC'});
  assert.equal(db.prepare('SELECT COUNT(*) n FROM sync_items').get().n,0);
  await sync(binding,alice,call([row('setting:mobileExamSources',['national','local']),row('paper:national-9-2026::law::%EA%B0%80',true)]),NOW);db.close();
});
test('one account cannot use up the daily write allowance and it resets the next day',async()=>{
  const {db,binding}=await database();await member(binding);
  await sync(binding,alice,call([row('star:q1',true)]),NOW);
  db.prepare('UPDATE sync_accounts SET quota_used = ?').run(DAILY_ITEMS);
  await assert.rejects(sync(binding,alice,call([row('star:q2',true)]),NOW),{code:'DAILY_LIMIT'});
  assert.equal((await sync(binding,alice,call(),NOW)).items.length,1);
  await sync(binding,alice,call([row('star:q2',true)]),NOW+86400000);
  assert.equal(db.prepare('SELECT quota_used n FROM sync_accounts').get().n,1);db.close();
});
test('routes: login token to session, sync, confirmed deletion, limits and origin rules',async()=>{
  const {db,binding}=await database();const worker=createWorker(async()=>alice);const env={DB:binding};
  const post=(path,content,token,headers={})=>worker.fetch(request(path,{method:'POST',headers:{'content-type':'application/json',...(token?{authorization:`Bearer ${token}`}:{}),...headers},body:content}),env);
  const opened=await post('/v1/session',undefined,'id-token');assert.equal(opened.status,200);
  const {token}=await opened.json();
  assert.equal((await post('/v1/sync','{}','id-token')).status,401);
  assert.equal((await post('/v1/sync','{',token)).status,400);
  assert.equal((await post('/v1/sync','{}',token,{'content-type':'text/plain'})).status,415);
  assert.equal((await post('/v1/sync',' '.repeat(MAX_BODY_BYTES+1),token)).status,413);
  assert.equal((await post('/v1/sync',JSON.stringify(call()),token,{origin:'https://evil.example'})).status,403);
  assert.equal((await worker.fetch(request('/v1/sync'),env)).status,405);
  assert.equal((await worker.fetch(request('/v1/sync/pull'),env)).status,404);
  assert.equal((await worker.fetch(request('/v1/me?user=bob'),env)).status,400);
  const response=await post('/v1/sync',JSON.stringify(call([row('star:q1',true)])),token);
  assert.equal(response.status,200);assert.equal(response.headers.get('cache-control'),'private, no-store');
  assert(!JSON.stringify(await response.json()).includes('alice'));
  assert.equal((await post('/v1/account/delete',JSON.stringify({account:alice.id}),token)).status,400);
  assert.equal((await post('/v1/account/delete',JSON.stringify({account:bob.id,confirm:'DELETE'}),token)).status,400);
  assert.equal((await post('/v1/account/delete',JSON.stringify({account:alice.id,confirm:'DELETE'}),token)).status,200);
  assert.equal((await post('/v1/sync',JSON.stringify(call()),token)).status,401);db.close();
});
test('the web page deletes an account with a login token and never creates one',async()=>{
  const {db,binding}=await database();const page='https://david0305mc.github.io';
  const worker=createWorker(async r=>r.headers.get('authorization')==='Bearer bob'?bob:alice);
  const env={DB:binding,ALLOWED_ORIGINS:page};
  const send=(who,body,origin=page)=>worker.fetch(request('/v1/account/delete-by-login',{method:'POST',headers:{authorization:`Bearer ${who}`,origin,'content-type':'application/json'},body:JSON.stringify(body)}),env);
  const s=await member(binding);await member(binding,bob);await sync(binding,alice,call([row('star:q1',true)]),NOW);await sync(binding,bob,call([row('star:q1',true)]),NOW);
  for(const body of [{},{confirm:true},null])assert.equal((await send('alice',body)).status,400);
  assert.equal((await send('alice',{confirm:'DELETE'},'https://evil.example')).status,403);
  assert.equal(db.prepare('SELECT count(*) n FROM users').get().n,2);
  const done=await send('alice',{confirm:'DELETE'});
  assert.equal(done.headers.get('access-control-allow-origin'),page);assert.deepEqual(await done.json(),{ok:true,deleted:true});
  for(const table of ['users','sessions','sync_accounts','sync_items'])assert.equal(db.prepare(`SELECT count(*) n FROM ${table}`).get().n,1,table);
  await assert.rejects(readSession(binding,as(s.token),NOW),{code:'INVALID_SESSION'});
  assert.deepEqual(await (await send('alice',{confirm:'DELETE'})).json(),{ok:true,deleted:false});
  assert.equal(db.prepare('SELECT count(*) n FROM users').get().n,1);
  const preflight=await worker.fetch(request('/v1/account/delete-by-login',{method:'OPTIONS',headers:{origin:page}}),env);
  assert.equal(preflight.status,204);assert.match(preflight.headers.get('access-control-allow-headers'),/Authorization/);db.close();
});
test('accounts unused for two years are deleted; any use, even without changes, keeps them',async()=>{
  const {db,binding}=await database();const DAY=86400000,end=NOW+INACTIVE_DAYS*DAY;const users=()=>db.prepare('SELECT id FROM users ORDER BY id').all().map(r=>r.id);
  const carol={id:'c'.repeat(64),provider:'google',subject:'carol'},dave={id:'d'.repeat(64),provider:'google',subject:'dave'};
  for(const u of [alice,bob,carol,dave]){await member(binding,u);await sync(binding,u,call([row('star:q1',true)]),NOW);}
  // Bob only logs in again, Carol only opens the app, Dave only syncs.
  await member(binding,bob,NOW+DAY);
  const c=await member(binding,carol,NOW);await readSession(binding,as(c.token),NOW+2*DAY);
  await sync(binding,dave,call([row('star:q2',true,NOW+DAY)]),NOW+DAY);
  assert.equal(await deleteInactiveAccounts(binding,end-1),0);assert.equal(users().length,4);
  assert.equal(await deleteInactiveAccounts(binding,end),1);assert.deepEqual(users(),[bob.id,carol.id,dave.id]);
  for(const table of ['sync_items','sync_accounts','sessions'])assert.equal(db.prepare(`SELECT count(*) n FROM ${table} WHERE user_id = ?`).get(alice.id).n,0,table);
  assert.equal(db.prepare('SELECT count(*) n FROM sync_items').get().n,4);
  assert.equal(await deleteInactiveAccounts(binding,end),0);
  // Someone returning between the lookup and the deletion keeps everything.
  const racing={...binding,async batch(list){await member(binding,bob,end+DAY);return binding.batch(list);}};
  assert.equal(await deleteInactiveAccounts(racing,end+DAY),1);
  assert.deepEqual(users(),[bob.id,carol.id]);assert.equal(db.prepare('SELECT count(*) n FROM sync_items WHERE user_id = ?').get(bob.id).n,1);db.close();
});
test('a large backlog is deleted over several daily runs and the schedule reports failures',async()=>{
  const {db,binding}=await database();
  for(let i=0;i<60;i++)await member(binding,{id:String(i).padStart(64,'0'),provider:'google',subject:`u${i}`},0);
  const worker=createWorker();
  await worker.scheduled({},{DB:binding});assert.equal(db.prepare('SELECT count(*) n FROM users').get().n,10);
  await worker.scheduled({},{DB:binding});assert.equal(db.prepare('SELECT count(*) n FROM users').get().n,0);
  await assert.rejects(worker.scheduled({},{DB:{withSession(){throw Error('secret detail');}}}),{message:'CLEANUP_FAILED'});db.close();
});
test('environment config has separate DBs and no credentials',async()=>{
  const config=JSON.parse((await readFile(new URL('../wrangler.jsonc',import.meta.url),'utf8')).replace(/^\s*\/\/.*$/gm,''));
  assert.deepEqual(config.triggers.crons,['17 18 * * *']);
  assert.notEqual(config.env.development.d1_databases[0].database_id,config.env.production.d1_databases[0].database_id);
  // Android tokens name both the web client (aud) and the Android client (azp),
  // so both must be listed. Play signs installs with three other certificates,
  // each with its own Android client; only production serves Play installs.
  const app=await readFile(new URL('../../mobile/lib/google_account.dart',import.meta.url),'utf8');
  const ids=['googleWebClientId','googleAndroidClientId'].map(name=>app.match(new RegExp(`${name} =\\s*'([^']+)'`))[1]);
  const play=['nugtsd3b636c0a6vrovs0lbu7f4ov8pn','1su6p1b72cjfrr340qv2uokt3de6far9','1rrdel5tsnjv5a658a4iik5bv7r142q7'].map(id=>`903313117552-${id}.apps.googleusercontent.com`);
  assert.deepEqual(config.env.development.vars.GOOGLE_CLIENT_IDS.split(','),ids);
  assert.deepEqual(config.env.production.vars.GOOGLE_CLIENT_IDS.split(','),[...ids,...play]);
  for(const stage of ['development','production'])assert.equal(config.env[stage].vars.APPLE_CLIENT_IDS,'app.david.smartstudy');
  assert(!JSON.stringify(config).includes('CF_API_TOKEN'));assert.equal(config.preview_urls,false);
});

test('core study summaries reject extra fields, answers and impossible counts', () => {
  for (const [item, value] of [
    ['day:2026-12-30:abcdefgh', {n:10,c:7,u:8}],
    ['resume:p', {i:3,h:'abcdefgh'}],
    ['review:q',review({w:1})],
  ]) {
    assert.equal(validateItem(row(item,value)),true);
    assert.equal(validateItem(row(item,{...value,answer:1})),false);
  }
  assert.equal(validateItem(row('pin:p',true)),true);
  assert.equal(validateItem(row('pin:p',null)),true);
  assert.equal(validateItem(row('day:2026-02-30:abcdefgh',{n:1,c:1,u:1})),false);
  assert.equal(validateItem(row('day:2026-02-28:abcdefgh',{n:1,c:2,u:1})),false);
  assert.equal(validateItem(row('review:q',review({w:2}))),false);
});

test('both environments accept Smart Study Apple tokens and reject another app', async () => {
  const config=JSON.parse((await readFile(new URL('../wrangler.jsonc',import.meta.url),'utf8')).replace(/^\s*\/\/.*$/gm,''));
  const {privateKey,publicKey}=await generateKeyPair('RS256');
  const verify=createAuthenticator({apple:publicKey});
  const sign=aud=>new SignJWT({}).setProtectedHeader({alg:'RS256'}).setIssuer('https://appleid.apple.com').setAudience(aud).setSubject('opaque').setIssuedAt().setExpirationTime('5m').sign(privateKey);
  for(const {vars} of Object.values(config.env)){
    assert.equal(vars.APPLE_CLIENT_IDS,'app.david.smartstudy');
    const user=await verify(as(await sign('app.david.smartstudy')),vars);
    assert.equal(user.provider,'apple');
    await assert.rejects(verify(as(await sign('other.app')),vars),{code:'INVALID_TOKEN'});
  }
});
