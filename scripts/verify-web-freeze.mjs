import{readFile}from'node:fs/promises';
import{createHash}from'node:crypto';
import{pathToFileURL}from'node:url';
const root=new URL('../',import.meta.url);
export async function verifyWebFreeze(){
 const frozen=JSON.parse(await readFile(new URL('mobile/content/web-freeze.json',root),'utf8'));
 for(const [file,sha]of Object.entries(frozen.files)){
  const bytes=await readFile(new URL(file,root));
  if(createHash('sha256').update(bytes).digest('hex')!==sha)throw Error('웹 고정 파일 변경 금지: '+file);
 }
 return frozen;
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url){const f=await verifyWebFreeze();console.log(`웹 ${f.siteVersion} 고정 검사: ${Object.keys(f.files).length}개 파일 해시 일치 · 배포 실행 없음`);}
