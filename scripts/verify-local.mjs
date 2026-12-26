import assert from'node:assert/strict';
import{createHash}from'node:crypto';
import{contentManifest}from'../src/content-index.js';
import{approvedImages}from'./assets.mjs';
const base=new URL(process.argv[2]||'http://127.0.0.1:5173');
assert.ok(['127.0.0.1','localhost','[::1]'].includes(base.hostname),'로컬 서버 주소를 지정하세요.');
const get=async path=>{const response=await fetch(new URL(path,base),{signal:AbortSignal.timeout(20000)});assert.equal(response.status,200,path);return{bytes:Buffer.from(await response.arrayBuffer()),type:response.headers.get('content-type')||''};};
const {bytes}=await get('/offline-manifest.json'),paths=JSON.parse(bytes),images=await approvedImages();
const expected=new Map([...contentManifest.chunks.map(c=>[c.path,c.sha256]),...images.map(i=>['/'+i.path,i.sha256])]);
for(let i=0;i<paths.length;i+=8)await Promise.all(paths.slice(i,i+8).map(async path=>{
 const result=await get(path),digest=expected.get(path);
 if(digest)assert.equal(createHash('sha256').update(result.bytes).digest('hex'),digest,path);
 if(path.endsWith('.webp'))assert.match(result.type,/image\/webp/);
 if(path.startsWith('/content/'))assert.match(result.type,/application\/json/);
}));
for(const path of expected.keys())assert.ok(paths.includes(path),'오프라인 목록 누락: '+path);
for(const path of ['/AGENTS.md','/data/originals/','/.git/config','/mobile/assets/bank/questions.json'])assert.equal((await fetch(new URL(path,base))).status,404,path);
console.log(`로컬 HTTP 검증: 캐시 ${paths.length}개·이미지 ${images.length}개·문항파일 ${contentManifest.chunks.length}개 해시/MIME·비공개 경로4개 통과`);
