import {androidRelease as release} from './android-release.js';

const access = document.querySelector('#upload-access');
const form = document.querySelector('#apk-upload-form');
const progress = document.querySelector('#upload-progress');
const meter = document.querySelector('#upload-meter');
const button = document.querySelector('#upload-button');
try {
  const response = await fetch('/api/admin/android-release', {cache: 'no-store'});
  if (response.status === 401) {
    access.textContent = '파일을 등록하려면 관리자 계정으로 로그인해 주세요.';
    document.querySelector('#upload-signin').hidden = false;
  } else if (!response.ok) access.textContent = '관리자 권한 또는 파일 저장소를 확인할 수 없습니다.';
  else {
    const info = await response.json();
    access.textContent = info.available ? '승인된 설치 파일이 이미 등록되어 있습니다.' : `${release.filename} · ${(release.bytes / 1e6).toFixed(1)} MB 등록 준비`;
    form.hidden = info.available;
  }
} catch {access.textContent = '권한 확인에 실패했습니다. 새로고침해 주세요.';}

form.addEventListener('submit', async event => {
  event.preventDefault();
  const file = document.querySelector('#apk-file').files[0];
  if (!file || file.size !== release.bytes) {progress.textContent = '파일 크기가 승인된 APK와 다릅니다.'; return;}
  button.disabled = true; progress.textContent = '파일 SHA-256을 확인하고 있습니다…';
  try {
    const digest = await crypto.subtle.digest('SHA-256', await file.arrayBuffer());
    const sha256 = Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join('');
    if (sha256 !== release.sha256) throw Error('승인된 APK와 파일 해시가 다릅니다.');
    const result = await new Promise((resolve, reject) => {
      const xhr = new XMLHttpRequest();
      xhr.open('POST', '/api/admin/android-release');
      xhr.setRequestHeader('Content-Type', 'application/vnd.android.package-archive');
      xhr.responseType = 'json'; xhr.timeout = 300000;
      xhr.upload.onprogress = e => {
        meter.hidden = false;
        if (e.lengthComputable) {meter.value = 100 * e.loaded / e.total; progress.textContent = `업로드 ${Math.round(meter.value)}%`;}
      };
      xhr.onload = () => xhr.status >= 200 && xhr.status < 300 ? resolve(xhr.response) : reject(Error(xhr.response?.error || `업로드 실패 (${xhr.status})`));
      xhr.onerror = () => reject(Error('네트워크 연결을 확인해 주세요.'));
      xhr.ontimeout = () => reject(Error('업로드 시간이 초과되었습니다. 상태를 확인한 뒤 다시 시도해 주세요.'));
      xhr.send(file);
    });
    if (!result.available) throw Error('파일 등록 결과를 확인할 수 없습니다.');
    progress.textContent = '업로드와 무결성 검증 완료. 공개 다운로드 페이지에서 받을 수 있습니다.';
    access.textContent = '설치 파일 등록 완료';
  } catch (error) {progress.textContent = error.message; button.disabled = false;}
});
