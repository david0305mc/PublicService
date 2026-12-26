import {androidRelease as release} from './android-release.js';

const link = document.querySelector('#apk-download');
const status = document.querySelector('#download-status');
document.querySelector('[data-version]').textContent = release.version;
document.querySelector('[data-size]').textContent = `${(release.bytes / 1e6).toFixed(1)} MB`;
document.querySelector('#apk-checksum').textContent = release.sha256;
link.href = release.path;
link.download = release.filename;
link.addEventListener('click', event => {
  if (link.getAttribute('aria-disabled') === 'true') {event.preventDefault(); return;}
  status.textContent = '다운로드가 시작되면 휴대폰의 다운로드 폴더를 확인해 주세요.';
});
try {
  const response = await fetch('/api/android-release', {cache: 'no-store'});
  const info = response.ok ? await response.json() : null;
  if (!info || !info.available) {
    link.setAttribute('aria-disabled', 'true'); link.removeAttribute('href');
    status.textContent = '설치 파일을 준비하고 있습니다. 잠시 후 새로고침해 주세요.';
  } else if (/iPad|iPhone|iPod/.test(navigator.userAgent)) {
    status.textContent = 'Android 전용 설치 파일입니다. iPhone에는 설치할 수 없어요.';
  }
} catch {/* Keep the normal download link available if the metadata check fails. */}
