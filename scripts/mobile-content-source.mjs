import{readFile,writeFile,readdir}from'node:fs/promises';
import{createHash}from'node:crypto';
import{QUESTIONS as sharedQuestions}from'../src/data.js';
import{notes}from'./solution-source.mjs';
import{verifiedReviews}from'../src/law-atlas.js';
import{digest,gradingDigest,applyContentPatches}from'./content-lib.mjs';
import{approvedImages}from'./assets.mjs';
import {addTechnicalPractice} from './mobile-technical.mjs';
import {addDrivingBank} from './mobile-driving.mjs';
const root=new URL('../',import.meta.url);
const read=async file=>JSON.parse(await readFile(new URL(file,root),'utf8'));

export function approvedMobileAdditions(document){
 if(document.schemaVersion!==1||!Array.isArray(document.questions))throw Error('앱 신규 문항 형식 오류');
 for(const q of document.questions){
  if(!['official','sample'].includes(q.kind)||q.publishReady!==true)throw Error('앱 검토 대기 문항 수록 금지: '+q.id);
  if(q.kind==='official'&&(!/^[a-f0-9]{64}$/.test(q.sourceSha256||'')||!/^[a-f0-9]{64}$/.test(q.answerSha256||'')||q.verification?.officialAnswersVerified!==true||q.verification?.transcriptionSelfChecked!==true))throw Error('신규 앱 공식 문항 원문/최종키 검토 필요: '+q.id);
 }
 return structuredClone(document.questions);
}

// A shared paper may have gaps in the middle. Restore only reviewed numbers in
// the app, keeping paper-wide hashes and the published list consistent.
export function supplementNinePapers(records, document) {
 const groups = new Map();
 for (const q of approvedMobileAdditions(document)) {
  const key = q.examId + '/' + q.subjectId;
  if (!groups.has(key)) groups.set(key, []);
  groups.get(key).push(q);
 }
 for (const extra of groups.values()) {
  const first = extra[0];
  if (extra.some(q => q.kind !== 'official' || q.examId !== q.examType + '-9-' + q.year ||
      q.id !== ['official',q.year,q.examType,q.subjectId,String(q.number).padStart(2,'0')].join('-') ||
      !q.explanation?.trim() || q.choiceNotes?.length !== 4 || !q.choiceNotes.every(t => t.trim()) ||
      !q.references?.length)) throw Error('9급 보충 문항 검토 정보 오류: ' + first.id);
  const matches = q => q.examId === first.examId && q.subjectId === first.subjectId;
  const prior = records.filter(matches);
  const start = records.findIndex(matches);
  const rows = [...prior, ...extra].sort((a,b) => a.number - b.number);
  const numbers = rows.map(q => q.number);
  if (!prior.length || !/^(national|local)-9-\d{4}$/.test(first.examId) ||
      rows.some(q => ['booklet','examDate','sourceUrl','answerSourceUrl'].some(k => q[k] !== first[k])) ||
      !records.slice(start, start + prior.length).every(matches) ||
      prior.some(q => q.verification?.paperReviewStatus !== 'partial-review-pending') ||
      new Set(numbers).size !== numbers.length ||
      numbers.some(n => !Number.isInteger(n) || n < 1 || n > 20)) {
   throw Error('9급 보충 대상 시험지 또는 원번호 오류: ' + first.id);
  }
  for (const q of rows) {
   for (const field of ['sourceSha256','answerSha256']) {
    if (q[field] && q[field] !== first[field]) throw Error('9급 보충 원본 해시 불일치: ' + q.id);
    q[field] = first[field];
   }
   q.verification = {...q.verification, publishedOriginalNumbers:numbers,
    paperReviewStatus:numbers.length === 20 ? 'complete-self-reviewed' : 'partial-review-pending'};
  }
  records.splice(start, prior.length, ...rows);
 }
}

// Keep the original reviewed corpus immutable. A final key permits grading
// independently of the editorial review of its explanation.
function insertReviewedKeys(records, document) {
 const added=approvedMobileAdditions(document);
 const papers=new Set();
 for(const q of added){
  const matches=r=>r.examId===q.examId && r.subjectId===q.subjectId;
  const first=records.find(matches);
  if(!first || !first.verification?.paperReviewStatus?.includes('partial') ||
     ['booklet','year','examDate','examType','answerPublished','sourceUrl','answerSourceUrl'].some(k=>first[k]!==q[k]) ||
     !Number.isInteger(q.number) || q.number<1 || q.number>(q.examType==='national7'?25:20) ||
     q.id!==[...first.id.split('-').slice(0,-1),String(q.number).padStart(2,'0')].join('-') ||
     records.some(r=>matches(r)&&r.number===q.number) ||
     q.verification.explanation!==(q.voided?'unscored':'pending') ||
     !q.verification.reviewFile || !q.explanation || q.choiceNotes.length || q.options.length!==4)
    throw Error('공식 보충 문항 불일치: '+q.id);
  for(const k of ['sourceSha256','answerSha256']){
   if(first[k] && first[k]!==q[k])throw Error('보충 문항 해시 불일치: '+q.id);
   if(!first[k]){q.verification[k]=q[k];delete q[k];}
  }
  for(const k of ['examName','profileId','programId','source','license','licenseUrl'])
    if(first[k]!=null)q[k]=first[k];
  const next=records.findIndex(r=>matches(r)&&r.number>q.number);
  records.splice(next<0?records.findLastIndex(matches)+1:next,0,q);
  papers.add(first);
 }
 return papers;
}

// Authoring sources are read directly. No web manifest, public content chunks,
// web generator, web server, D1 or deployment is needed to build an app bank.
export async function mobileContentSource({check=false}={}){
 const {curriculum,examRules}=await read('mobile/content/catalog.json');
 const previous=await read('mobile/content/ledger.json');
 const history=await read('mobile/content/history.json');
 const appRealtor=await read('mobile/content/realtor-bank.json');
 const baseline=applyContentPatches(sharedQuestions.map(q=>({...structuredClone(q),choiceNotes:structuredClone(notes[q.id]||[]),review:structuredClone(verifiedReviews[q.id]||q.review||null)})),(await read('data/content/patches.json')).patches);
 supplementNinePapers(baseline, await read('mobile/content/nine-supplements.json'));
 const additions=approvedMobileAdditions(await read('mobile/content/questions.json'));
 additions.push(...approvedMobileAdditions(await read('mobile/content/nine-2026.json')));
 const archives='mobile/content/nine-history/';
 for(const file of (await readdir(new URL(archives,root))).sort()){
  if(!file.endsWith('.json'))continue;
  const records=approvedMobileAdditions(await read(archives+file));
  for(const q of records){
   if(q.kind!=='official'||q.year<2020||q.year>2025||file!==[q.examType,q.year,q.subjectId].join('-')+'.json')
    throw Error('9급 과거 시험지와 문항 정보 불일치: '+q.id);
  }
  additions.push(...records);
 }
 additions.push(...approvedMobileAdditions({schemaVersion:1,questions:await addDrivingBank(curriculum,examRules)}));
 additions.push(...approvedMobileAdditions({schemaVersion:1,questions:await addTechnicalPractice(curriculum,examRules)}));
 let records=applyContentPatches([...baseline.filter(q=>q.programId!=='realtor'),...appRealtor.map(q=>({...structuredClone(q),review:q.review||null})),...structuredClone(additions)],(await read('mobile/content/patches.json')).patches);
 const restored=insertReviewedKeys(records,await read("mobile/content/keyed-only.json"));
 const units=new Map(curriculum.units.flatMap(u=>[u.label,...u.sourceLabels].map(label=>[u.subjectId+'\0'+label,u])));
 const unitIds=new Map(curriculum.units.map(u=>[u.id,u]));
 const subjects=new Set(curriculum.subjects.map(s=>s.id)),ids=new Set(),ledger={schemaVersion:1,channel:'mobile',questions:{}},changes=[];
 if(subjects.size!==curriculum.subjects.length||unitIds.size!==curriculum.units.length)throw Error('앱 과목/단원 ID 중복');
 for(const q of records){
  const profile=examRules.profiles[q.profileId||'civil-choice'];
  if(ids.has(q.id)||!subjects.has(q.subjectId)||!profile||q.options.length!==profile.optionCount||!q.options.every(o=>typeof o==='string'&&o.trim())||(!q.voided&&(!Number.isInteger(q.answer)||q.answer<0||q.answer>=profile.optionCount)))throw Error('앱 문항/정답/과목 검증 실패: '+q.id);
  ids.add(q.id);const sourceHash=digest(q),unit=q.unitId?unitIds.get(q.unitId):units.get(q.subjectId+'\0'+q.unit);
  if(!unit||unit.subjectId!==q.subjectId)throw Error('앱에 등록되지 않은 단원: '+q.id+' '+q.unit);
  q.unitId=unit.id;q.unit=unit.label;
  const contentHash=digest(q),gradingHash=gradingDigest(q),old=previous.questions[q.id],changed=old&&old.contentHash!==contentHash,gradingChanged=old&&old.gradingHash!==gradingHash;
  q.contentRevision=old?old.contentRevision+Number(changed):1;q.gradingRevision=old?old.gradingRevision+Number(gradingChanged):1;
  ledger.questions[q.id]={sourceHash,contentHash,gradingHash,contentRevision:q.contentRevision,gradingRevision:q.gradingRevision};
  if(!old||changed)changes.push({id:q.id,type:old?'changed':'added',gradingChanged:!!gradingChanged,revision:q.contentRevision});
 }
 for(const id of Object.keys(previous.questions))if(!ids.has(id))throw Error('기존 앱 문항 ID 삭제 금지: '+id);
 const images=await approvedImages(),byPath=new Map(images.map(a=>[a.path,{...a,inputRoot:'public/'}]));
 const appAssets=await read('mobile/content/realtor-assets.json');
 for(const a of [...appAssets.images,...(await read('mobile/content/assets.json')).images]){
  const prior=byPath.get(a.path);if(prior){if(prior.sha256!==a.sha256||prior.bytes!==a.bytes)throw Error('앱/기준 이미지 경로 충돌: '+a.path);continue;}
  if(!/^images\/(?:[a-z0-9_-]+\/)*[a-z0-9_-]+\.webp$/.test(a.path)||!a.reviewedAt||!a.sourceSha256)throw Error('미검토 앱 이미지');
  const bytes=await readFile(new URL('mobile/content/'+a.path,root));
  if(bytes.length!==a.bytes||bytes.toString('ascii',0,4)!=='RIFF'||bytes.toString('ascii',8,12)!=='WEBP')throw Error('앱 이미지 크기/형식 오류');
  // Compare the binary digest, not a text encoding of the image.
  if(createHash('sha256').update(bytes).digest('hex')!==a.sha256)throw Error('앱 이미지 해시 오류');
  byPath.set(a.path,{...a,inputRoot:'mobile/content/'});
 }
 const used=new Set();for(const q of records)for(const m of q.media||[]){if(!byPath.has(m.path))throw Error('앱 이미지 누락: '+q.id+' '+m.path);used.add(m.path);}
 const selectedImages=[...byPath.values()].filter(a=>used.has(a.path));
 const version='mobile-'+digest([curriculum,examRules,Object.entries(ledger.questions).map(([id,q])=>[id,q.contentHash]),selectedImages.map(a=>a.sha256)]).slice(0,20);ledger.version=version;
 if(previous.version!==version)history.releases.push({version,previousVersion:previous.version,channel:'mobile',total:records.length,added:changes.filter(q=>q.type==='added').length,changed:changes.filter(q=>q.type==='changed').length,gradingChanged:changes.filter(q=>q.gradingChanged).length,changes});
 const outputs=[['mobile/content/ledger.json',JSON.stringify(ledger,null,2)+'\n'],['mobile/content/history.json',JSON.stringify(history,null,2)+'\n']];
 for(const [file,value]of outputs){if(check){if(await readFile(new URL(file,root),'utf8')!==value)throw Error('앱 원장 재생성 필요: '+file);}else await writeFile(new URL(file,root),value);}
 records=records.map(q=>q.kind==='official'?{...q,questionPdf:q.sourceUrl,answerPdf:q.answerSourceUrl}:q);
 // The authoring snapshots still describe the narrower, fully explained set.
 for(const first of restored){
  const rows=records.filter(r=>r.examId===first.examId&&r.subjectId===first.subjectId);
  const numbers=rows.map(r=>r.number);
  if(rows.length!==(first.examType==='national7'?25:20)||numbers.some((n,i)=>n!==i+1))throw Error('보충 원번호 누락: '+first.id);
  for(const q of rows) q.keysComplete=true;
 }
 return {version,records,curriculum,examRules,images:selectedImages};
}
