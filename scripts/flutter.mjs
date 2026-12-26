import{existsSync}from'node:fs';import{spawnSync}from'node:child_process';import{fileURLToPath}from'node:url';import path from'node:path';
const root=fileURLToPath(new URL('../',import.meta.url));
export function flutterCommand(){
 const folder=process.env.FLUTTER_ROOT||path.join(root,'.deployment','flutter-sdk');
 const file=path.join(folder,'bin',process.platform==='win32'?'flutter.bat':'flutter');
 return existsSync(file)?file:'flutter';
}
export function runFlutter(args){const command=flutterCommand();const r=spawnSync(command,args,{cwd:path.join(root,'mobile'),stdio:'inherit',shell:process.platform==='win32'});if(r.error)throw r.error;return r.status??1;}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url))process.exit(runFlutter(process.argv.slice(2)));
