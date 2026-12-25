import { readdirSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
const files = ['server.mjs', 'sw.js', 'worker.js', ...['src','scripts','tests'].flatMap(dir => readdirSync(new URL(`../${dir}/`,import.meta.url)).filter(file => /\.(m?js)$/.test(file)).map(file => `${dir}/${file}`))];
for (const file of files) {
  const result = spawnSync(process.execPath,['--check',file],{ stdio:'inherit', cwd:new URL('../',import.meta.url) });
  if (result.status !== 0) process.exit(result.status || 1);
}
console.log(`JavaScript 구문 검사 완료: ${files.length}개 파일`);
