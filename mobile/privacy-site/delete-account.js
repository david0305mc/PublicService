// Deletes the server account of whoever signs in here. The Google ID token
// stays in memory and is sent only to API. Never read API from the address:
// a crafted link could then collect tokens.
(() => {
  'use strict';
  const API = 'https://gongbu-api.cloudflare-control-room.workers.dev';
  const CLIENT_ID = '903313117552-9sfj21f6nk395e9tv0p1fvc4t1cq17td.apps.googleusercontent.com';
  const $ = id => document.getElementById(id);
  // Inside another site's frame the buttons could be covered or disguised.
  if (window.top !== window.self) return;

  let token = null;
  let ready = false;
  const say = text => { $('status').textContent = text; };
  function show(step) {
    $('step-start').hidden = step !== 'start';
    $('step-confirm').hidden = step !== 'confirm';
  }
  function reset(text) {
    token = null;
    $('who').textContent = '';
    show('start');
    say(text);
  }

  // Only for showing which account was chosen. The server verifies the token.
  function emailOf(jwt) {
    try {
      const part = jwt.split('.')[1].replace(/-/g, '+').replace(/_/g, '/');
      const bytes = Uint8Array.from(atob(part), c => c.charCodeAt(0));
      return String(JSON.parse(new TextDecoder().decode(bytes)).email || '');
    } catch { return ''; }
  }

  function signedIn(response) {
    if (!response?.credential) return reset('Google 로그인을 완료하지 못했습니다. 다시 시도해 주세요.');
    token = response.credential;
    $('who').textContent = emailOf(token) || '선택한 Google 계정';
    say('');
    show('confirm');
    $('cancel').focus();
  }

  function loadGoogle() {
    return new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = 'https://accounts.google.com/gsi/client';
      script.onload = resolve;
      script.onerror = () => { script.remove(); reject(new Error('load')); };
      document.head.append(script);
    });
  }

  $('start').addEventListener('click', async () => {
    if (ready) return;
    $('start').disabled = true;
    say('Google 로그인을 불러오는 중입니다.');
    try {
      await loadGoogle();
      google.accounts.id.initialize({client_id: CLIENT_ID, callback: signedIn, auto_select: false});
      google.accounts.id.renderButton($('google'), {type: 'standard', size: 'large', text: 'signin_with', locale: 'ko'});
      ready = true;
      $('start').hidden = true;
      say('');
    } catch {
      $('start').disabled = false;
      say('Google 로그인을 불러오지 못했습니다. 인터넷 연결을 확인하고 다시 시도해 주세요.');
    }
  });

  $('cancel').addEventListener('click', () => reset('취소했습니다. 삭제한 것은 없습니다.'));

  $('delete').addEventListener('click', async () => {
    if (!token) return;
    $('delete').disabled = $('cancel').disabled = true;
    say('삭제하는 중입니다. 창을 닫지 마세요.');
    try {
      const reply = await fetch(`${API}/v1/account/delete-by-login`, {
        method: 'POST',
        headers: {authorization: `Bearer ${token}`, 'content-type': 'application/json'},
        body: JSON.stringify({confirm: 'DELETE'}),
        credentials: 'omit',
        signal: AbortSignal.timeout(20000),
      });
      if (reply.status === 401) return reset('로그인 확인 시간이 지났습니다. Google로 다시 로그인해 주세요. 아직 삭제하지 않았습니다.');
      const result = reply.ok ? await reply.json() : null;
      if (typeof result?.deleted !== 'boolean') return say('서버에서 삭제하지 못했습니다. 잠시 뒤 다시 시도해 주세요.');
      reset(result.deleted
        ? '계정과 서버 기록을 삭제했습니다.'
        : '이 Google 계정으로 만든 서버 계정이 없습니다. 삭제할 서버 기록이 없습니다.');
    } catch {
      say('삭제 결과를 확인하지 못했습니다. 인터넷 연결을 확인하고 다시 눌러 주세요. 이미 삭제됐다면 계정이 없다고 표시됩니다.');
    } finally {
      $('delete').disabled = $('cancel').disabled = false;
    }
  });

  $('tool').hidden = false;
})();
