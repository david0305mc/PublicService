// Cache only public study assets, never authenticated API responses or the admin page.
const shell='gongbu-shell-__BUILD__';
const media='gongbu-scans-v1';
const files=__FILES__;
self.addEventListener('install',event=>event.waitUntil(
  caches.open(shell).then(c=>c.addAll(files)).then(()=>self.skipWaiting())
));
self.addEventListener('activate',event=>event.waitUntil((async()=>{
  for(const key of await caches.keys())if(key.startsWith('gongbu-shell-')&&key!==shell)await caches.delete(key);
  await self.clients.claim();
})()));
self.addEventListener('fetch',event=>{
  const url=new URL(event.request.url);
  if(event.request.method!=='GET'||url.origin!==self.location.origin||url.search)return;
  const image=/^\/exams\/[a-z0-9-]+\.webp$/.test(url.pathname);
  if(!image&&!files.includes(url.pathname))return;
  event.respondWith((async()=>{
    const c=await caches.open(image?media:shell);
    const cached=await c.match(event.request);
    if(cached)return cached;
    const res=await fetch(event.request);
    if(res.ok && image && res.headers.get('content-type')?.startsWith('image/'))await c.put(event.request,res.clone());
    return res;
  })());
});
