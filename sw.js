// The public shell includes the complete text bank and its explanations.
// Requests for original PDFs, private APIs and admin tools go to the network.
const shell='gongbu-shell-__BUILD__';
const files=__FILES__;
self.addEventListener('install',event=>event.waitUntil(
  caches.open(shell).then(c=>c.addAll(files)).then(()=>self.skipWaiting())
));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
  for(const key of await caches.keys()){
    if(key==='gongbu-scans-v1'||(key.startsWith('gongbu-shell-')&&key!==shell))await caches.delete(key);
  }
  await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
  const url=new URL(event.request.url);
  if(event.request.method!=='GET'||url.origin!==self.location.origin||url.search||!files.includes(url.pathname))return;
  event.respondWith((async()=>{
    const cache=await caches.open(shell);
    return await cache.match(event.request) || fetch(event.request);
  })());
});
