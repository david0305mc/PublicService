import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {QUESTIONS} from '../src/data.js';
import {supplementNinePapers} from '../scripts/mobile-content-source.mjs';

const read = async file => JSON.parse(await readFile(new URL('../' + file, import.meta.url), 'utf8'));
const document = await read('mobile/content/nine-supplements.json');
const review = await read('data/expansion/forest-national-2024-review.json');
const original = QUESTIONS.filter(q => q.examId === 'national-9-2024' && q.subjectId === 'forest');

test('2024 조림 보충분은 원문과 키를 유지하고 앱에서만 보류 번호를 채운다', () => {
  const rows = structuredClone(original);
  supplementNinePapers(rows, document);
  assert.deepEqual(original.map(q => q.number), review.publishedQuestionNumbers);
  assert.deepEqual(rows.map(q => q.number), review.questions.map(q => q.number).filter(n => n !== 11));
  for (const q of rows) {
    const source = review.questions[q.number - 1];
    assert.equal(q.answer + 1, source.answer);
    assert.equal(q.sourceSha256, review.sourceSha256);
    assert.equal(q.answerSha256, review.answerSha256);
    if (review.publishedQuestionNumbers.includes(q.number)) continue;
    assert.equal(q.companionPdfSha256, review.companionPdfSha256);
    assert.equal(q.prompt, source.prompt);
    assert.deepEqual(q.options, source.options);
    assert.deepEqual(q.content.prompt.map(line => line.map(t => t.text).join('')), q.prompt.split('\n'));
    assert.deepEqual(q.content.options.map(lines => lines[0][0].text), q.options);
    assert.equal(q.verification.expertReviewed, false);
    assert.equal(q.verification.currentStandardReviewed, false);
    assert.doesNotMatch(q.explanation + q.choiceNotes.join(''), /보류|미확보/);
  }
});

test('9급 보충은 원번호 중복, 다른 책형·원본, 미검토 해설을 거부한다', () => {
  for (const change of [{number:1,id:original[0].id}, {booklet:'B'}, {sourceSha256:'f'.repeat(64)},
    {publishReady:false}, {choiceNotes:[]}, {references:[]}, {kind:'sample'}]) {
    const doc = structuredClone(document);
    Object.assign(doc.questions[0], change);
    assert.throws(() => supplementNinePapers(structuredClone(original), doc));
  }
});
