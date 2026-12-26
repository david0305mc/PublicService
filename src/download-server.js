import {androidRelease, androidReleases} from './android-release.js';

const mime = 'application/vnd.android.package-archive';
const json = (body, status = 200, extra = {}) => Response.json(body, {
  status, headers: {'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...extra},
});
const ready = (object, release) => !!object && object.size === release.bytes && object.customMetadata?.sha256 === release.sha256;
const publicRelease = release => {
  const {objectKey, ...metadata} = release;
  return metadata;
};

// Only registered versioned public files can be read. Bucket listing and arbitrary
// object writes are never exposed, and the APK is streamed without buffering.
export async function androidDownloads(request, env) {
  const url = new URL(request.url);
  const upload = url.pathname === '/api/admin/android-release';
  const release = androidReleases.find(item => item.path === url.pathname) ?? androidRelease;
  const disposition = `attachment; filename="${release.filename}"`;
  if (upload) {
    const user = request.headers.get('oai-authenticated-user-id');
    const email = request.headers.get('oai-authenticated-user-email');
    if (!user) return json({error: '로그인이 필요합니다.'}, 401);
    if (!email || !env.STUDY_ADMIN_EMAIL || email.toLowerCase() !== env.STUDY_ADMIN_EMAIL.trim().toLowerCase()) {
      return json({error: '관리자만 파일을 등록할 수 있습니다.'}, 403);
    }
  }
  const bucket = env.DOWNLOADS;
  if (!bucket) return json({error: '다운로드 저장소를 준비하고 있습니다.'}, 503, {'Retry-After': '60'});
  if (url.pathname === '/api/android-release' || upload) {
    if (!['GET', 'HEAD', ...(upload ? ['POST'] : [])].includes(request.method)) {
      return json({}, 405, {Allow: upload ? 'GET, HEAD, POST' : 'GET, HEAD'});
    }
    if (request.method === 'POST') {
      if (request.headers.get('origin') !== url.origin || request.headers.get('sec-fetch-site') === 'cross-site') return json({}, 403);
      if (![mime, 'application/octet-stream'].includes(request.headers.get('content-type'))) return json({error: 'APK 파일을 선택해 주세요.'}, 415);
      if (request.headers.get('content-length') !== String(release.bytes) || !request.body) return json({error: '파일 크기가 승인된 APK와 다릅니다.'}, 400);
      const current = await bucket.head(release.objectKey);
      if (current) return ready(current, release) ? json({available: true, existing: true}) : json({error: '같은 버전의 다른 파일이 있어 덮어쓰지 않았습니다.'}, 409);
      try {
        const stored = await bucket.put(release.objectKey, request.body, {
          onlyIf: {etagDoesNotMatch: '*'},
          sha256: release.sha256,
          httpMetadata: {contentType: mime, contentDisposition: disposition},
          customMetadata: {sha256: release.sha256, version: release.version, versionCode: String(release.versionCode)},
        });
        if (!stored) return json({error: '다른 업로드가 먼저 완료됐습니다. 상태를 다시 확인해 주세요.'}, 409);
        if (!ready(stored, release)) return json({error: '저장된 파일의 크기 또는 메타데이터를 확인할 수 없습니다.'}, 502);
        return json({available: true}, 201);
      } catch {
        return json({error: '파일 무결성 확인 또는 저장에 실패했습니다. 승인된 APK를 다시 선택해 주세요.'}, 422);
      }
    }
    const object = await bucket.head(release.objectKey);
    const result = json({...publicRelease(release), available: ready(object, release), ...(upload ? {admin: true} : {})});
    return request.method === 'HEAD' ? new Response(null, result) : result;
  }
  if (url.pathname !== release.path) return json({}, 404);
  if (!['GET', 'HEAD'].includes(request.method)) return json({}, 405, {Allow: 'GET, HEAD'});
  const object = await bucket.head(release.objectKey);
  if (!ready(object, release)) return json({error: '설치 파일을 준비하고 있습니다. 잠시 후 다시 시도해 주세요.'}, 503, {'Retry-After': '60'});
  const headers = new Headers({
    'Content-Type': mime, 'Content-Disposition': disposition,
    'Content-Length': String(object.size), 'Accept-Ranges': 'bytes',
    'ETag': object.httpEtag, 'Cache-Control': 'public, max-age=31536000, immutable',
    'X-Content-Type-Options': 'nosniff', 'X-APK-SHA256': release.sha256,
  });
  const match = request.headers.get('if-none-match');
  if (match === '*' || match?.split(',').map(x => x.trim()).includes(object.httpEtag)) return new Response(null, {status: 304, headers});
  if (request.method === 'HEAD') return new Response(null, {headers});
  let range;
  const rangeHeader = request.headers.get('range');
  const ifRange = request.headers.get('if-range');
  if (rangeHeader && (!ifRange || ifRange === object.httpEtag)) {
    const parts = /^bytes=(\d*)-(\d*)$/.exec(rangeHeader);
    let start, end;
    if (parts && (parts[1] || parts[2])) {
      if (!parts[1]) {start = Math.max(0, object.size - Number(parts[2])); end = object.size - 1;}
      else {start = Number(parts[1]); end = parts[2] ? Math.min(Number(parts[2]), object.size - 1) : object.size - 1;}
    }
    if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start < 0 || start >= object.size || end < start) {
      headers.set('Content-Range', `bytes */${object.size}`); headers.set('Content-Length', '0');
      return new Response(null, {status: 416, headers});
    }
    range = {offset: start, length: end - start + 1};
    headers.set('Content-Range', `bytes ${start}-${end}/${object.size}`);
    headers.set('Content-Length', String(range.length));
  }
  const file = await bucket.get(release.objectKey, range ? {range} : undefined);
  if (!file?.body) return json({error: '파일을 불러올 수 없습니다.'}, 503);
  return new Response(file.body, {status: range ? 206 : 200, headers});
}
