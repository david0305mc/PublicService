import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {classifyQuestion, buildStatusLedger} from '../scripts/mobile-question-status.mjs';

const read = path => JSON.parse(readFileSync(path, 'utf8'));
test('question status ledger distinguishes a blanket decision, a void key and pending explanations',()=>{
  const ledger=read('mobile/content/question-status.json');
  assert.equal(ledger.inspected,Object.keys(read('mobile/content/ledger.json').questions).length);
  assert.deepEqual(ledger.counts,{law:8,void:5,multiple:15,pending:11,all:12,changed:1,standard:1});
  for (const q of read('mobile/content/keyed-only.json').questions) {
    const review=read(q.verification.reviewFile);
    for(const field of ['sourceSha256','answerSha256','subjectId','booklet','answerPage','answerSourceUrl']){
      assert.equal(q[field],review[field],q.id+' '+field);
    }
    const answer=review.answers?.[q.number-1] ?? review.questions.find(r=>r.number===q.number).answer;
    assert.equal(q.voided?0:q.answer+1,answer,q.id);
    assert.deepEqual(ledger.entries[q.id].flags,[q.voided?'void':'pending']);
  }
});
test('malformed decisions and unverified explanations fail closed',()=>{
  const q={id:'example',answer:0,options:['a','b','c']};
  for (const extra of [{acceptedAnswers:[0,0]},{acceptedAnswers:[0,3]},{voided:true},
    {verification:{officialError:{reason:'unsupported'}}},{verification:{explanation:'pending'}},
    {review:{answer:1}}]) assert.throws(()=>classifyQuestion({...q,...extra}));
  assert.deepEqual(classifyQuestion({...q,acceptedAnswers:[0,2]}),['multiple']);
  assert.throws(()=>buildStatusLedger([{...q,acceptedAnswers:[0,2]}]));
});
