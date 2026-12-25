import { cp, mkdir, readFile, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = fileURLToPath(new URL('../', import.meta.url));
const dist = path.join(root, 'dist');
const output = path.join(dist, 'client');
await rm(dist, { recursive:true, force:true });
await mkdir(output, { recursive:true });
for (const file of ['index.html','favicon.svg','src']) {
  await cp(path.join(root,file),path.join(output,file),{recursive:true});
}
await cp(path.join(root,'public/exams'),path.join(output,'exams'),{recursive:true});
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
