import assert from 'node:assert/strict';
import{readFile,readdir}from'node:fs/promises';
import{createHash}from'node:crypto';
import{QUESTIONS}from'../src/data.js';
import{notes}from'./solution-source.mjs';
import{approvedImages}from'./assets.mjs';
import{applyContentPatches}from'./content-lib.mjs';
import{verifiedReviews}from'../src/law-atlas.js';
import{pathToFileURL,fileURLToPath}from'node:url';
const root=new URL('../',import.meta.url),client=new URL('dist/client/',root);
const built=await import(pathToFileURL(fileURLToPath(new URL('src/data-browser.js',client))));
assert.equal(built.repository.loadedKeys().length,0,'초기 전체 문항 로드 금지');
assert.deepEqual(built.QUESTIONS.map(q=>q.id),QUESTIONS.map(q=>q.id));
const records=[];
for(const chunk of built.contentManifest.chunks){
 const bytes=await readFile(new URL(chunk.path.slice(1),client));
 assert.equal(bytes.length,chunk.bytes);assert.equal(createHash('sha256').update(bytes).digest('hex'),chunk.sha256);
 const rows=JSON.parse(bytes);assert.equal(rows.length,chunk.count);assert.ok(rows.every(q=>q.subjectId===chunk.subjectId&&q.year===chunk.year));records.push(...rows);
}
built.repository.prime(records);
const bank=new Map(built.QUESTIONS.map(q=>[q.id,q]));
const patches=JSON.parse(await readFile(new URL('data/content/patches.json',root),'utf8'));
const expected=applyContentPatches(QUESTIONS.map(q=>({...structuredClone(q),choiceNotes:structuredClone(notes[q.id]||[]),review:structuredClone(verifiedReviews[q.id]||q.review||null)})),patches.patches);
for(const source of expected){
 const q=bank.get(source.id);for(const key of ['answer','acceptedAnswers','voided','options','prompt','text','content','media'])assert.deepEqual(q[key],source[key],q.id+' '+key);
 assert.deepEqual(q.choiceNotes,source.choiceNotes);
 assert.equal(q.explanation,source.explanation);assert.deepEqual(q.review,source.review);assert.deepEqual(q.solution,source.solution);
 if(q.kind==='official'){assert.equal(q.questionPdf,q.sourceUrl);assert.equal(q.answerPdf,q.answerSourceUrl);}
}
async function walk(dir,prefix=''){
 const files=[];for(const e of await readdir(dir,{withFileTypes:true})){const name=prefix+e.name;if(e.isDirectory())files.push(...await walk(new URL(e.name+'/',dir),name+'/'));else files.push(name);}return files;
}
const files=await walk(client);assert.ok(!files.some(f=>/\.(pdf|hwp|hwpx|zip)$/i.test(f)||/^(data|backups|\.deployment)\//.test(f)));
for(const f of ['src/data.js','src/civil-bank.js','src/official-questions.js','src/notes-korean.js'])assert.ok(!files.includes(f),'작성용 원본 모듈 빌드 제외 '+f);
const cache=JSON.parse(await readFile(new URL('offline-manifest.json',client),'utf8'));
assert.ok(!cache.some(f=>f.startsWith('/api/')||f.startsWith('/admin')||/\.pdf$/.test(f)));
for(const f of cache)await readFile(new URL(f==='/'?'index.html':f.slice(1),client));
for(const image of await approvedImages()){
 assert.ok(cache.includes('/'+image.path));assert.deepEqual(await readFile(new URL(image.path,client)),await readFile(new URL('public/'+image.path,root)));
}
for(const c of built.contentManifest.chunks)assert.ok(cache.includes(c.path));
const catalog=JSON.parse(await readFile(new URL('catalog/index.json',client)));
assert.equal(catalog.pages,built.contentManifest.chunks.length);
for(let i=0;i<catalog.pages;i++)assert.equal(JSON.parse(await readFile(new URL('catalog/'+i+'.json',client))).chunk,built.contentManifest.chunks[i].path);
assert.equal(await readFile(new URL('worker.js',root),'utf8'),await readFile(new URL('dist/server/index.js',root),'utf8'));
for(const f of await readdir(new URL('drizzle/',root)))assert.equal(await readFile(new URL('drizzle/'+f,root),'utf8'),await readFile(new URL('dist/server/drizzle/'+f,root),'utf8'));
const hosting=JSON.parse(await readFile(new URL('.openai/hosting.json',root),'utf8'));assert.equal(hosting.d1,'DB');assert.equal(hosting.static,undefined);
assert.equal(hosting.r2,'DOWNLOADS');
for(const f of ['android-release.js','download-server.js'])assert.equal(await readFile(new URL('src/'+f,root),'utf8'),await readFile(new URL('dist/server/src/'+f,root),'utf8'));
for(const f of ['download.html','download-admin.html'])assert.equal(await readFile(new URL(f,root),'utf8'),await readFile(new URL(f,client),'utf8'));
assert.ok(!files.includes('src/download-server.js'));
assert.ok(!cache.includes('/src/download-admin.js'));
console.log(`배포 검사 완료: ${bank.size}개 ID·본문·보기·정답·도면·해설 보존, ${catalog.pages}개 분리 파일 무결성, 초기 로드 0개, D1·원본 제외 확인`);
