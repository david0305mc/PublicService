import {createHash} from 'node:crypto';
import {QUESTIONS} from '../src/data.js';
import {contentManifest} from '../src/content-index.js';
import {runtimeFiles} from './runtime-files.mjs';
import {execFileSync} from 'node:child_process';
import {approvedImages} from './assets.mjs';
import {cp,mkdir,readFile,rm,writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

const root=fileURLToPath(new URL('../',import.meta.url));
const dist=path.join(root,'dist');
const output=path.join(dist,'client');
const images=await approvedImages();
await rm(dist,{recursive:true,force:true});
await mkdir(output,{recursive:true});
execFileSync(process.execPath,['scripts/generate-content.mjs','--check'],{cwd:root,stdio:'inherit'});
const modules=await runtimeFiles(new URL('../',import.meta.url));
for(const file of ['index.html','admin.html','coverage.html','download.html','download-admin.html','favicon.svg',...modules.map(p=>p.slice(1))]){
  await mkdir(path.dirname(path.join(output,file)),{recursive:true});await cp(path.join(root,file),path.join(output,file));
}
for(const chunk of contentManifest.chunks){
  const file=chunk.path.slice(1);await mkdir(path.dirname(path.join(output,file)),{recursive:true});await cp(path.join(root,'public',file),path.join(output,file));
}
for(const image of images){
  await mkdir(path.dirname(path.join(output,image.path)),{recursive:true});
  await cp(path.join(root,'public',image.path),path.join(output,image.path));
}
for(const page of ['index.html','admin.html']){
  const html=await readFile(path.join(output,page),'utf8');
  for(const match of html.matchAll(/(?:src|href)="(\/[^"#]+)"/g)) await readFile(path.join(output,match[1]));
}
await mkdir(path.join(dist,'server'),{recursive:true});
await cp(path.join(root,'worker.js'),path.join(dist,'server/index.js'));
await mkdir(path.join(dist,'server/src'),{recursive:true});
for(const file of ['android-release.js','download-server.js'])await cp(path.join(root,'src',file),path.join(dist,'server/src',file));
await cp(path.join(root,'drizzle'),path.join(dist,'server/drizzle'),{recursive:true});
await mkdir(path.join(dist,'server/.openai'),{recursive:true});
await cp(path.join(root,'.openai/hosting.json'),path.join(dist,'server/.openai/hosting.json'));
await mkdir(path.join(output,'vendor'),{recursive:true});
for(const file of ['pdf.min.mjs','pdf.worker.min.mjs','LICENSE']) await cp(path.join(root,'node_modules/pdfjs-dist',file==='LICENSE'?'':'build',file),path.join(output,'vendor',file));
const catalog=path.join(output,'catalog');await mkdir(catalog,{recursive:true});
const records=QUESTIONS;
for(let page=0;page<contentManifest.chunks.length;page++)await writeFile(path.join(catalog,page+'.json'),JSON.stringify({chunk:contentManifest.chunks[page].path}));
await writeFile(path.join(catalog,'index.json'),JSON.stringify({version:contentManifest.version,pages:contentManifest.chunks.length}));
const files=['/','/favicon.svg',...modules.filter(file=>!['/src/admin.js','/src/admin.css','/src/importer.js','/src/coverage.js','/src/download-admin.js'].includes(file)),...contentManifest.chunks.map(c=>c.path),...images.map(image=>'/'+image.path)];
await writeFile(path.join(output,'offline-manifest.json'),JSON.stringify(files));
const hash=createHash('sha256');for(const file of files)hash.update(await readFile(path.join(output,file==='/'?'index.html':file)));
const sw=await readFile(path.join(root,'sw.js'),'utf8');
await writeFile(path.join(output,'sw.js'),sw.replace('__FILES__',JSON.stringify(files)).replace('__BUILD__',hash.update(sw).digest('hex').slice(0,16)));
console.log(`공:부 Worker·D1 빌드 완료: 공식 ${records.filter(q=>q.kind==='official').length}문항, 예제 ${records.filter(q=>q.kind==='sample').length}문항, 승인 이미지 ${images.length}개. 원본 PDF·전체 문항 WebP·미검수 자료 제외.`);
