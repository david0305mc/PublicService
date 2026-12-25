// Install only the app shell; cache requested public chunks/images on demand.
// Requests for original PDFs, private APIs and admin tools go to the network.
const shell='gongbu-shell-__BUILD__';
const files=__FILES__;
self.addEventListener('install',event=>event.waitUntil((async()=>{
  const cache=await caches.open(shell);
  await cache.addAll(files.filter(p=>!p.startsWith('/content/')&&!p.startsWith('/images/')));
  for(const key of await caches.keys()){
    if(!key.startsWith('gongbu-shell-')||key===shell)continue;
    const old=await caches.open(key);
    // Old releases stored every question in the monolithic JS bank. Preserve
    // that completed offline library in this one-time format migration.
    if(await old.match('/src/civil-bank.js')||await old.match('/offline-ready')){
      await cache.addAll(files);await cache.put('/offline-ready',new Response('1'));break;
    }
  }
  await self.skipWaiting();
})()));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
  for(const key of await caches.keys()){
    if(key.startsWith('gongbu-shell-')&&key!==shell){
      const old=await caches.open(key),current=await caches.open(shell);
      for(const path of files.filter(p=>p.startsWith('/content/')||p.startsWith('/images/'))){const hit=await old.match(path);if(hit&&!await current.match(path))await current.put(path,hit);}
      await caches.delete(key);
    }else if(key==='gongbu-scans-v1')await caches.delete(key);
  }
  await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
  const url=new URL(event.request.url);
  if(event.request.method!=='GET'||url.origin!==self.location.origin||url.search||!files.includes(url.pathname))return;
  event.respondWith((async()=>{
    const cache=await caches.open(shell);
    const hit=await cache.match(event.request);if(hit)return hit;
    const response=await fetch(event.request);
    if(response.ok){try{await cache.put(event.request,response.clone());}catch{/* Quota failure must not prevent online study. */}}
    return response;
  })());
});
