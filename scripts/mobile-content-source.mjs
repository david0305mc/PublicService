import{readFile,writeFile,readdir}from'node:fs/promises';
import{createHash}from'node:crypto';
import{QUESTIONS as sharedQuestions}from'../src/data.js';
import{notes}from'./solution-source.mjs';
import{verifiedReviews}from'../src/law-atlas.js';
import{digest,gradingDigest,applyContentPatches}from'./content-lib.mjs';
import{approvedImages}from'./assets.mjs';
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

// Authoring sources are read directly. No web manifest, public content chunks,
// web generator, web server, D1 or deployment is needed to build an app bank.
export async function mobileContentSource({check=false}={}){
 const {curriculum,examRules}=await read('mobile/content/catalog.json');
 const previous=await read('mobile/content/ledger.json');
 const history=await read('mobile/content/history.json');
 const appRealtor=await read('mobile/content/realtor-bank.json');
 const baseline=applyContentPatches(sharedQuestions.map(q=>({...structuredClone(q),choiceNotes:structuredClone(notes[q.id]||[]),review:structuredClone(verifiedReviews[q.id]||q.review||null)})),(await read('data/content/patches.json')).patches);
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
 let records=applyContentPatches([...baseline.filter(q=>q.programId!=='realtor'),...appRealtor.map(q=>({...structuredClone(q),review:q.review||null})),...structuredClone(additions)],(await read('mobile/content/patches.json')).patches);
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
 return {version,records,curriculum,examRules,images:selectedImages};
}
