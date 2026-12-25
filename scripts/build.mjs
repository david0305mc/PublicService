import {createHash} from 'node:crypto';
import { QUESTIONS } from '../src/data.js';
import { notes } from '../src/solutions.js';
import { verifiedReviews } from '../src/law-atlas.js';
import { cp, mkdir, readFile, rm, readdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = fileURLToPath(new URL('../', import.meta.url));
const dist = path.join(root, 'dist');
const output = path.join(dist, 'client');
await rm(dist, { recursive:true, force:true });
await mkdir(output, { recursive:true });
for (const file of ['index.html','admin.html','favicon.svg','src']) {
  await cp(path.join(root,file),path.join(output,file),{recursive:true});
}
// Ship only referenced PDFs. Archived per-question scans stay in the source checkout.
const pdfs=new Set(QUESTIONS.flatMap(q=>[q.questionPdf,q.answerPdf])
  .filter(Boolean).map(url=>url.split('#')[0]));
await mkdir(path.join(output,'exams'),{recursive:true});
for (const file of pdfs) {
  if(!/^\/exams\/[a-z0-9-]+\.pdf$/.test(file))throw Error('잘못된 기출 PDF 경로 '+file);
  await cp(path.join(root,'public',file),path.join(output,file));
}
// Verify every local module, stylesheet and PDF referenced by the shipped UI exists.
const html = await readFile(path.join(output,'index.html'),'utf8');
for (const match of html.matchAll(/(?:src|href)="(\/[^"#]+)"/g)) {
  await readFile(path.join(output,match[1]));
}
await mkdir(path.join(dist,'server'),{recursive:true});
await cp(path.join(root,'worker.js'), path.join(dist,'server/index.js'));
await cp(path.join(root,'drizzle'), path.join(dist,'server/drizzle'),{recursive:true});
await cp(path.join(root,'.openai/hosting.json'),path.join(dist,'server/.openai/hosting.json'));
console.log('공:부 앱과 동기화 서버 빌드 완료');
await mkdir(path.join(output,'vendor'),{recursive:true});
for(const file of ['pdf.min.mjs','pdf.worker.min.mjs','LICENSE']){
  await cp(path.join(root,'node_modules/pdfjs-dist',file==='LICENSE'?'':'build',file),path.join(output,'vendor',file));
}
const catalog=path.join(output,'catalog');
await mkdir(catalog,{recursive:true});
const records=QUESTIONS.map(q=>({...q,choiceNotes:notes[q.id],review:verifiedReviews[q.id]||null}));
const chunk=40;
for(let offset=0;offset<records.length;offset+=chunk){
  await writeFile(path.join(catalog,offset/chunk+'.json'),JSON.stringify(records.slice(offset,offset+chunk)));
}
const version=createHash('sha256').update(JSON.stringify(records)).digest('hex').slice(0,16);
await writeFile(path.join(catalog,'index.json'),JSON.stringify({version,pages:Math.ceil(records.length/chunk)}));
const files=['/','/favicon.svg',...(await readdir(path.join(output,'src'))).filter(f=>!['admin.js','admin.css','importer.js'].includes(f)).map(f=>'/src/'+f)];
const hash=createHash('sha256');
for (const file of files) hash.update(await readFile(path.join(output,file==='/'?'index.html':file)));
const sw=await readFile(path.join(root,'sw.js'),'utf8');
await writeFile(path.join(output,'sw.js'),sw.replace('__FILES__',JSON.stringify(files)).replace('__BUILD__',hash.update(sw).digest('hex').slice(0,16)));
