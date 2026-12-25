const bucket='gongbu-scans-v1';
export async function saveOffline(pool,onProgress) {
  if(!navigator.serviceWorker || !window.caches) throw Error('이 브라우저에서는 오프라인 저장을 지원하지 않습니다.');
  const ready=await Promise.race([navigator.serviceWorker.ready,new Promise(resolve=>setTimeout(()=>resolve(null),9000))]);
  if(!ready)throw Error('오프라인 준비에 실패했습니다. 온라인에서 새로고침 후 다시 시도하세요.');
  const cache=await caches.open(bucket);
  const queue=[...new Set(pool.map(q=>q.image).filter(Boolean))];
  let done=0,failed=0,total=queue.length;
  await Promise.all(Array.from({length:4},async()=>{
    while(queue.length){
      const url=queue.shift();
      try{
        if(!await cache.match(url)){
          const r=await fetch(url);
          if(!r.ok||!r.headers.get('content-type')?.startsWith('image/'))throw Error();
          await cache.put(url,r);
        }
        done++;
      }catch{failed++;}
      onProgress(done,total,failed);
    }
  }));
  return {done,total,failed};
}
