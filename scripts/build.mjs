import {createHash} from 'node:crypto';
import {QUESTIONS} from '../src/data.js';
import {notes} from '../src/solutions.js';
import {verifiedReviews} from '../src/law-atlas.js';
import {approvedImages} from './assets.mjs';
import {cp,mkdir,readFile,rm,readdir,writeFile} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';

const root=fileURLToPath(new URL('../',import.meta.url));
const dist=path.join(root,'dist');
const output=path.join(dist,'client');
const images=await approvedImages();
await rm(dist,{recursive:true,force:true});
await mkdir(output,{recursive:true});
for(const file of ['index.html','admin.html','favicon.svg','src']) await cp(path.join(root,file),path.join(output,file),{recursive:true});
// Keep the complete production question bank, while linking excluded originals to their official notices.
const fallback=`\n// Original PDFs stay in the local source archive.\nfor(const question of QUESTIONS) if(question.kind==='official') {\n  question.questionPdf=question.sourceUrl;\n  question.answerPdf=question.answerSourceUrl;\n}\n`;
const dataFile=path.join(output,'src/data.js');
await writeFile(dataFile,await readFile(dataFile,'utf8')+fallback);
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
await cp(path.join(root,'drizzle'),path.join(dist,'server/drizzle'),{recursive:true});
await mkdir(path.join(dist,'server/.openai'),{recursive:true});
await cp(path.join(root,'.openai/hosting.json'),path.join(dist,'server/.openai/hosting.json'));
await mkdir(path.join(output,'vendor'),{recursive:true});
for(const file of ['pdf.min.mjs','pdf.worker.min.mjs','LICENSE']) await cp(path.join(root,'node_modules/pdfjs-dist',file==='LICENSE'?'':'build',file),path.join(output,'vendor',file));
const catalog=path.join(output,'catalog');await mkdir(catalog,{recursive:true});
const records=QUESTIONS.map(q=>({...q,questionPdf:q.kind==='official'?q.sourceUrl:q.questionPdf,answerPdf:q.kind==='official'?q.answerSourceUrl:q.answerPdf,choiceNotes:notes[q.id],review:verifiedReviews[q.id]||null}));
const chunk=40;
for(let offset=0;offset<records.length;offset+=chunk) await writeFile(path.join(catalog,offset/chunk+'.json'),JSON.stringify(records.slice(offset,offset+chunk)));
const version=createHash('sha256').update(JSON.stringify(records)).digest('hex').slice(0,16);
await writeFile(path.join(catalog,'index.json'),JSON.stringify({version,pages:Math.ceil(records.length/chunk)}));
const files=['/','/favicon.svg',...(await readdir(path.join(output,'src'))).filter(file=>!file.startsWith('admin')&&file!=='importer.js').map(file=>'/src/'+file),...images.map(image=>'/'+image.path)];
await writeFile(path.join(output,'offline-manifest.json'),JSON.stringify(files));
const hash=createHash('sha256');for(const file of files)hash.update(await readFile(path.join(output,file==='/'?'index.html':file)));
const sw=await readFile(path.join(root,'sw.js'),'utf8');
await writeFile(path.join(output,'sw.js'),sw.replace('__FILES__',JSON.stringify(files)).replace('__BUILD__',hash.update(sw).digest('hex').slice(0,16)));
console.log(`공:부 Worker·D1 빌드 완료: 공식 ${records.filter(q=>q.kind==='official').length}문항, 예제 ${records.filter(q=>q.kind==='sample').length}문항, 승인 이미지 ${images.length}개. 원본 PDF·전체 문항 WebP·미검수 자료 제외.`);
