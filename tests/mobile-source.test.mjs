import test from'node:test';import assert from'node:assert/strict';import{readFile,readdir}from'node:fs/promises';
import{mobileContentSource,approvedMobileAdditions}from'../scripts/mobile-content-source.mjs';import{verifyWebFreeze}from'../scripts/verify-web-freeze.mjs';
const read=async p=>JSON.parse(await readFile(new URL('../'+p,import.meta.url),'utf8'));
test('mobile authoring is independent from generated web chunks and retains every old grading revision',async()=>{
 const f=await verifyWebFreeze(),source=await mobileContentSource({check:true}),old=await read('data/content/ledger.json'),current=await read('mobile/content/ledger.json');
 assert.equal(f.siteVersion,27);assert.match(source.version,/^mobile-/);const nine=(await read('mobile/content/nine-2026.json')).questions;
 assert.equal(nine.length,100);
 const historical=[
  ...(await read('mobile/content/nine-supplements.json')).questions,
  ...(await read('mobile/content/keyed-only.json')).questions,
  ...(await read('mobile/content/questions.json')).questions.filter(q=>q.id==='official-2026-national7-silviculture-24')
 ];
 for(const file of await readdir(new URL('../mobile/content/nine-history/',import.meta.url))){
  if(file.endsWith('.json'))historical.push(...(await read('mobile/content/nine-history/'+file)).questions);
 }
 assert.ok(historical.length>=20);
 for(const q of historical)assert.ok(current.questions[q.id],q.id);
 assert.equal(source.images.length,3565+new Set([...nine,...historical].flatMap(q=>q.media.map(m=>m.path))).size);
 for(const [id,row]of Object.entries(old.questions)){assert.ok(current.questions[id],id);assert.equal(current.questions[id].gradingRevision,row.gradingRevision,id);}
 const code=await readFile(new URL('../scripts/mobile-content-source.mjs',import.meta.url),'utf8');assert.ok(!/from.+content-index|from.+data-browser|public\/content/.test(code));
 const rows=source.records.filter(q=>q.programId==='realtor'&&q.profileId==='realtor-stage1'&&q.year===2026);const papers=await read('mobile/content/realtor-papers.json');assert.equal(rows.length,80);assert.equal(rows.length,papers.papers[0].publishedOriginalNumbers.length);assert.equal(source.records.filter(q=>q.programId!=='driving').length,10303+nine.length+historical.length+280+7*280);
 for(const q of rows){assert.equal(q.answer+1,papers.papers[0].answers[q.number-1]);assert.equal(q.options.length,5);assert.equal(q.number,q.subjectId==='realtor-civil'?q.subjectNumber+40:q.subjectNumber);assert.equal(q.verification.expertReviewed,false);}
 assert.equal(source.records.filter(q=>!q.programId&&q.kind==='official').length,7887+nine.length+historical.filter(q=>q.examType!=='regional9').length);
 const publicBank=await readFile(new URL('../src/realtor-bank.js',import.meta.url),'utf8');assert.equal((publicBank.match(/"id":"realtor-37-stage1-/g)||[]).length,56);
});

test('new app-only official additions cannot silently publish pending or unkeyed drafts',()=>{
 const q={id:'test',kind:'official',publishReady:true,sourceSha256:'a'.repeat(64),answerSha256:'b'.repeat(64),verification:{officialAnswersVerified:true,transcriptionSelfChecked:true}};
 const doc=row=>({schemaVersion:1,questions:[row]});assert.deepEqual(approvedMobileAdditions(doc(q)),[q]);
 for(const change of [{publishReady:false},{sourceSha256:null},{answerSha256:'invalid'},{verification:{officialAnswersVerified:false,transcriptionSelfChecked:true}},{verification:{officialAnswersVerified:true,transcriptionSelfChecked:false}},{kind:'candidate'}])assert.throws(()=>approvedMobileAdditions(doc({...q,...change})));
});

test('all eighty app realtor originals and keys retain source provenance while new civil explanations remain honestly self reviewed',async()=>{
 const source=await mobileContentSource({check:true}),meta=(await read('mobile/content/realtor-papers.json')).papers[0],key=await read(meta.keyFile),own=(await Promise.all(meta.reviewFiles.map(read))).flatMap(r=>r.questions),rows=source.records.filter(q=>q.programId==='realtor'&&q.profileId==='realtor-stage1'&&q.year===2026);
 assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));
 for(const q of rows){const o=own.find(r=>r.number===q.number);assert.equal(q.prompt,o.prompt.trim());assert.deepEqual(q.options,o.options);assert.equal(q.answer+1,key.answers[q.number-1]);assert.equal(q.sourceSha256,meta.sourceSha256);assert.equal(q.answerSha256,meta.answerSha256);assert.equal(o.publishReady,true);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.currentStandardReviewed,false);}
 const original=await read('data/realtor/2026-stage1-civil-41-80-review.json'),updated=await read('mobile/content/reviews/2026-stage1-civil-41-80-review.json');
 assert.equal(original.pendingQuestions.length,24);assert.deepEqual(updated.pendingQuestions,[]);
 for(const q of updated.questions.filter(q=>!original.questions.find(o=>o.number===q.number).publishReady)){assert.equal(q.legalBasisSelfChecked,true);assert.equal(q.choiceAnalysisSelfChecked,true);assert.ok(q.references.length);for(const r of q.references){assert.equal(new URL(r.url).hostname,'www.law.go.kr');assert.match(r.sourceSha256,/^[a-f0-9]{64}$/);}}
});


test('complete stage2 first session keeps both subject numbers, final keys, underlines and column continuations',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2026-stage2-session1-review.json'),key=await read('mobile/content/reviews/2026-stage2-key.json');
 const rows=source.records.filter(q=>q.profileId==='realtor-stage2'&&q.examId==='realtor-2026-stage2-session1');
 assert.equal(rows.length,80);assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));
 assert.deepEqual(review.pendingOriginalNumbers,[]);assert.equal(review.fullPaperReviewed,true);
 for(const id of ['realtor-broker','realtor-public-law'])assert.equal(rows.filter(q=>q.subjectId===id).length,40);
 for(const q of rows){const own=review.questions.find(o=>o.number===q.number);assert.equal(q.prompt,own.prompt);assert.deepEqual(q.options,own.options);assert.equal(q.answer+1,key.sessions[0].answers[q.number-1]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 for(const n of [18,25,62,77])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);
 for(const q of rows.filter(q=>q.content))assert.ok(q.content.prompt.flat().some(t=>t.underline));
 assert.equal(source.records.filter(q=>q.subjectId==='realtor-disclosure-tax'&&q.year===2026).length,40);
});


test('second session preserves original keys, source columns and tax tables',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2026-stage2-session2-review.json'),key=await read('mobile/content/reviews/2026-stage2-key.json');
 const rows=source.records.filter(q=>q.subjectId==='realtor-disclosure-tax'&&q.year===2026).sort((a,b)=>a.number-b.number);
 assert.deepEqual(rows.map(q=>q.number),Array.from({length:40},(_,i)=>i+1));
 assert.deepEqual(review.pendingOriginalNumbers,[]);assert.equal(review.fullPaperReviewed,true);
 for(const q of rows){const own=review.questions.find(r=>r.number===q.number);assert.equal(q.prompt,own.prompt);assert.deepEqual(q.options,own.options);assert.equal(q.answer+1,key.sessions[1].answers[q.number-1]);assert.equal(q.subjectNumber,q.number);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerPage,key.sessions[1].answerPage);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);}
 for(const n of [4,20,27,32,37])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);
 for(const n of [38,39]){const q=rows.find(q=>q.number===n),table=q.content.prompt.flat().find(t=>t.type==='table');assert.ok(table.sourceText);assert.ok(table.rows.length>=4);assert.equal(q.answer,3);}
});


test('complete 2017 A booklet preserves distinct years, subjects and final keys',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2017-stage1-a-review.json'),key=await read('mobile/content/reviews/2017-stage1-a-key.json');
 const rows=source.records.filter(q=>q.programId==='realtor'&&q.year===2017&&q.profileId==='realtor-stage1');
 assert.equal(rows.length,80);assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));
 for(const q of rows){assert.equal(q.booklet,'A');assert.match(q.id,/^realtor-28-stage1-A-/);assert.equal(q.subjectId,q.number<=40?'realtor-realty':'realtor-civil');assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.equal(q.answer+1,key.answers[q.number-1]);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);}
 for(const n of [13,29]){const q=rows.find(q=>q.number===n);assert.ok(q.content.prompt.flat().find(t=>t.type==='table'));}
 assert.equal(rows.find(q=>q.number===39).sourceRegions.length,2);
 for(const n of [51,65,72])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);
 assert.deepEqual(review.pendingOriginalNumbers,[]);
 assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2026).length,200);
});


test('2017 stage2 preserves session separation and publishes every officially accepted answer',async()=>{
 const source=await mobileContentSource({check:true});
 const rows=source.records.filter(q=>q.programId==='realtor'&&q.year===2017&&q.examId==='realtor-2017-stage2-session1-a');
 assert.deepEqual(rows.map(q=>q.number).sort((a,b)=>a-b),Array.from({length:80},(_,i)=>i+1));
 for(const q of rows){assert.equal(q.booklet,'A');assert.equal(q.subjectId,q.number<=40?'realtor-broker':'realtor-public-law');assert.equal(q.answerPage,2);assert.match(q.id,/^realtor-28-stage2-session1-A-/);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');}
 const key=await read('mobile/content/reviews/2017-stage2-session2-a-key.json');
 assert.deepEqual(key.answers[11],[1,2,3,4,5]);
 const second=source.records.filter(q=>q.examId===key.examId);
 assert.deepEqual(second.map(q=>q.number),Array.from({length:40},(_,i)=>i+1));
 for(const q of second){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.answerPage,3);assert.equal(q.booklet,'A');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.answer+1,key.answers[q.number-1] instanceof Array?key.answers[q.number-1][0]:key.answers[q.number-1]);}
 assert.deepEqual(second.find(q=>q.number===12).acceptedAnswers,[0,1,2,3,4]);
 const calculation=second.find(q=>q.number===30);assert.equal(calculation.answer,2);assert.ok(calculation.content.prompt.flat().some(t=>t.type==='table'&&t.rows[2].includes('확인 불가능')));
});

test('complete 2018 A booklet preserves distinct subjects, final keys and original table choices',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2018-stage1-a-review.json'),key=await read(review.keyFile);
 const rows=source.records.filter(q=>q.examId==='realtor-2018-stage1-a');
 assert.equal(rows.length,80);assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));
 for(const q of rows){assert.equal(q.year,2018);assert.equal(q.booklet,'A');assert.equal(q.subjectId,q.number<=40?'realtor-realty':'realtor-civil');assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.equal(q.answer+1,key.answers[q.number-1]);assert.match(q.id,/^realtor-29-stage1-A-/);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerSha256,key.sourceSha256);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);}
 assert.equal(review.fullPaperReviewed,true);assert.deepEqual(review.pendingOriginalNumbers,[]);
 const cobweb=rows.find(q=>q.number===7);assert.equal(cobweb.content.options.length,5);assert.deepEqual(cobweb.content.options[0][0][0].rows,[['A','B','A와 B의 관계'],['수렴형','순환형','보완재']]);
 for(const n of [11,26,44,51,58,65])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);
 assert.equal(source.records.filter(q=>q.year===2017&&q.programId==='realtor').length,200);
 assert.equal(rows.find(q=>q.number===63).answer,1);
});

test('complete 2018 stage2 first session preserves two subjects and all-answer key',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2018-stage2-session1-a-review.json'),key=await read(review.keyFile);
 const rows=source.records.filter(q=>q.examId===review.examId);
 assert.equal(rows.length,80);assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));
 assert.deepEqual(review.pendingOriginalNumbers,[]);assert.equal(review.fullPaperReviewed,true);assert.deepEqual(key.answers[51],[1,2,3,4,5]);
 for(const q of rows){assert.equal(q.profileId,'realtor-stage2');assert.equal(q.subjectId,q.number<=40?'realtor-broker':'realtor-public-law');assert.equal(q.year,2018);assert.equal(q.booklet,'A');assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.equal(q.answer+1,Array.isArray(key.answers[q.number-1])?key.answers[q.number-1][0]:key.answers[q.number-1]);assert.match(q.id,/^realtor-29-stage2-session1-A-/);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerSha256,key.sourceSha256);assert.equal(q.choiceNotes.length,5);}
 assert.deepEqual(rows[51].acceptedAnswers,[0,1,2,3,4]);assert.match(rows[51].explanation,/부칙/);assert.equal(rows[60].sourceRegions.length,2);
 assert.equal(rows[9].sourceRegions.length,2);assert.equal(rows[39].page,7);assert.match(rows[39].options[0],/농지자격취득증명서/);assert.match(rows[18].options[2],/임차인의 동의/);
});

 test('2018 second session preserves forty reviewed originals and both accepted answers',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2018-stage2-session2-a-review.json'),key=await read(review.keyFile),rows=source.records.filter(q=>q.examId===review.examId);
 assert.equal(rows.length,40);assert.deepEqual(rows.map(q=>q.number),Array.from({length:40},(_,i)=>i+1));
 for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.number,q.subjectNumber);assert.equal(q.year,2018);assert.equal(q.booklet,'A');assert.match(q.id,/^realtor-29-stage2-session2-A-/);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerSha256,key.sourceSha256);assert.equal(q.answerPage,3);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.answer+1,Array.isArray(key.answers[q.number-1])?key.answers[q.number-1][0]:key.answers[q.number-1]);}
 assert.deepEqual(rows[27].acceptedAnswers,[2,4]);assert.match(rows[27].explanation,/③ㆍ⑤/);assert.equal(source.records.filter(q=>q.year===2018&&q.programId==='realtor').length,200);
 });

test('2019 A completes eighty reviewed questions and preserves all five official answers',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2019-stage1-a-review.json'),key=await read(review.keyFile),rows=source.records.filter(q=>q.examId===review.examId);
 assert.equal(rows.length,80);assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));assert.deepEqual(review.pendingOriginalNumbers,[]);assert.equal(review.fullPaperReviewed,true);assert.deepEqual(key.answers[79],[1,2,3,4,5]);
 for(const q of rows){assert.equal(q.subjectId,q.number<=40?'realtor-realty':'realtor-civil');assert.equal(q.year,2019);assert.equal(q.booklet,'A');assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(key.answers[q.number-1])?key.answers[q.number-1]:[key.answers[q.number-1]]);assert.match(q.id,/^realtor-30-stage1-A-/);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerSha256,key.sourceSha256);}
 assert.deepEqual(rows[79].acceptedAnswers,[0,1,2,3,4]);
 for(const n of [6,16,26,39])assert.ok(rows[n-1].content.prompt.flat().some(t=>t.type==='table'));
 assert.deepEqual(rows[0].content.options[1][0][0].rows[1],['ㄱ, ㄴ, ㄹ, ㅂ','ㄷ, ㅁ, ㅅ']);
});

test('2019 broker and public law publish eighty reviewed originals with complete coverage',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2019-stage2-session1-a-review.json'),key=await read(review.keyFile),rows=source.records.filter(q=>q.examId===review.examId);
 assert.equal(rows.length,80);assert.deepEqual(rows.map(q=>q.number),Array.from({length:80},(_,i)=>i+1));assert.deepEqual(review.pendingOriginalNumbers,[]);assert.equal(review.fullPaperReviewed,true);assert.equal(key.answers.length,80);
 for(const q of rows){assert.equal(q.subjectId,q.number<=40?'realtor-broker':'realtor-public-law');assert.equal(q.profileId,'realtor-stage2');assert.equal(q.subjectNumber,q.number<=40?q.number:q.number-40);assert.equal(q.year,2019);assert.equal(q.booklet,'A');assert.equal(q.answer+1,key.answers[q.number-1]);assert.match(q.id,/^realtor-30-stage2-session1-A-/);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerSha256,key.sourceSha256);}
 assert.equal(rows[24].sourceRegions.length,2);assert.equal(rows[36].sourceRegions.length,2);assert.match(rows[38].options[4],/관리처분계약/);assert.equal(source.records.some(q=>q.id==='realtor-30-stage2-session1-A-41'),true);
});


test('2019 second session completes the year and preserves all five accepted answers for question35',async()=>{
 const source=await mobileContentSource({check:true}),review=await read('mobile/content/reviews/2019-stage2-session2-a-review.json'),key=await read(review.keyFile),rows=source.records.filter(q=>q.examId===review.examId);
 assert.equal(rows.length,40);assert.deepEqual(rows.map(q=>q.number),Array.from({length:40},(_,i)=>i+1));assert.equal(review.fullPaperReviewed,true);assert.deepEqual(review.pendingOriginalNumbers,[]);
 for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.subjectNumber,q.number);assert.equal(q.year,2019);assert.equal(q.booklet,'A');assert.equal(q.answerPage,3);assert.match(q.id,/^realtor-30-stage2-session2-A-/);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(key.answers[q.number-1])?key.answers[q.number-1]:[key.answers[q.number-1]]);assert.equal(q.sourceSha256,review.sourceSha256);assert.equal(q.answerSha256,key.sourceSha256);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 assert.deepEqual(rows[34].acceptedAnswers,[0,1,2,3,4]);assert.match(rows[34].explanation,/공식/);assert.equal(rows[37].sourceRegions.length,2);assert.match(rows[6].prompt,/측량 준비 파일/);assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2019).length,200);
});

test('2020 realty preserves the final key, native annuity formulas and partial paper status',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2020-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.equal(r.pendingOriginalNumbers.length,0);
 for(const q of rows){assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.year,2020);assert.match(q.id,/^realtor-31-stage1-A-/);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 const annuity=rows.find(q=>q.number===30);assert.equal(annuity.content.options.length,5);for(const o of annuity.content.options)assert.equal(o[0][0].type,'equation');
});

test('2020 first session preserves both question8 answers and opens all80 questions',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2020-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.equal(r.pendingOriginalNumbers.length,0);
 for(const q of rows){assert.equal(q.subjectId,q.number<=40?'realtor-broker':'realtor-public-law');assert.equal(q.year,2020);assert.match(q.id,/^realtor-31-stage2-session1-A-/);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 assert.deepEqual(rows[7].acceptedAnswers,[2,3]);assert.equal(rows[36].sourceRegions.length,2);assert.match(rows[34].choiceNotes[1],/10月|10월/);
});

test('2020 second session completes the year and preserves every accepted question29 choice',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2020-stage2-session2-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.deepEqual(rows[28].acceptedAnswers,[0,1,2,3,4]);assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2020).length,200);
 for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.year,2020);assert.match(q.id,/^realtor-31-stage2-session2-A-/);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 for(const n of [18,32,38])assert.equal(rows[n-1].sourceRegions.length,2);
});

test('2021 first stage preserves eighty originals, native tables and both multiple-answer keys',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2021-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.deepEqual(rows[21].acceptedAnswers,[1,3]);assert.deepEqual(rows[76].acceptedAnswers,[0,1,2,3,4]);assert.equal(rows[50].sourceRegions.length,2);
 for(const q of rows){assert.equal(q.year,2021);assert.equal(q.subjectId,q.number<=40?'realtor-realty':'realtor-civil');assert.match(q.id,/^realtor-32-stage1-A-/);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 for(const n of [19,24,26])assert.ok(rows[n-1].content.prompt.flat().some(t=>t.type==='table'));assert.match(JSON.stringify(rows[5].content),/mfrac/);assert.match(JSON.stringify(rows[7].content),/msub/);
});


test('2021 second-stage first session preserves eighty originals and both official exceptions',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2021-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.deepEqual(rows[33].acceptedAnswers,[0,3]);assert.deepEqual(rows[39].acceptedAnswers,[0,1,2,3,4]);
 for(const q of rows){assert.equal(q.year,2021);assert.equal(q.subjectId,q.number<=40?'realtor-broker':'realtor-public-law');assert.match(q.id,/^realtor-32-stage2-session1-A-/);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 for(const n of [4,10,17])assert.equal(rows[n-1].sourceRegions.length,2);
 assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2021).length,200);
});


test('2021 public law completes eighty questions without altering broker accepted answers',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2021-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number>40);
 assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);
 for(const q of rows){assert.equal(q.subjectId,'realtor-public-law');assert.equal(q.subjectNumber,q.number-40);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),[k.answers[q.number-1]]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}
 for(const n of [46,54,61])assert.equal(rows[n-41].sourceRegions.length,2);
});

test('2021 final session completes two hundred reviewed originals and preserves tax source table',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2021-stage2-session2-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2021).length,200);
 for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.subjectNumber,q.number);assert.equal(q.year,2021);assert.equal(q.answerPage,3);assert.equal(q.answerPublished,'2022-02-03');assert.match(q.id,/^realtor-32-stage2-session2-A-/);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),[k.answers[q.number-1]]);assert.equal(q.choiceNotes.length,5);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.sourceSha256,r.sourceSha256);assert.equal(q.answerSha256,k.sourceSha256);}
 for(const n of [4,11,18,25,32,38])assert.equal(rows[n-1].sourceRegions.length,2);
 assert.deepEqual(rows[35].content.prompt.flat().find(t=>t.type==='table').rows[2],['취득 당시','확인 불가능','2억원','2020. 3. 7.']);assert.match(rows[35].explanation,/2억 4천만원/);
});

test('2022 realty retains all five final question10 answers and native demand equations',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2022-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);
 assert.equal(rows.length,40);assert.deepEqual(rows[9].acceptedAnswers,[0,1,2,3,4]);assert.deepEqual(k.answers[55],[3,5]);assert.equal(r.fullPaperReviewed,r.pendingOriginalNumbers.length===0);
 for(const q of rows){assert.equal(q.subjectId,'realtor-realty');assert.equal(q.year,2022);assert.match(q.id,/^realtor-33-stage1-A-/);assert.equal(q.examDate,'2022-10-29');assert.equal(q.answerPublished,'2022-11-30');assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);}
 assert.equal(rows[23].sourceRegions.length,2);assert.match(JSON.stringify(rows[7].content),/mfrac/);assert.match(JSON.stringify(rows[7].content),/msub/);assert.match(rows[9].explanation,/추정하지/);
});

test('2022 first stage completes eighty originals and retains both civil question56 keys',async()=>{
 const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2022-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);
 assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.deepEqual(rows[9].acceptedAnswers,[0,1,2,3,4]);assert.deepEqual(rows[55].acceptedAnswers,[2,4]);
 for(const q of rows.slice(40)){assert.equal(q.subjectId,'realtor-civil');assert.equal(q.subjectNumber,q.number-40);assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);}
 for(const n of [50,57,64,71,78])assert.equal(rows[n-1].sourceRegions.length,2);assert.match(rows[75].explanation,/7억원/);assert.match(rows[75].choiceNotes.join(" "),/5억 4천만원/);
});

test('2022 broker original4 is restored with official key1 after enlarged primary check',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2022-stage2-session1-a-review.json'),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);assert.equal(rows.find(q=>q.number===4).answer,0);assert.equal(r.keyTranscriptionCorrections[0].officialChoice,1);for(const q of rows){assert.equal(q.subjectId,'realtor-broker');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.choiceNotes.length,5);}});
test('2022 public forty completes the eighty-answer first session',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2022-stage2-session1-a-review.json'),rows=source.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,80);assert.equal(rows[52].answer,1);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);for(const q of rows.slice(40)){assert.equal(q.subjectId,'realtor-public-law');assert.equal(q.subjectNumber,q.number-40);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');}});

test('2022 completes all two hundred originals and preserves tax question6 all answers',async()=>{const source=await mobileContentSource({check:true}),rows=source.records.filter(q=>q.programId==='realtor'&&q.year===2022),tax=rows.filter(q=>q.examId==='realtor-2022-stage2-session2-a');assert.equal(rows.length,200);assert.equal(tax.length,40);assert.deepEqual(tax[5].acceptedAnswers,[0,1,2,3,4]);assert.equal(tax[31].content.prompt.some(p=>p.some(t=>t.type==='table')),true);for(const q of tax){assert.equal(q.answerPage,2);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}});

test('2023 reviewed realty preserves both all-answer decisions and restores original29 using the early-effective dividend amendment',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2023-stage1-a-review.json'),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);assert.equal(rows.find(q=>q.number===29).answer,3);for(const n of [15,27])assert.deepEqual(rows.find(q=>q.number===n).acceptedAnswers,[0,1,2,3,4]);for(const q of rows){assert.equal(q.year,2023);assert.equal(q.examDate,'2023-10-28');assert.equal(q.answerPublished,'2024-01-23');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [11,12,35])assert.equal(rows.find(q=>q.number===n).content.prompt.flat().filter(t=>t.type==='table').length,1);});

test('2023 civil forty retains original numbers and completes the first-stage mock',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2023-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number>40);assert.equal(rows.length,40);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.equal(r.fullPaperReviewed,true);for(const q of rows){assert.equal(q.subjectId,'realtor-civil');assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.subjectNumber,q.number-40);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.choiceNotes.length,5);}assert.match(rows.find(q=>q.number===79).explanation,/11억원/);assert.equal(rows.find(q=>q.number===80).answer,1);});

test('2023 broker forty use the exact primary key and complete only their subject',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2023-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);for(const q of rows){assert.equal(q.subjectId,'realtor-broker');assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);assert.equal(q.choiceNotes.length,5);}assert.equal(rows[19].answer,0);assert.equal(rows[21].answer,0);assert.match(rows[28].explanation,/제6조의5/);});

 test('2023 public completes eighty first-session originals and retains calculation evidence',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2023-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);for(const q of rows.slice(40)){assert.equal(q.subjectId,'realtor-public-law');assert.equal(q.subjectNumber,q.number-40);assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [44,57,71])assert.equal(rows[n-1].sourceRegions.length,2);assert.match(rows[52].explanation,/150%/);assert.match(rows[76].explanation,/700%/);});

test('2023 final session retains both pairs of accepted keys and native source tables',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2023-stage2-session2-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.deepEqual(rows[21].acceptedAnswers,[1,4]);assert.deepEqual(rows[27].acceptedAnswers,[2,4]);assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2023).length,200);for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.answerPage,2);assert.equal(q.examDate,'2023-10-28');assert.equal(q.answerPublished,'2024-01-23');assert.deepEqual((q.acceptedAnswers??[q.answer]).map(a=>a+1),Array.isArray(k.answers[q.number-1])?k.answers[q.number-1]:[k.answers[q.number-1]]);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [35,40])assert.equal(rows[n-1].content.prompt.flat().filter(t=>t.type==='table').length,1);assert.match(rows[34].explanation,/1800만원/);assert.match(rows[39].explanation,/15350만원/);});

 test('2024 first forty preserve the official key native demand equations and investment table',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2024-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.deepEqual(k.answers[66],[1,2,3,4,5]);for(const q of rows){assert.equal(q.subjectId,'realtor-realty');assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.year,2024);assert.equal(q.examDate,'2024-10-26');assert.equal(q.answerPublished,'2024-11-27');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [18,25,32])assert.equal(rows[n-1].sourceRegions.length,2);assert.match(JSON.stringify(rows[10].content),/mfrac/);assert.match(JSON.stringify(rows[10].content),/msub/);assert.equal(rows[23].content.prompt.flat().filter(t=>t.type==='table').length,1);});

test('2024 civil completes eighty and preserves every accepted question67 key',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2024-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number>40);assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);for(const q of rows){assert.equal(q.subjectId,'realtor-civil');assert.deepEqual(q.acceptedAnswers??[q.answer],Array.isArray(k.answers[q.number-1])?k.answers[q.number-1].map(a=>a-1):[k.answers[q.number-1]-1]);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}assert.deepEqual(rows.find(q=>q.number===67).acceptedAnswers,[0,1,2,3,4]);for(const n of [44,72,78])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);});

test('2024 broker forty preserve official keys and disclose the unsettled party of question33',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2024-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.equal(k.answers[32],5);assert.match(rows.find(q=>q.number===33).explanation,/대법원 판례는 확인하지 못했다/);assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2024).length,200);for(const q of rows){assert.equal(q.subjectId,'realtor-broker');assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.answerPage,1);assert.equal(q.answerPublished,'2024-11-27');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [10,17,36])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);assert.equal(rows.find(q=>q.number===40).page,7);assert.doesNotMatch(rows.find(q=>q.number===40).options[4],/제2과목/);});

test('2024 public forty completes its subject and timed paper',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2024-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number>40);assert.equal(rows.length,40);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(rows.map(q=>q.answer+1),[1,2,4,5,2,3,2,5,3,2,4,3,2,5,1,4,3,4,5,4,5,1,2,2,4,1,3,1,2,1,3,1,5,3,5,3,4,5,5,4]);for(const q of rows){assert.equal(q.subjectId,'realtor-public-law');assert.equal(q.subjectNumber,q.number-40);assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.answerPage,1);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [43,57,64])assert.equal(rows.find(q=>q.number===n).sourceRegions.length,2);assert.match(rows.find(q=>q.number===67).prompt,/①/);assert.match(rows.find(q=>q.number===68).choiceNotes[4],/인정기관/);assert.match(rows.find(q=>q.number===80).explanation,/33㎡.*200톤/);});

test('2024 final forty preserve the native capital-gains table and complete the year',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2024-stage2-session2-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,40);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);assert.equal(source.records.filter(q=>q.programId==='realtor'&&q.year===2024).length,200);for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.number,q.subjectNumber);assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.answerPage,2);assert.equal(q.examDate,'2024-10-26');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [12,27,33,38])assert.equal(rows[n-1].sourceRegions.length,2);assert.equal(rows[39].content.prompt.flat().filter(t=>t.type==='table').length,1);assert.match(rows[39].explanation,/1250만원/);assert.match(rows[39].explanation,/350만원/);});

test('2025 first forty retain visually corrected scanned originals and native equations and Huff table',async()=>{const source=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2025-stage1-a-review.json'),k=await read(r.keyFile),rows=source.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);for(const q of rows){assert.equal(q.subjectId,'realtor-realty');assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.examDate,'2025-10-25');assert.equal(q.answerPublished,'2025-11-26');assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}assert.match(JSON.stringify(rows[10].content),/mfrac/);assert.equal(rows[15].content.prompt.flat().filter(t=>t.type==='table').length,1);assert.match(rows[30].prompt,/40%/);assert.match(rows[36].explanation,/861万|861만/);assert.doesNotMatch(rows[39].options[4],/중개에/);});

test('2025 first stage completes eighty original keys and corrected civil party roles',async()=>{const s=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2025-stage1-a-review.json'),k=await read(r.keyFile),rows=s.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);for(const q of rows){assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.subjectId,q.number<=40?'realtor-realty':'realtor-civil');}assert.match(rows[42].prompt,/乙.*甲/);assert.match(rows[67].options[2],/548/);assert.match(rows[79].explanation,/6억 9000만원/);});

test('2025 broker forty keep the residential form lease combination and final source boundary',async()=>{const s=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2025-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=s.records.filter(q=>q.examId===r.examId&&q.number<=40);assert.equal(rows.length,40);for(const q of rows){assert.equal(q.subjectId,'realtor-broker');assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.verification.subjectReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);}assert.equal(rows[32].options[2],'ㄱ, ㄴ, ㄹ');assert.match(rows[24].explanation,/공급계약/);assert.match(rows[25].explanation,/과태료/);assert.match(rows[34].explanation,/5년/);assert.doesNotMatch(rows[39].options[4],/관련되는/);});

test('2025 public completes eighty originals with committee exception and new farmland thresholds',async()=>{const s=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2025-stage2-session1-a-review.json'),k=await read(r.keyFile),rows=s.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,80);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);for(const q of rows.slice(40)){assert.equal(q.subjectId,'realtor-public-law');assert.equal(q.subjectNumber,q.number-40);assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [51,57,70])assert.equal(rows[n-1].sourceRegions.length,2);assert.equal(rows[46].answer,4);assert.match(rows[46].explanation,/공동위원회/);assert.equal(rows[64].options[3],'ㄱ:75, ㄴ:50, ㄷ:75');assert.equal(rows[79].options[0],'ㄱ:1, ㄴ:50');});

test('2025 final session completes two hundred scanned originals and retains tax dates and burdened-gift amounts',async()=>{const s=await mobileContentSource({check:true}),r=await read('mobile/content/reviews/2025-stage2-session2-a-review.json'),k=await read(r.keyFile),rows=s.records.filter(q=>q.examId===r.examId);assert.equal(rows.length,40);assert.equal(s.records.filter(q=>q.programId==='realtor'&&q.year===2025).length,200);assert.equal(r.fullPaperReviewed,true);assert.deepEqual(r.pendingOriginalNumbers,[]);for(const q of rows){assert.equal(q.subjectId,'realtor-disclosure-tax');assert.equal(q.subjectNumber,q.number);assert.equal(q.answer,k.answers[q.number-1]-1);assert.equal(q.answerPage,2);assert.equal(q.examDate,'2025-10-25');assert.equal(q.answerPublished,'2025-11-26');assert.equal(q.verification.paperReviewStatus,'complete-self-reviewed');assert.equal(q.verification.expertReviewed,false);assert.equal(q.verification.currentStandardReviewed,false);}for(const n of [5,12,28,33,38])assert.equal(rows[n-1].sourceRegions.length,2);assert.equal(rows[3].options[3],'928.7㎡');assert.match(rows[25].options[1],/100분의40/);assert.match(rows[30].explanation,/45%/);assert.match(rows[39].prompt,/甲의 동생인 거주자 乙/);assert.equal(rows[39].options[1],'1억원');assert.match(rows[39].explanation,/5억원×/);});

test('first-stage civil papers retain reviewed choice notes and source images',async()=>{
 const source=await mobileContentSource({check:true});
 const papers={'psat7-verbal':25,'regional9-history':20,'regional9-english':20,'regional9-korean':20,'psat5-constitution':25,'psat5-judgment':40,'psat5-datainterpretation':40,'psat5-verbal':40,'psat7-datainterpretation':25,'psat7-judgment':25};
 const checks=Object.entries(papers).map(([key,count])=>[key.replace('-','-2026-'),count]);
 for(const file of await readdir(new URL('../mobile/content/reviews/',import.meta.url))){
  if(/^nine-regional9-\d{4}-[a-z]+\.json$/.test(file)) checks.push([file.slice(5,-5),20]);
 }
 for(const [key,count] of checks){
  const [exam,year,subject]=key.split('-');
  const review=await read('mobile/content/reviews/'+(year==='2026'?'':'nine-')+key+'.json');
  const rows=source.records.filter(q=>q.examType===exam&&q.subjectId===subject&&q.year===Number(year));
  if(exam==='regional9') assert.ok(rows.every(q=>q.programId==='civil-service'&&q.profileId==='regional9-choice'));
  assert.equal(rows.length,count);
  for(const q of rows){
   assert.equal(q.answer+1,review.answers[q.number-1]);
   assert.equal(q.options.length,source.examRules.profiles[q.profileId].optionCount);
   assert.equal(q.choiceNotes.length,q.options.length);
   assert.equal(q.sourceSha256,review.sourceSha256);
   assert.equal(q.answerSha256,review.answerSha256);
   assert.equal(q.original.includesChoices,true);
   assert.equal(q.verification.expertReviewed,false);
   const image=source.images.find(a=>a.path===q.media[0].path);
   assert.equal(image.pixelSha256,review.regions.find(a=>a.number===q.number).pixelSha256);
  }
 }
});
