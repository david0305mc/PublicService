import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {QUESTIONS} from '../src/data.js';
import {approvedImages} from './assets.mjs';
import {pathToFileURL,fileURLToPath} from 'node:url';
const root=new URL('../',import.meta.url);
const client=new URL('dist/client/',root);
const built=await import(pathToFileURL(fileURLToPath(new URL('src/data.js',client))));
assert.deepEqual(built.QUESTIONS.map(q=>q.id),QUESTIONS.map(q=>q.id));
for(const q of built.QUESTIONS.filter(q=>q.kind==='official')) {
  assert.equal(q.questionPdf,q.sourceUrl);assert.equal(q.answerPdf,q.answerSourceUrl);
}
async function walk(dir,prefix='') {
  const files=[];for(const entry of await readdir(dir,{withFileTypes:true})) {
    const name=prefix+entry.name;
    if(entry.isDirectory())files.push(...await walk(new URL(entry.name+'/',dir),name+'/'));
    else files.push(name);
  }return files;
}
const files=await walk(client);
assert.ok(!files.some(file=>/\.(pdf|hwpx|zip)$/i.test(file)||/^(data|backups|\.deployment)\//.test(file)));
const cache=JSON.parse(await readFile(new URL('offline-manifest.json',client),'utf8'));
assert.ok(!cache.some(file=>file.startsWith('/api/')||file.startsWith('/admin')||/\.pdf$/.test(file)));
for(const file of cache)await readFile(new URL(file==='/'?'index.html':file.slice(1),client));
for(const image of await approvedImages()) {
  assert.ok(cache.includes('/'+image.path),'필수 이미지 오프라인 누락: '+image.path);
  assert.deepEqual(await readFile(new URL(image.path,client)),await readFile(new URL('public/'+image.path,root)));
}
assert.ok(cache.includes('/src/math.js')&&cache.includes('/src/civil-bank.js'));
assert.equal(await readFile(new URL('worker.js',root),'utf8'),await readFile(new URL('dist/server/index.js',root),'utf8'));
for(const file of await readdir(new URL('drizzle/',root)))assert.equal(await readFile(new URL('drizzle/'+file,root),'utf8'),await readFile(new URL('dist/server/drizzle/'+file,root),'utf8'));
const hosting=JSON.parse(await readFile(new URL('.openai/hosting.json',root),'utf8'));
assert.equal(hosting.d1,'DB');assert.equal(hosting.static,undefined);
console.log(`배포 빌드 검사 완료: ${built.QUESTIONS.length}문항 ID 보존, Worker·D1 마이그레이션 일치, 원본·백업·검수 자료 제외`);
