const repository = 'david0305mc/PublicService';
const latest = `https://github.com/${repository}/releases/latest`;
const link = document.querySelector('#apk-download');
const status = document.querySelector('#download-status');
// A usable permanent link remains even if GitHub metadata is unavailable.
link.href = latest + '/download/smart-gichul.apk';
link.addEventListener('click', () => {
  status.textContent = '다운로드가 시작되면 휴대폰의 다운로드 폴더를 확인해 주세요.';
});
const ios = /iPad|iPhone|iPod/.test(navigator.userAgent);
if (ios) status.textContent = 'Android 전용 설치 파일입니다. iPhone에는 설치할 수 없어요.';
try {
  const response = await fetch(`https://api.github.com/repos/${repository}/releases/latest`, {
    headers: {Accept: 'application/vnd.github+json'},
    signal: AbortSignal.timeout(6000),
  });
  if (response.ok) {
    const release = await response.json();
    const asset = release.assets?.find(item => item.name === 'smart-gichul.apk'
      && item.state === 'uploaded'
      && typeof item.browser_download_url === 'string'
      && item.browser_download_url.startsWith(`https://github.com/${repository}/releases/download/`)
      && item.browser_download_url.endsWith('/smart-gichul.apk'));
    if (asset && !release.draft && !release.prerelease) {
      const version = /^android-v(\d+\.\d+\.\d+)-(\d+)-build(\d+)$/.exec(release.tag_name);
      document.querySelector('[data-version]').textContent = version ? version[1] : '최신 공개 버전';
      const published = new Date(release.published_at);
      if (release.published_at && !Number.isNaN(published.getTime())) {
        // Always Korean time, whatever the visitor's device is set to.
        const part = Object.fromEntries(new Intl.DateTimeFormat('en-US', {
          timeZone: 'Asia/Seoul', hourCycle: 'h23', year: 'numeric', month: '2-digit',
          day: '2-digit', hour: '2-digit', minute: '2-digit',
        }).formatToParts(published).map(({type, value}) => [type, value]));
        const updated = document.querySelector('[data-updated]');
        updated.textContent = `업데이트 ${part.year}.${part.month}.${part.day} ${part.hour}:${part.minute}`
          + (version ? ` · 빌드 ${version[3]}` : '');
        updated.hidden = false;
      }
      if (Number.isFinite(asset.size) && asset.size > 0) {
        document.querySelector('[data-size]').textContent = `${(asset.size / 1e6).toFixed(1)} MB`;
      }
      if (/^sha256:[a-f0-9]{64}$/.test(asset.digest || '')) {
        document.querySelector('#apk-checksum').textContent = asset.digest.slice(7);
      }
    }
  }
} catch { /* Keep the fixed latest APK link usable on API limits or network errors. */ }
