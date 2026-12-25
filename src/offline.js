// The app installs all bundled text at once. Never prefetch the source PDFs.
export async function checkOffline() {
  if(!navigator.serviceWorker || !window.caches) throw Error('이 브라우저에서는 오프라인 저장을 지원하지 않습니다.');
  const ready=await Promise.race([navigator.serviceWorker.ready,new Promise(resolve=>setTimeout(()=>resolve(null),9000))]);
  if(!ready)throw Error('오프라인 준비에 실패했습니다. 온라인에서 새로고침 후 다시 시도하세요.');
  const keys=(await caches.keys()).filter(k=>k.startsWith('gongbu-shell-'));
  const name=keys.at(-1);
  const cache=name&&await caches.open(name);
  if(!cache || !await cache.match('/src/transcript.js') || !await cache.match('/src/data.js')){
    throw Error('기출 자료를 준비하고 있습니다. 새로고침 후 다시 확인하세요.');
  }
}
