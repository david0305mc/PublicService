import test from 'node:test';
import assert from 'node:assert/strict';
import worker from '../worker.js';

test('owner seeding follows only internal subject/year chunks, supports legacy arrays and preserves authorization',async()=>{
 const row={id:'fixture',subjectId:'civil',examType:'national',year:2024,unit:'단원'},path='/content/civil/2024/0123456789abcdef.json';
 for(const page of [[row],{chunk:path},{chunk:'https://external.invalid/file.json'}]){
  const requested=[],written=[];const env={STUDY_ADMIN_EMAIL:'owner@example.test',ASSETS:{fetch:async req=>{const p=new URL(req.url).pathname;requested.push(p);return Response.json(p==='/catalog/0.json'?page:[row]);}},DB:{prepare:sql=>({bind:(...args)=>({sql,args})}),batch:async rows=>{written.push(...rows);return rows.map(()=>({meta:{changes:1}}));}}};
  const request=authorized=>new Request('https://example.test/api/admin/seed',{method:'POST',headers:{origin:'https://example.test','content-type':'application/json','oai-authenticated-user-id':'fixture-owner','oai-authenticated-user-email':authorized?'owner@example.test':'visitor@example.test'},body:JSON.stringify({page:0})});
  assert.equal((await worker.fetch(request(false),env)).status,403);assert.equal(requested.length,0);assert.equal(written.length,0);
  const result=await worker.fetch(request(true),env);
  if(page.chunk?.startsWith('https:')){assert.equal(result.status,400);assert.equal(written.length,0);assert.equal(requested.length,1);}
  else{assert.equal(result.status,200);assert.equal((await result.json()).count,1);assert.match(written[0].sql,/INSERT OR IGNORE/);assert.equal(JSON.parse(written[0].args[5]).id,row.id);assert.deepEqual(requested,Array.isArray(page)?['/catalog/0.json']:['/catalog/0.json',path]);}
 }
});
