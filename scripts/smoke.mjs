import assert from 'node:assert/strict';
const base = process.argv[2] || 'http://localhost:5173';
const home = await fetch(base);
assert.equal(home.status,200);
assert.match(await home.text(),/공:부/);
const list = await (await fetch(`${base}/offline-manifest.json`)).json();
assert.ok(list.includes('/src/app.js'));
assert.ok(!list.some(file => file.endsWith('.pdf')));
for (const file of list) {
  const response = await fetch(base + file);
  assert.equal(response.status,200, file);
  assert.equal(response.headers.get('x-content-type-options'),'nosniff',file);
}
for (const file of ['/.git/config','/.env','/AGENTS.md','/data/official-sources.json','/data/originals/secret.pdf','/data/staging/pages.json','/backups/record.json','/scripts/pipeline.py','/images/unapproved.webp','/public/exams/national-2025-law.pdf','/data/imports/national-2026.json','/data/drafts/national-2026-civil-mechanics.explanations.json','/data/staging/civil-review.html']) {
  assert.equal((await fetch(base + file)).status,404,file);
}
const pdf = await fetch(`${base}/exams/national-2025-law.pdf`);
assert.equal(pdf.status,200); assert.equal(pdf.headers.get('content-type'),'application/pdf');
assert.equal((await fetch(base,{method:'POST'})).status,405);
console.log(`로컬 HTTP 검증 완료: 앱·캐시 ${list.length}개 응답, 원본 링크, 비공개 경로 차단, 쓰기 요청 차단`);
