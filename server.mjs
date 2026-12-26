import http from 'node:http';
import {createHash} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
import {QUESTIONS} from './src/data.js';
import {approvedImages} from './scripts/assets.mjs';
import {runtimeFiles} from './scripts/runtime-files.mjs';
import {contentManifest} from './src/content-index.js';

const root=fileURLToPath(new URL('.',import.meta.url));
const types={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.mjs':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.svg':'image/svg+xml','.json':'application/json; charset=utf-8','.pdf':'application/pdf','.webp':'image/webp'};
const portIndex=process.argv.indexOf('--port');
const port=Number(portIndex>=0?process.argv[portIndex+1]:process.env.PORT||5173);
if(!Number.isInteger(port)||port<1||port>65535)throw Error('포트는 1~65535 사이 정수여야 합니다.');
const imageFiles=new Set((await approvedImages()).map(image=>'/'+image.path));
const pdfFiles=new Set(QUESTIONS.flatMap(q=>[q.questionPdf,q.answerPdf]).filter(Boolean).map(url=>url.split('#')[0]).filter(url=>/^\/exams\/[a-z0-9-]+\.pdf$/.test(url)));
const modules=await runtimeFiles(new URL('./',import.meta.url));
const chunkFiles=new Set(contentManifest.chunks.map(c=>c.path));
const appFiles=new Set(['/','/index.html','/admin.html','/coverage.html','/download.html','/download-admin.html','/favicon.svg',...modules]);
const files=['/','/favicon.svg',...modules.filter(file=>!['/src/admin.js','/src/admin.css','/src/importer.js','/src/coverage.js','/src/download-admin.js'].includes(file)),...chunkFiles,...imageFiles];
const vendors={'/vendor/pdf.min.mjs':'build/pdf.min.mjs','/vendor/pdf.worker.min.mjs':'build/pdf.worker.min.mjs','/vendor/LICENSE':'LICENSE'};
const server=http.createServer(async(req,res)=>{
  try{
    const requested=decodeURIComponent(new URL(req.url,'http://localhost').pathname);
    const pathname=({'/download':'/download.html','/download-admin':'/download-admin.html'})[requested]||requested;
    if(!['GET','HEAD'].includes(req.method)){res.writeHead(405);res.end();return;}
    let body,extension=path.extname(pathname);
    if(pathname==='/offline-manifest.json')body=JSON.stringify(files);
    else if(pathname==='/sw.js'){
      const sw=await readFile(path.join(root,'sw.js'),'utf8');const hash=createHash('sha256').update(sw);
      for(const file of files)hash.update(await readFile(path.join(root,(imageFiles.has(file)||chunkFiles.has(file))?'public':'',file==='/'?'index.html':file)));
      body=sw.replace('__FILES__',JSON.stringify(files)).replace('__BUILD__',hash.digest('hex').slice(0,16));
    }else if(vendors[pathname])body=await readFile(path.join(root,'node_modules/pdfjs-dist',vendors[pathname]));
    else{
      const publicFile=pdfFiles.has(pathname)||imageFiles.has(pathname)||chunkFiles.has(pathname);
      if(!publicFile&&!appFiles.has(pathname)){res.writeHead(404);res.end('Not found');return;}
      const filename=path.join(root,publicFile?'public':'',pathname==='/'?'index.html':pathname);body=await readFile(filename);
      if(pathname==='/')extension='.html';
    }
    res.writeHead(200,{'Content-Type':types[extension]||'application/octet-stream','Cache-Control':'no-cache','X-Content-Type-Options':'nosniff'});
    res.end(req.method==='HEAD'?undefined:body);
  }catch{res.writeHead(404);res.end('Not found');}
});
server.listen(port,'127.0.0.1',()=>console.log(`공:부 → http://localhost:${port}`));
