import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile, readdir} from 'node:fs/promises';
import {BODY_FIELDS, MAX_PACK_BYTES, PAPER_FIELDS, ROW_FIELDS, joinBank, packPath, runtimeQuestion,
  splitBank, splitFiles, verifySplit} from '../scripts/mobile-bank-split.mjs';

const question = (id, extra = {}) => ({
  id, kind: 'official', subjectId: 'korean', examId: 'national-9-2026', examType: 'national', examName: '국가직 9급',
  booklet: '가', year: 2026, number: 1, unit: '문법', answer: 0, gradingRevision: 1, contentRevision: 1,
  prompt: '지문 ' + id, options: ['가', '나'], bodyHtml: '<p>' + id + '</p>', optionsHtml: ['가', '나'],
  solutionHtml: '', explanation: '해설', choiceNotes: [], review: null, answerLabelsOnly: false,
  original: {format: 'pdf'}, ...extra,
});
const bank = questions => ({
  schemaVersion: 1, contentVersion: 'mobile-test', subjects: [{id: 'korean', name: '국어'}],
  programs: [], examRules: {}, tracks: [], questions,
});
const local = {examId: 'local-9-2026', examType: 'local', examName: '지방직 9급'};
const parts = questions => {
  const source = bank(questions), {index, packs} = splitBank(source);
  return {source, index, packs};
};

test('interleaved papers keep their identity and the original question order', () => {
  const {source, index, packs} = parts([question('a'), question('b', local), question('c', {number: 2}), question('d', {...local, number: 2})]);
  verifySplit(source, index, packs);
  assert.equal(index.papers.length, 2);
  assert.deepEqual(index.order, [[0, 1], [1, 1], [0, 1], [1, 1]]);
  assert.deepEqual(joinBank(index, packs).map(q => q.id), ['a', 'b', 'c', 'd']);
  assert.deepEqual([...packs.keys()], ['packs/local/korean.json', 'packs/national/korean.json']);
});

test('grading revisions, multiple keys, voided items, samples and review badges survive', () => {
  const pending = 'partial-review-pending';
  const {source, index, packs} = parts([
    question('changed', {gradingRevision: 3, contentRevision: 5, acceptedAnswers: [0, 1], points: 2}),
    question('voided', {answer: null, voided: true}),
    question('structured', {content: {blocks: []}, answerLabelsOnly: true}),
    question('subject', {verification: {subjectReviewStatus: pending, paperReviewStatus: pending}}),
    question('paper', {verification: {paperReviewStatus: pending}}),
    question('done', {verification: {subjectReviewStatus: 'complete-self-reviewed', paperReviewStatus: pending}}),
    question('sample', {kind: 'sample', examId: undefined, examType: undefined, examName: undefined, booklet: undefined, year: null}),
  ]);
  verifySplit(source, index, packs);
  const rows = Object.fromEntries(joinBank(index, packs).map(q => [q.id, q]));
  assert.equal(rows.changed.gradingRevision, 3);
  assert.deepEqual(rows.changed.acceptedAnswers, [0, 1]);
  assert.equal(rows.voided.voided, true);
  assert.equal(rows.voided.answer, undefined);
  assert.equal(rows.structured.structured, true);
  assert.deepEqual(['subject', 'paper', 'done'].map(id => rows[id].partialReview), ['subject', 'paper', null]);
  assert.ok(packs.has('packs/sample/korean.json'));
});

test('flags shared by a whole paper are stored once and mixed papers keep theirs per question', () => {
  const pending = {verification: {subjectReviewStatus: 'partial-review-pending'}};
  const flags = {answerLabelsOnly: true, content: {blocks: []}, ...pending};
  const {source, index, packs} = parts([question('a', flags), question('b', flags),
    question('c', {...local, ...flags}), question('d', local)]);
  verifySplit(source, index, packs);
  const [same, mixed] = index.papers;
  assert.deepEqual([same.answerLabelsOnly, same.structured, same.partialReview], [true, true, 'subject']);
  assert.ok(same.questions.every(q => !('answerLabelsOnly' in q || 'structured' in q || 'partialReview' in q)));
  assert.ok(!('answerLabelsOnly' in mixed || 'structured' in mixed || 'partialReview' in mixed));
  const rows = joinBank(index, packs);
  assert.deepEqual(rows.map(q => q.answerLabelsOnly), [true, true, true, false]);
  assert.deepEqual(rows.map(q => q.partialReview), ['subject', 'subject', 'subject', null]);
});

test('previews are cut by character and bodies stay out of the index', () => {
  const {index} = parts([question('a', {prompt: '😀'.repeat(100)})]);
  assert.equal(index.papers[0].questions[0].preview, '😀'.repeat(80));
  assert.doesNotMatch(JSON.stringify(index), /<p>|해설|"original"/);
});

test('invalid source questions are rejected', () => {
  assert.throws(() => splitBank(bank([question('a'), question('a')])), /중복/);
  assert.throws(() => splitBank(bank([question('a'), question('b', {sourceUrl: 'https://example.test'})])), /공통 정보/);
  for (const change of [{examType: '../x'}, {examType: undefined}, {subjectId: 'a/b'}]) {
    assert.throws(() => packPath(question('a', change)), /파일 이름/);
  }
  assert.throws(() => splitFiles(bank([question('a', {explanation: 'x'.repeat(MAX_PACK_BYTES)})])), /크기 초과/);
});

test('damaged split files are detected', () => {
  const damage = change => {
    const value = parts([question('a'), question('b', {number: 2}), question('c', local)]);
    const pack = value.packs.get('packs/national/korean.json');
    change({...value, pack, rows: value.index.papers[0].questions});
    return () => verifySplit(value.source, value.index, value.packs);
  };
  assert.throws(damage(({pack}) => { delete pack.questions.a; }), /본문 누락/);
  assert.throws(damage(({pack}) => { pack.questions.extra = {}; }), /목록에 없는 본문/);
  assert.throws(damage(({pack}) => { pack.contentVersion = 'old'; }), /버전 불일치/);
  assert.throws(damage(({pack}) => { pack.questions.a.bodyHtml = 'changed'; }), /내용 불일치: a/);
  assert.throws(damage(({rows}) => { rows[0].answer = 1; }), /내용 불일치: a/);
  assert.throws(damage(({rows}) => { rows[0].gradingRevision = 2; }), /내용 불일치: a/);
  assert.throws(damage(({rows}) => { rows.reverse(); }), /순서 불일치/);
  assert.throws(damage(({index}) => { index.order.pop(); }), /순서 정보 불일치/);
  assert.throws(damage(({index}) => { index.subjects = []; }), /과목\/시험 정보/);
});

test('every question field the Flutter app reads is carried by the split files', async () => {
  const directory = new URL('../mobile/lib/', import.meta.url), used = new Set();
  let checked = false;
  for (const file of (await readdir(directory)).filter(f => f.endsWith('.dart'))) {
    const code = await readFile(new URL(file, directory), 'utf8');
    for (const [, field] of code.matchAll(/\b(?:data\[|_text\()'(\w+)'[\])]/g)) used.add(field);
    // The app must drop exactly the fields that a pack can restore.
    const dropped = code.match(/_textFields = \[([^\]]+)\]/);
    if (dropped) {
      assert.deepEqual([...dropped[1].matchAll(/'(\w+)'/g)].map(m => m[1]).sort(), [...BODY_FIELDS].sort());
      checked = true;
    }
  }
  assert.ok(checked && used.has('bodyHtml') && used.has('examType'));
  const carried = new Set([...PAPER_FIELDS, ...ROW_FIELDS, ...BODY_FIELDS, ...Object.keys(runtimeQuestion(question('a')))]);
  assert.deepEqual([...used].filter(field => !carried.has(field)), []);
});
