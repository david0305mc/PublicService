import{spawnSync}from'node:child_process';import{existsSync}from'node:fs';import{fileURLToPath}from'node:url';import path from'node:path';
import{verifyWebFreeze}from'./verify-web-freeze.mjs';import{flutterCommand,runFlutter}from'./flutter.mjs';
const root=fileURLToPath(new URL('../',import.meta.url));
await verifyWebFreeze();
const check=spawnSync(process.execPath,['scripts/export-mobile.mjs','--check'],{cwd:root,stdio:'inherit'});if(check.status!==0)process.exit(check.status??1);
if(process.platform==='darwin'){
 const env={...process.env};env.PATH=path.dirname(flutterCommand())+path.delimiter+env.PATH;
 const sdk=path.join(root,'.deployment','android-sdk');if(!env.ANDROID_HOME&&existsSync(sdk))env.ANDROID_HOME=sdk;
 if(!env.JAVA_HOME){const j=spawnSync('/usr/libexec/java_home',['-v','17'],{encoding:'utf8'});if(j.status===0)env.JAVA_HOME=j.stdout.trim();}
 if(env.JAVA_HOME)env.PATH=path.join(env.JAVA_HOME,'bin')+path.delimiter+env.PATH;
 const child=spawnSync(process.execPath,['scripts/python.mjs','scripts/android-release.py','--require-existing-key','--format','apk'],{cwd:root,env,stdio:'inherit'});if(child.status!==0)process.exit(child.status??1);
}else{
 if(!process.env.SMART_GICHUL_UPLOAD_STORE||!process.env.SMART_GICHUL_UPLOAD_PASSWORD)throw Error('기존 업로드 서명 환경 변수를 준비하세요. 키를 새로 만들거나 디버그 키로 대체하지 않습니다.');
 const status=runFlutter(['build','apk','--release','--target-platform','android-arm,android-arm64']);if(status)process.exit(status);
}
const verify=spawnSync(process.execPath,['scripts/python.mjs','scripts/verify-mobile-apk.py'],{cwd:root,stdio:'inherit'});if(verify.status!==0)process.exit(verify.status??1);
await verifyWebFreeze();console.log('APK 빌드 완료 · 외부 APK 교체/스토어 업로드/웹 배포 없음');
