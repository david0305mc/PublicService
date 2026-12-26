import{readFile,writeFile,mkdir,readdir,rename}from'node:fs/promises';
import{QUESTIONS}from'../src/data.js';
import{notes}from'./solution-source.mjs';
import{verifiedReviews}from'../src/law-atlas.js';
import{vocabulary}from'../src/reference.js';
import{curriculumSource,curriculumModule}from'./content-data.mjs';
import{digest,applyContentPatches,gradingDigest}from'./content-lib.mjs';
const root=new URL('../',import.meta.url);const check=process.argv.includes('--check');
const read=async(path,fallback)=>{try{return JSON.parse(await readFile(new URL(path,root),'utf8'));}catch(e){if(e.code==='ENOENT')return fallback;throw e;}};
const {catalog,rules}=await curriculumSource();
const previous=await read('data/content/ledger.json',{schemaVersion:1,version:null,questions:{}});
const history=await read('data/content/history.json',{schemaVersion:1,releases:[]});
const patches=await read('data/content/patches.json',{schemaVersion:1,patches:[]});
const unitMap=new Map(catalog.units.flatMap(u=>[u.label,...u.sourceLabels].map(label=>[u.subjectId+'\0'+label,u])));
const unitById=new Map(catalog.units.map(u=>[u.id,u]));const subjects=new Set(catalog.subjects.map(s=>s.id));
if(subjects.size!==catalog.subjects.length||new Set(catalog.tracks.map(t=>t.id)).size!==catalog.tracks.length||unitById.size!==catalog.units.length||catalog.tracks.some(t=>t.subjectIds.some(s=>!subjects.has(s))))throw Error('과목·직렬·단원 ID 중복 또는 참조 누락');
if(!rules.studyYears.every(Number.isInteger)||!rules.studyYears.includes(rules.defaultStudyYear)||!rules.mockTrackIds.every(id=>catalog.tracks.some(t=>t.id===id))||!rules.mockPaperRules.every(r=>rules.allowedMockMinutes.includes(r.minutes)))throw Error('시험 규칙 데이터 검증 실패');
let records=QUESTIONS.map(q=>({...structuredClone(q),choiceNotes:structuredClone(notes[q.id]||[]),review:structuredClone(verifiedReviews[q.id]||q.review||null)}));
const sourceHashes=Object.fromEntries(records.map(q=>[q.id,digest(q)]));records=applyContentPatches(records,patches.patches);
const ids=new Set();const ledger={schemaVersion:1,questions:{}};const changes=[];
for(const q of records){
  if(ids.has(q.id)||!subjects.has(q.subjectId)||q.options.length!==(rules.profiles[q.profileId||'civil-choice']?.optionCount||4))throw Error('문항 ID·과목·보기 검증 실패: '+q.id);ids.add(q.id);
  const unit=q.unitId?unitById.get(q.unitId):unitMap.get(q.subjectId+'\0'+q.unit);
  if(!unit||unit.subjectId!==q.subjectId)throw Error('등록되지 않은 단원: '+q.id+' '+q.unit);
  q.unitId=unit.id;q.unit=unit.label;
  const contentHash=digest(q),gradingHash=gradingDigest(q),old=previous.questions[q.id];
  const changed=old&&old.contentHash!==contentHash;const gradingChanged=old&&old.gradingHash!==gradingHash;
  q.contentRevision=old?(old.contentRevision+(changed?1:0)):1;q.gradingRevision=old?(old.gradingRevision+(gradingChanged?1:0)):1;
  ledger.questions[q.id]={sourceHash:sourceHashes[q.id],contentHash,gradingHash,contentRevision:q.contentRevision,gradingRevision:q.gradingRevision};
  if(!old||changed)changes.push({id:q.id,type:old?'changed':'added',gradingChanged:!!gradingChanged,revision:q.contentRevision});
}
for(const id of Object.keys(previous.questions))if(!ids.has(id))throw Error('기존 문항 ID 삭제 금지: '+id+' (별도 기록 호환 마이그레이션 필요)');
const groups=new Map();for(const q of records){const key=q.subjectId+'/'+(q.year||'samples');if(!groups.has(key))groups.set(key,[]);groups.get(key).push(q);}
const outputs=new Map(),chunks=[];const chunkOf=new Map();
for(const [key,rows]of [...groups].sort(([a],[b])=>a.localeCompare(b))){
 const transport=rows.map(q=>q.kind==='official'?{...q,questionPdf:q.sourceUrl,answerPdf:q.answerSourceUrl}:q);
 const data=JSON.stringify(transport),sha256=digest(data),path='content/'+key+'/'+sha256.slice(0,16)+'.json';
 chunks.push({key,path:'/'+path,sha256,bytes:Buffer.byteLength(data),count:rows.length,subjectId:rows[0].subjectId,year:rows[0].year});
 for(const q of rows)chunkOf.set(q.id,key);outputs.set('public/'+path,data);
}
const version=digest([catalog,rules,chunks.map(c=>c.sha256)]).slice(0,20);ledger.version=version;
if(previous.version!==version){history.releases.push({version,previousVersion:previous.version,baseline:!previous.version,total:records.length,added:changes.filter(c=>c.type==='added').length,changed:changes.filter(c=>c.type==='changed').length,gradingChanged:changes.filter(c=>c.gradingChanged).length,changes:previous.version?changes:[]});}
const assets=await read('data/assets.json');const assetByPath=new Map(assets.images.map(a=>[a.path,a]));
const metadata=records.map(q=>{
 const row={id:q.id,subjectId:q.subjectId,unitId:q.unitId,unit:q.unit,kind:q.kind,year:q.year,number:q.number,examType:q.examType,examName:q.examName,examId:q.examId,examDate:q.examDate,booklet:q.booklet,prompt:q.prompt.slice(0,90),answer:q.answer,chunk:chunkOf.get(q.id),contentRevision:q.contentRevision,gradingRevision:q.gradingRevision};
 for(const k of ['acceptedAnswers','voided','originalAnswer','programId','profileId','points','round','level','subjectNumber'])if(q[k]!==undefined)row[k]=q[k];
 const words=vocabulary(q);if(words.length)row.vocabulary=words;
 return row;
});
const coverage=catalog.subjects.map(s=>{
 const rows=records.filter(q=>q.subjectId===s.id&&q.kind==='official');const images=new Set(rows.flatMap(q=>(q.media||[]).map(m=>m.path)));
 return {subjectId:s.id,official:rows.length,samples:records.filter(q=>q.subjectId===s.id&&q.kind==='sample').length,years:[...new Set(rows.map(q=>q.year))].sort((a,b)=>b-a),papers:new Set(rows.map(q=>q.examId)).size,choiceNotes:rows.filter(q=>q.choiceNotes.length===q.options.length).length,detailed:rows.filter(q=>q.solution?.reviewStatus==='self-checked').length,expertReviewed:rows.filter(q=>q.verification?.expertReviewed===true).length,legalReviewRecorded:rows.filter(q=>q.review).length,currentStandardReviewed:rows.filter(q=>q.verification?.currentStandardReviewed===true).length,images:images.size,imageBytes:[...images].reduce((sum,p)=>sum+(assetByPath.get(p)?.bytes||0),0),missingImages:[...images].filter(p=>!assetByPath.has(p)).length};
});
const programCoverage=rules.programs.map(p=>{const rows=records.filter(q=>(q.programId||'civil-service')===p.id);return {id:p.id,name:p.name,status:p.status,official:rows.filter(q=>q.kind==='official').length,samples:rows.filter(q=>q.kind==='sample').length,subjects:new Set(rows.map(q=>q.subjectId)).size,papers:new Set(rows.filter(q=>q.examId).map(q=>q.examId)).size};});
const manifest={schemaVersion:1,version,programCoverage,chunks,questions:metadata,coverage,official:records.filter(q=>q.kind==='official').length,samples:records.filter(q=>q.kind==='sample').length,images:assets.images.length,imageBytes:assets.images.reduce((n,a)=>n+a.bytes,0),dataBytes:chunks.reduce((n,c)=>n+c.bytes,0),history};
outputs.set('data/content/ledger.json',JSON.stringify(ledger,null,2)+'\n');outputs.set('data/content/history.json',JSON.stringify(history,null,2)+'\n');
outputs.set('src/content-index.js','// Generated by npm run content:generate. Full text lives in immutable subject/year JSON chunks.\nexport const contentManifest='+JSON.stringify(manifest)+';\n');
outputs.set('src/curriculum.js',curriculumModule({catalog,rules}));
for(const [path,data]of outputs){const url=new URL(path,root);if(check){if(await readFile(url,'utf8')!==data)throw Error('재생성 필요: '+path);}else{await mkdir(new URL('./',url),{recursive:true});const temp=new URL(url.href+'.tmp');await writeFile(temp,data);await rename(temp,url);}}
console.log(`콘텐츠 ${version}: ${records.length}문항, ${chunks.length}개 과목/연도 파일, ${manifest.dataBytes}B. ${check?'일치 검증':'생성'} 완료.`);
