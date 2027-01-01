import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {addTechnicalPractice, validatePracticeSubject} from '../scripts/mobile-technical.mjs';

const read = async file => JSON.parse(await readFile(new URL('../mobile/content/'+file, import.meta.url), 'utf8'));
const {curriculum, examRules} = await read('catalog.json');
const rows = await addTechnicalPractice(curriculum, examRules);

test('technical practice is authored, not a fabricated official sitting', () => {
  const ledger = {};
  for (const [id, count, minutes] of [
    ['industrial-safety',120,180], ['electrical-engineer',100,150], ['electrical-craftsman',60,60],
  ]) {
    const track = curriculum.tracks.find(t => t.programId === id);
    const profile = examRules.profiles[track.profileId];
    const items = rows.filter(q => q.programId === id);
    assert.equal(items.length, count);
    assert.equal(profile.minutes, minutes);
    assert.equal(profile.optionCount, 4);
    assert.equal(profile.subjectMinimum, id === 'electrical-craftsman' ? null : 40);
    assert.equal(track.subjectIds.length * 20, count);
    for (const subject of track.subjectIds) {
      const group = items.filter(q => q.subjectId === subject);
      assert.deepEqual(group.map(q => q.number), Array.from({length:20}, (_,i) => i+1));
      assert.equal(new Set(group.map(q => q.answer)).size, 4);
    }
    for (const q of items) {
      assert.equal(q.year, 2026);
      assert.equal(q.kind, 'sample');
      assert.equal(q.verification.officialAnswersVerified, false);
      assert.equal(q.verification.expertReviewed, false);
      for (const field of ['examDate','booklet','answerSourceUrl','answerPublished','sourceSha256'])
        assert.equal(q[field], undefined);
      assert.ok(!ledger[q.id]);
      ledger[q.id] = true;
    }
  }
  assert.equal(Object.keys(ledger).length, 280);
});

test('rejects broken numbering, missing answers, duplicate alternatives and blank rationales', async () => {
  const source = await read('technical/ee-field.json');
  for (const change of [q => q.number++, q => q.options.pop(), q => q.options[0] = q.options[1],
    q => q.answer = 4, q => q.answer = null, q => q.explanation = ' ']) {
    const copy = structuredClone(source);
    change(copy.items[1]);
    assert.throws(() => validatePracticeSubject(copy, source.id));
  }
});

test('recompute numerical keys independently in the units of the choices', () => {
  const {sqrt, PI, acos, tan} = Math;
  // Tuples contain [question number, evaluated quantity, rounding tolerance].
  const cases = {
    'safety-prevention': [[1,3e6/500000],[2,300e3/200000],[3,8e3/400]],
    'safety-human': [[8,20*.3],[11,900/60],[12,3*4],[13,(4-2)*5],[17,.1*.2],[18,1-.1**2],[19,.95*.8]],
    'safety-machine': [[14,50*10*2],[15,2**2],[16,.4*PI*600/60,.05],[17,.25*80],[18,12000/60],[19,48/8]],
    'safety-electric': [[2,(5-4.98)*1000],[9,3**2],[10,10**2*.05],[14,500/.00025/1e6],[15,2e-6*100**2/2]],
    'safety-chemical': [[20,250+100]],
    'safety-build': [[16,12*5],[17,40/.5]],
    'ee-field': [[2,9e9*2e-6*3e-6/.3**2],[5,-(-4)],[6,7-2],[7,2/.5],[9,3*6/(3+6)],
      [10,4e-6*(100**2-50**2)/2*1000],[11,4*PI/(2*PI*.2)],[12,.4*.05*Math.cos(PI/3)],
      [14,.5*8*.3],[15,200*(.003-.001)/.04],[16,3**2],[18,.5*sqrt(4*9)],[19,3e8/2/1e6]],
    'ee-power': [[2,sqrt(3)*22*100*.8/1000,.005],[3,3*2*50**2/1000],[4,(56-2.8)/56*100],
      [5,(106-100)/100*100],[11,2**2],[12,600/800*100],[13,720/1200*100],[14,(80+70)/120],
      [15,80*tan(acos(.8))],[16,10**2/100],[17,50/.1],[20,1000*9.8*10*50*.8/1e6]],
    'ee-machines': [[1,3300*80/1200],[2,4**2*5],[3,4.44*50*100*.01],[7,sqrt(200/800)*100],
      [8,sqrt(3)/3*100,.05],[9,120*60/6],[10,(1800-1746)/1800*100],[11,60*.04],[12,25*.04],
      [15,8*750/120],[16,220-20*.4],[17,(1.2-1)*100],[18,1.5**2],[19,7540/(2*PI*1800/60),.5],[20,2*60]],
    'ee-control': [[2,6/Math.hypot(6,8)],[5,1/(2*PI*sqrt(.01*.0001)),.5],[6,Math.hypot(600,800)],
      [7,12/3],[8,24**2/(4*6)],[9,5000*20e-6],[10,(1-1/Math.E)*100,.05],[11,2/8],[15,1/(1+9)],
      [16,-1/2],[17,6/(2*sqrt(25))],[19,20*Math.log10(10)]],
    'ee-install': [[14,100*.9*.8],[15,2*.15*10],[16,(220-213.4)/220*100],[17,sqrt(4)]],
    'ec-theory': [[1,12/4],[2,12/30],[3,4+6+10],[4,12/3],[5,12/6+12/3],[6,24*6/(2+6)],
      [7,7+3-4],[8,18-7],[10,2**2*5],[11,.8*2.5],[12,1/20],[13,100e-6*12*1000],
      [14,2+8],[15,0],[16,1000/50],[17,220*sqrt(2),.5],[20,200*5*.8]],
    'ec-machines': [[9,500*22/220],[10,100*6/200],[12,.5**2*100],[15,120*60/4],[16,1500-1425],[18,4/5*100]],
    'ec-install': [[14,1200/4]],
  };
  for (const [subject, values] of Object.entries(cases)) {
    for (const [number, value, tolerance=1e-8] of values) {
      const q = rows.find(q => q.subjectId === subject && q.number === number);
      const numeric = parseFloat(q.options[q.answer].replaceAll(',','').replace('−','-'));
      assert.ok(Math.abs(value - numeric) < tolerance, q.id+' '+numeric+' vs '+value);
    }
  }
});
