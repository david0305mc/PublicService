import{spawnSync}from'node:child_process';import{fileURLToPath}from'node:url';
import{verifyWebFreeze}from'./verify-web-freeze.mjs';import{runFlutter}from'./flutter.mjs';
await verifyWebFreeze();
const root=new URL('../',import.meta.url);
const check=spawnSync(process.execPath,['scripts/export-mobile.mjs','--check'],{cwd:fileURLToPath(root),stdio:'inherit'});if(check.status!==0)process.exit(check.status??1);
const tests=runFlutter(['test']);if(tests)process.exit(tests);
const frozen=await verifyWebFreeze();console.log(`앱 검증 완료 · 웹 ${frozen.siteVersion} 고정 · 사이트 배포 없음`);
