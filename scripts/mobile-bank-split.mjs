import {createHash} from 'node:crypto';
import {isDeepStrictEqual} from 'node:util';

// Splits the generated Flutter bank into one always-loaded index and one body
// file per exam/subject. Design: mobile/BANK_SPLIT_DESIGN.md

export const SPLIT_SCHEMA = 2;
export const PREVIEW_LENGTH = 80;
export const MAX_INDEX_BYTES = 10 * 1024 * 1024;
export const MAX_PACK_BYTES = 3 * 1024 * 1024;

// Identical for every question of one paper, so the index stores them once.
export const PAPER_FIELDS = ['examId', 'subjectId', 'booklet', 'examType', 'examName', 'programId',
  'profileId', 'year', 'kind', 'source', 'sourceUrl', 'answerSourceUrl', 'examDate',
  'answerPublished', 'license', 'licenseUrl', 'sourceSha256', 'answerSha256'];
export const ROW_FIELDS = ['id', 'number', 'subjectNumber', 'unit', 'gradingRevision',
  'contentRevision', 'answer', 'acceptedAnswers', 'voided', 'statusFlags', 'points', 'answerLabelsOnly'];
export const BODY_FIELDS = ['bodyHtml', 'optionsHtml', 'solutionHtml', 'explanation',
  'choiceNotes', 'review', 'prompt', 'text', 'circuit'];
const DEFAULTS = {gradingRevision: 1, contentRevision: 1, answerLabelsOnly: false};
// Flags that most papers set on every question; readers spread paper over row.
const HOISTED_FIELDS = ['answerLabelsOnly', 'structured', 'partialReview'];
const PENDING = 'partial-review-pending';

// A null and a missing field mean the same thing to the app.
const pick = (value, fields) => Object.fromEntries(
  fields.filter(f => value[f] !== undefined && value[f] !== null).map(f => [f, value[f]]));
const paperKey = q => JSON.stringify([q.examId ?? null, q.subjectId, q.booklet ?? null]);
const preview = prompt => [...prompt].slice(0, PREVIEW_LENGTH).join('');
const sha256 = value => createHash('sha256').update(value).digest('hex');

// Library badges accept either review status; timed mocks read the subject's.
function partialReview(q) {
  if (q.keysComplete) return undefined;
  const subject = q.verification?.subjectReviewStatus;
  if (subject === PENDING) return 'subject';
  return (subject ?? null) === null && q.verification?.paperReviewStatus === PENDING ? 'paper' : undefined;
}

export function packPath(q) {
  const exam = q.examType ?? (q.kind === 'sample' ? 'sample' : null);
  if (![exam, q.subjectId].every(part => /^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(part ?? ''))) {
    throw Error('본문 파일 이름으로 쓸 수 없는 시험/과목: ' + q.id);
  }
  return `packs/${exam}/${q.subjectId}.json`;
}

/** Everything the app reads from one question, taken from the unsplit bank. */
export function runtimeQuestion(q) {
  return {
    ...DEFAULTS,
    ...pick(q, [...PAPER_FIELDS, ...ROW_FIELDS, ...BODY_FIELDS]),
    preview: preview(q.prompt),
    structured: Boolean(q.content),
    partialReview: partialReview(q) ?? null,
  };
}

export function splitBank(bank) {
  const {questions, ...catalog} = bank;
  const papers = [], positions = new Map(), order = [], packs = new Map(), ids = new Set();
  for (const q of questions) {
    if (ids.has(q.id)) throw Error('문항 ID 중복: ' + q.id);
    ids.add(q.id);
    const shared = pick(q, PAPER_FIELDS), key = paperKey(q);
    if (!positions.has(key)) {
      positions.set(key, papers.length);
      papers.push({...shared, questions: []});
    }
    const position = positions.get(key), paper = papers[position];
    if (!isDeepStrictEqual(pick(paper, PAPER_FIELDS), shared)) {
      throw Error('같은 시험지의 공통 정보가 다릅니다: ' + q.id);
    }
    const row = pick(q, ROW_FIELDS);
    for (const [field, value] of Object.entries(DEFAULTS)) if (row[field] === value) delete row[field];
    if (q.content) row.structured = true;
    const pending = partialReview(q);
    if (pending) row.partialReview = pending;
    row.preview = preview(q.prompt);
    paper.questions.push(row);
    // Runs of [paper, count] keep the original order when papers interleave.
    if (order.at(-1)?.[0] === position) order.at(-1)[1]++;
    else order.push([position, 1]);

    const path = packPath(q);
    if (!packs.has(path)) packs.set(path, {schemaVersion: SPLIT_SCHEMA, contentVersion: bank.contentVersion, questions: {}});
    packs.get(path).questions[q.id] = pick(q, BODY_FIELDS);
  }
  for (const paper of papers) for (const field of HOISTED_FIELDS) {
    const value = paper.questions[0][field];
    if (value === undefined || paper.questions.some(row => row[field] !== value)) continue;
    paper[field] = value;
    for (const row of paper.questions) delete row[field];
  }
  return {
    index: {...catalog, schemaVersion: SPLIT_SCHEMA, order, papers},
    packs: new Map([...packs].sort(([a], [b]) => a < b ? -1 : 1)),
  };
}

/** Rebuilds the questions exactly as an app reading the split files would. */
export function joinBank(index, packs) {
  const used = index.papers.map(() => 0), seen = new Set(), questions = [];
  for (const [path, pack] of packs) {
    if (pack.schemaVersion !== index.schemaVersion || pack.contentVersion !== index.contentVersion) {
      throw Error('목록과 본문 버전 불일치: ' + path);
    }
  }
  for (const [position, count] of index.order) {
    const {questions: rows, ...shared} = index.papers[position];
    for (const row of rows.slice(used[position], used[position] += count)) {
      const q = {...DEFAULTS, structured: false, partialReview: null, ...shared, ...row};
      const path = packPath(q), body = packs.get(path)?.questions;
      if (!body || !Object.hasOwn(body, q.id)) throw Error('본문 누락: ' + q.id);
      if (seen.has(q.id)) throw Error('목록 문항 중복: ' + q.id);
      seen.add(q.id);
      questions.push({...q, ...body[q.id]});
    }
  }
  if (index.papers.some((paper, i) => used[i] !== paper.questions.length)) throw Error('목록 순서 정보 불일치');
  const bodies = [...packs.values()].reduce((sum, pack) => sum + Object.keys(pack.questions).length, 0);
  if (bodies !== questions.length) throw Error('목록에 없는 본문이 있습니다');
  return questions;
}

export function verifySplit(bank, index, packs) {
  const {questions, schemaVersion, ...catalog} = bank;
  const {order, papers, schemaVersion: splitVersion, ...splitCatalog} = index;
  if (splitVersion !== SPLIT_SCHEMA || !isDeepStrictEqual(catalog, splitCatalog)) throw Error('목록의 과목/시험 정보 불일치');
  const joined = joinBank(index, packs);
  if (joined.length !== questions.length) throw Error('분리 전후 문항 수 불일치');
  questions.forEach((q, i) => {
    if (joined[i].id !== q.id) throw Error(`분리 전후 문항 순서 불일치: ${q.id}`);
    if (!isDeepStrictEqual(joined[i], runtimeQuestion(q))) throw Error('분리 전후 내용 불일치: ' + q.id);
  });
}

/** Serialized index/packs, verified by parsing the exact bytes to be written. */
export function splitFiles(bank) {
  const {index, packs} = splitBank(bank);
  const files = [['index.json', index], ...packs].map(([path, value]) => {
    const text = JSON.stringify(value) + '\n', bytes = Buffer.byteLength(text);
    const limit = path === 'index.json' ? MAX_INDEX_BYTES : MAX_PACK_BYTES;
    if (bytes > limit) throw Error(`분리 파일 크기 초과: ${path} ${bytes}B > ${limit}B`);
    const count = path === 'index.json' ? bank.questions.length : Object.keys(value.questions).length;
    return {path, text, entry: {path, bytes, sha256: sha256(text), questions: count}};
  });
  const [first, ...rest] = files;
  verifySplit(bank, JSON.parse(first.text), new Map(rest.map(f => [f.path, JSON.parse(f.text)])));
  return files;
}
