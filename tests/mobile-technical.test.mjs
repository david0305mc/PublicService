import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {addTechnicalPractice, validatePracticeSubject} from '../scripts/mobile-technical.mjs';

const read = async file => JSON.parse(await readFile(new URL('../mobile/content/'+file, import.meta.url), 'utf8'));
const {curriculum, examRules} = await read('catalog.json');
const all = await addTechnicalPractice(curriculum, examRules);
const rows = all.filter(q => q.id.startsWith('practice-'));
const forecasts = all.filter(q => q.id.startsWith('forecast-'));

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

test('21 independent forecast papers keep foundation keys, annual scope and circuit labels separate', () => {
  assert.equal(new Set(all.map(q => q.id)).size, 2240);
  assert.equal(new Set(all.map(q => q.prompt)).size, 2240);
  assert.equal(forecasts.length, 1960);
  assert.equal(new Set(forecasts.map(q => q.examId)).size, 21);
  for (const q of forecasts) {
    assert.equal(q.kind, 'sample');
    assert.equal(q.examId, q.profileId + '-' + q.year + '-forecast');
    assert.equal(q.id, 'forecast-' + q.year + '-' + q.subjectId + '-' + String(q.number).padStart(2,'0'));
    assert.match(q.examName, /실전 예상$/);
    assert.equal(q.verification.officialAnswersVerified, false);
    assert.equal(q.verification.expertReviewed, false);
    assert.equal(q.answerSourceUrl, undefined);
    assert.equal(q.examDate, undefined);
    assert.ok(q.explanation.length > 15);
  }
  for (const year of [2020, 2021, 2022, 2023, 2024, 2025, 2026]) {
    const pool = forecasts.filter(q => q.year === year);
    assert.equal(pool.length, 280);
    const diagrams = pool.filter(q => q.circuit);
    assert.equal(diagrams.length, 6);
    for (const q of diagrams) {
      const [v, ...parts] = q.circuit;
      assert.ok(q.prompt.includes(v+' V'), q.id);
      for (const r of parts.filter(x=>Number.isInteger(x) && x>0)) assert.ok(q.prompt.includes(r+' Ω'));
    }
    for (const [programId, count] of [['industrial-safety',120],['electrical-engineer',100],['electrical-craftsman',60]]) {
      const paper = pool.filter(q=>q.programId===programId);
      assert.equal(paper.length,count);
      for (const subject of new Set(paper.map(q=>q.subjectId))) {
        const group = paper.filter(q=>q.subjectId===subject);
        assert.deepEqual(group.map(q=>q.number), Array.from({length:20},(_,i)=>i+1));
        assert.deepEqual([0,1,2,3].map(k=>group.filter(q=>q.answer===k).length),[5,5,5,5]);
      }
    }
  }
});

test('forecast calculations agree with independent formulas across the three forms', () => {
  const {sqrt, PI, exp, log10} = Math;
  const rate = 3300000/(sqrt(3)*22000*.8);
  const cases = [
    ['공장 연간 통계',6e6/5e5,75e3/5e5,6-8*.5],
    ['한 사업장의 연평균',1200/800,12e6/1600000,12*1000/800],
    ['상반기에는',4+8,100*(1-8/80/(4/20)),240/12],
    ['독립 부품',.9*.8,1-.1*.2,.9*.2+.1*.8],
    ['독립된 동일 센서',.9**3,.9**3+3*.9**2*.1,3*.1*.9**2],
    ['수리 가능한 설비',96,9600/98,.04*2500],
    ['점광원의',360/4,360*.5/9,sqrt(360/22.5)],
    ['같은 위치에서 기계',80+10*log10(2),10,10*log10(4)],
    ['작업자가 수평',.35*80,24/120*100,30*60/20],
    ['원형 회전체',.3*3.14*30,47.1*60/(.3*3.14),300/200],
    ['강봉의',60/12,60/4,400/5],
    ['빛 감지 후',1600*.15+80,(400-80)/1.6,1600*.05],
    ['유압 실린더',6*2,6*1.5,9600/1200],
    ['인체를 순저항',48/1.2,60/30,.5/.25],
    ['정전용량 200',200e-6*5000,.5*200e-9*5000**2,100*(2/5)**2],
    ['누설 경로',5*.4,100*exp(-2),100*exp(-1)],
    ['배선 단자의',25**2*.02,2*.8**2,25**2*.02*240],
    ['한 접지극',8*15,40*8/4,1/(1/8+1/24)],
    ['가상 공정',30*120/600,(160-130*1.1)*60,600*4/30],
    ['밀폐된 강체',150*360/300,400-273,300*.9],
    ['덕트 단면',.24*5*60,90/60/.3,100/4],
    ['비휘발성',8*150/200,80*10/4-80,.4*5+.6*15],
    ['직원 노출',120/8,80/8,140/8],
    ['두 줄의 동일한',6/Math.cos(PI/6),120,sqrt(3)],
    ['수직 하중이',120/.48,sqrt(180/125),100/1.25**2],
    ['자연 상태의 흙',Math.ceil(600*1.25/8),600*.9,100*(1-.9/1.25)],
    ['양단 단순지지',4*6/2,4*6**2/8,12-4*2],
    ['단위중량 24',24*.2,7*1.8,14/7],
    ['흙의 단위중량',18*5/3,6*4**2/2,6/3],
    ['수평 지면의',360/240,360/2/30,360/5/1.8],
    ['평행판 사이를',8.85*.02*3/.001,531*.1,531e-6*200**2/2],
    ['평행판 축전기',120*2,120/4,6e-3*120**2/4],
    ['무한히 긴 직선',12/(2*PI*.1),.2*12/.2,.2*12/8],
    ['선형 환상',500*.8/1000,.5*4e-4*1e6/500,500**2/1e6],
    ['두 코일의 자기',.6*sqrt(16*25),41+24,41-24],
    ['코일 240회',240*.006/.03,240*.006/12,80*.03/.006],
    ['반지름 0.2',36/.2,36/.2**2,36/.2-36/.6],
    ['평형 삼상 송전선',rate,6*rate**2/1000,100*(1-.8**2)],
    ['기준용량 100',100/.2,500/(22*sqrt(3)),.2*50/100],
    ['수력발전소의',9.8*8*100*.85,6664*5/1000,9.8*8*5*.85],
    ['수평 경간',12*200**2/120000,4*1.25**2,15*4/3],
    ['60 Hz, 6극',60/1200*100,60*.05,1200*.975],
    ['유도전동기 공극',40*.04,40*.96,37000*60/(2*PI*1440)],
    ['단상 변압기의 정격',100*sqrt(400/900),400+900/4,80000/813],
    ['직류 24 V 전원',24*12/16,4*12/16,18/9],
    ['전압원 30',30**2/(4*5),10*(30/15)**2,30/5],
    ['직렬 RLC',1/(2*PI*sqrt(.1*.0001)),sqrt(.1/.0001)/10,10/.1],
    ['초기 전압 0',20*(1-exp(-1)),5*exp(-2),200*Math.log(2)],
    ['순저항 6 Ω',12/3,4*6**2,36/7],
    ['전선의 기준',80,90/(.9*.8),120*.9*.7],
    ['단상 2선식 회로',.018*100*20/10,.018*100*20/2,.18*20**2],
    ['직류 18 V 전원',18/7,18/7*4/12,18/7*4],
    ['이상적인 직류 12',12**2*(1/6+1/3),12/3,.5],
    ['직류 30 V 전원',30*.8,5*3**2,30/7],
    ['전기저항 12',12/9,12*4,12/4],
    ['이상적인 단상 변압기',220*120/800,20*120/800,33**2/11],
    ['삼상 전동기의 선간',sqrt(3)*2*.8,sqrt(3)*2*.8*.9,sqrt(3)*2000*.8*.1],
    ['직류발전기의 유도',125-.3*20,20**2*.3,9/.3],
    ['동기발전기의 극수',12*600/120,50*120/12,60*120/900],
    ['가로 8 m',Math.ceil(350/40),12*40,10*4000*.5*.6/40],
    ['같은 길이 24',24*3*4*1.1,Math.ceil(316.8/100),24*4],
    ['왕복 저항이',220-.4*15,4/.4,20**2*.4],
    ['변류비 100',20*3.5,30*105,600*2.4],
  ];
  for (const [prefix,...answers] of cases) {
    for (const [i,value] of answers.entries()) {
      const match = forecasts.filter(q=>q.year===2024+i && q.prompt.startsWith(prefix));
      assert.equal(match.length,1,prefix);
      const q = match[0];
      const numbers = q.options.map(o=>parseFloat(o.replace('원래의 ','').replaceAll(',','').replace('−','-')));
      const error = Math.abs(numbers[q.answer]-value);
      assert.ok(error <= Math.max(.000001,Math.abs(value)*.005),q.id+' '+numbers[q.answer]+' vs '+value);
      assert.ok(numbers.every(n=>Number.isNaN(n) || Math.abs(n-value)>=error),q.id);
    }
  }
});

test('2020–2023 practice calculations match independent results for all 14 subjects', () => {
  const {sqrt, PI, log10, ceil, floor} = Math;
  for (let year = 2020; year <= 2023; year++) {
    const k = year - 2018;
    const a = k * 10;
    const b = a / 2;
    const expected = {
      'safety-prevention': [
        1e6*(k+1)/(a*10000), (80*k+120)*1000/(100*k*2000), 1000*(2*k+1)/(250*k),
        (1-(2*k+1)/(4*a-k))*100, (1-4*k/(a+10))*100, a+30-(k+3),
        (k+2)*4-2*3, 100*a/(a+3*a+50), 100*(2+6+k+1)/(40+60+a), ceil((k*a+3)/a)*45,
      ],
      'safety-human': [
        (.7+.04*k)*.95*100, (b/100)**2*100, 100*(1-4/(3*a+4)), Math.log2(2**(k+1)),
        a/8, 10*log10(k*1e7), a*100/k**2, (230+b+15*k-(200+b))/15,
        a*.3, (1-4/(a+20))*100,
      ],
      'safety-machine': [
        a*k*k/2, 4*a*a/2, b/100*160, 12000/a, PI*a/1000*600/60,
        900*(b+10)/60, k/2*.6, a*100*.1**2/2, a/1e4*2e6/1000, a*10*10*6/12/1000,
      ],
      'safety-electric': [
        120/(k*1e6)*1e6, 30**2*k/1000, a*1e-9*2000**2*500, (a+15)/k, b*4,
        (a+35)*.001, (8-(8-b/1000))*1000, k*1e6*3e-6, (a*10)**2/5, 400*a*.001,
      ],
      'safety-chemical': [
        a*200/250, a*360/300, a*100/250, 800*9.8*k/1000, (a*30+100)/(10*a),
        2.4*15*a, k*.001*10000, (1-(k+1)/200)*100, .03*k*1000, a*10*.65,
      ],
      'safety-build': [
        a*3*2, ceil(a*10*1.25/8), 24*(b+10)/100, 12/(a/100*.5), (k+2)/k,
        6*(k+3)/2, 18*k/6, ceil((a+1)/4)+1, a/(2*Math.cos(PI/3)), 100*(2*a)/500,
      ],
      'ee-field': [
        9e9*2e-6*k*1e-6/.3**2, 9e9*k*1e-9/.2, 8.85*a/1e4/.001, a*3*Math.cos(PI/3),
        k*PI/(2*PI*.1), .4*5*b/100, a*10*.002/.1, a*4**2/2, k/1000*600, 3e8/sqrt(k*k)/1e8,
      ],
      'ee-power': [
        sqrt(3)*22000*a*.8/1000, 3*a*a*.4, a*10*.6/.8, k/.05, 2*.15*a,
        9.8*5*a*.8, (a*12+60)/24/a*100, 8*100/a, 10*(5*a)**2/(8*5000), (a-1.2)/a*100,
      ],
      'ee-machines': [
        (1800-(1800-18*k))/18, 60*(k+1)/100, a*1000*.03, 220-a*.4, 4*.01*100*k*1500/120,
        a*sqrt(100/400), 120/(200*k)*100, 120*50/(2*k), 4*k/200*100, 4.44*50*100*k*.005,
      ],
      'ee-control': [
        45/(3+6*k), (a/2)**2/(k+1), 1/(1+5/a), 1/(a/2), 3*k, 2*k/(2*sqrt(100)),
        20*log10(a/2), a/20, 3*(380/sqrt(3))**2/a, 1000/a,
      ],
      'ee-install': [
        .018*2*a/10, sqrt(3)*a*(.1*.8+.05*.6), .6*a+.8*15, 1+a/60, a*720/(30*24),
        8*(a*5/5)*60, (k+2)*2/.8, a*(.75-.25), a*90/60, 4000*a*.5*.8/100,
      ],
      'ec-theory': [
        48/(k+6+8), a/10+a/20, 36*3/(3+k+4), a/2, k*k*4*30,
        a*12, .2*k*k/2, 1/(k/1000), sqrt(a*a/2), Math.hypot(3*k,4*k),
      ],
      'ec-machines': [
        220*100*k/1000, 10*a/200, 50+100*k*.5**2, (a-2)/a*100, 12*a/10, 230-.5*a,
        2*k*1200/120, 1800*(1-k/100), a*sqrt(3), 2*(a+30),
      ],
      'ec-install': [
        20*a*5*30/1000, 440*k/220, 3*(a+2*.5), ceil(56/floor(100/(k+1))), a/2+1,
        12*(k+2)/300*100, 220-a*.2, 3000/a, 900/(k*k), a*10/1000,
      ],
    };
    for (const [subject, values] of Object.entries(expected)) {
      const paper = forecasts.filter(q => q.subjectId === subject && q.year === year);
      assert.equal(values.length, 10);
      values.forEach((value, i) => {
        const q = paper[2*i+1];
        const matches = q.options.map(option => Math.abs(parseFloat(option)-value) <= .00050001);
        assert.deepEqual(matches, q.options.map((_, index) => index === q.answer), q.id);
        assert.ok(q.explanation.includes(q.options[q.answer]), q.id);
      });
    }
  }
});
