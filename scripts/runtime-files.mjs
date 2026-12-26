import{readFile}from'node:fs/promises';
export async function runtimeFiles(root){
 const found=new Set(['/src/styles.css','/src/admin.css','/src/download.css']);
 async function visit(path){if(found.has(path))return;found.add(path);const text=await readFile(new URL(path.slice(1),root),'utf8');for(const m of text.matchAll(/(?:from\s*|import\s*\()\s*['"](\.\.?\/[^'"]+)['"]/g)){const url=new URL(m[1],new URL(path.slice(1),root));await visit('/'+url.pathname.slice(root.pathname.length));}}
 for(const entry of ['app','admin','coverage','download','download-admin'])await visit('/src/'+entry+'.js');
 return [...found].sort();
}
