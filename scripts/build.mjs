import { cp, mkdir, readFile, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = fileURLToPath(new URL('../', import.meta.url));
const output = path.join(root, 'dist');
await rm(output, { recursive:true, force:true });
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
console.log('정적 배포 파일 준비 완료: dist/ (앱·스타일·기출 PDF)');
