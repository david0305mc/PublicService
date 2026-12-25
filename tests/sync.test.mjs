import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import worker from '../worker.js';
import {initialState} from '../src/learning.js';

test('sync requires identity and uses isolated, versioned records',async()=>{
  const {DatabaseSync}=await import('node:sqlite');
  const db=new DatabaseSync(':memory:');
  db.exec(readFileSync(new URL('../drizzle/0000_progress.sql',import.meta.url),'utf8'));
  const env={DB:{prepare(sql){
    const statement=db.prepare(sql);
    return {bind(...args){return {first:()=>statement.get(...args),run:()=>({meta:statement.run(...args)})}}};
  }}};
  const origin='https://study.example';
  let account;
  const send=(owner,revision,from=origin)=>worker.fetch(new Request(origin+'/api/progress',{
    headers:{'oai-authenticated-user-id':owner,'content-type':'application/json',origin:from},
    method:revision===undefined?'GET':'PUT',
    body:revision===undefined?undefined:JSON.stringify({account,revision,state:initialState()})
  }),env);
  assert.equal((await send('')).status,401);
  account=(await (await send('a')).json()).account;
  assert.equal((await send('b',0)).status,403);
  assert.equal((await send('a',0,'https://other.example')).status,403);
  assert.equal((await send('a',0)).status,200);
  assert.equal((await send('a',0)).status,409);
  assert.equal((await send('a',1)).status,200);
  assert.equal((await send('a',1)).status,409);
  assert.equal((await (await send('a')).json()).revision,2);
  assert.equal((await (await send('b')).json()).revision,0);
  db.close();
});
