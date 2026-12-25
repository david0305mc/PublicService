// Opening a subject caches only its requested chunks and figures. The explicit
// offline action downloads the full public study library, never private APIs.
export async function checkOffline(){
 if(!navigator.serviceWorker||!window.caches)throw Error('이 브라우저에서는 오프라인 저장을 지원하지 않습니다.');
 const ready=await Promise.race([navigator.serviceWorker.ready,new Promise(resolve=>setTimeout(()=>resolve(null),9000))]);
 if(!ready)throw Error('온라인에서 새로고침 후 다시 시도해 주세요.');
 const keys=(await caches.keys()).filter(k=>k.startsWith('gongbu-shell-'));const name=keys.at(-1);
 if(!name)throw Error('학습 앱을 준비하고 있습니다. 새로고침 후 다시 시도해 주세요.');
 const cache=await caches.open(name),response=await fetch('/offline-manifest.json',{cache:'no-store'});
 if(!response.ok)throw Error('오프라인 목록을 확인하지 못했습니다.');
 const files=await response.json();
 if(!Array.isArray(files)||files.some(p=>typeof p!=='string'||!/^\/(?:$|favicon\.svg$|src\/[a-z-]+\.(?:js|css)$|content\/[a-z-]+\/(?:\d{4}|samples)\/[a-f0-9]{16}\.json$|images\/[a-z0-9_\/-]+\.webp$)/.test(p)))throw Error('오프라인 목록이 올바르지 않습니다.');
 let next=0;
 await Promise.all(Array.from({length:4},async()=>{
  while(next<files.length){const path=files[next++];if(await cache.match(path))continue;
   const res=await fetch(path);if(!res.ok)throw Error('일부 자료를 저장하지 못했습니다. 연결을 확인하고 다시 시도해 주세요.');await cache.put(path,res);
  }
 }));
 for(const p of files)if(!await cache.match(p))throw Error('일부 자료가 저장되지 않았습니다. 저장 공간을 확인해 주세요.');
 await cache.put('/offline-ready',new Response('1'));
}
