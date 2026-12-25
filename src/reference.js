// The four meanings are in the printed option order.
const meanings = {
  n51:'통화|신분증|보험|수하물',n52:'빼앗다|알리다|고발하다|치료하다',
  l51:'영양을 공급하다|근절하다|증식하다|발견하다',l52:'겸손|진실함|검소함|시간 엄수',
  n41:'별개의|왜곡된|서로 관련된|독립적인',n42:'소비된|숨겨진|투자된|전달된',
  n43:'달래다|반박하다|깨우치다|동화시키다',n44:'식별하다|불만스럽게 하다|강조하다|과소평가하다',
  n45:'불안했다|운이 좋았다|평판이 좋았다|용기가 있었다',
  n21:'해결하다|만들다|모방하다|널리 알리다',n22:'숨겨진|호화로운|비어 있는|단단한',
  n23:'흡족했다|몹시 놀랐다|아주 침착해졌다|몹시 화가 났다',n24:'기술자|대응물|연결망|모의실험',
  n25:'다시 익히다|끝까지 듣다|옹호하다|해고하다',
  l21:'강한|적응력 있는|정직한|열정적인',l22:'달라지다|감소하다|확대하다|포함하다',
  l23:'위험에 처한|~에도 불구하고|~에 찬성하여|~의 관점에서',l24:'~로 변하다|다시 시작하다|참다|다 써버리다',
  n31:'참견하는|가까운|외향적인|사려 깊은',n32:'빠른|끊임없는|중요한|간헐적인',
  n33:'상세히 설명하다|풀어주다|수정하다|중단하다',n34:'받아들이다|보고하다|연기하다|발표하다',
  l31:'필수의|뒤이은|진보한|추가의',l32:'자선|겸손|대담함|예의',
  l33:'길러진|조언받은|관찰된|통제된',l34:'폐지된|동의한|비판받은|정당화된',
  l35:'기만|유연성|경쟁|투명성',
  l41:'부드럽게|명백히|아주 조금|알아볼 수 없게',l42:'씻긴|약해진|연결된|발효된',
  l43:'제외된|지지받은|제출된|승인된',l44:'드러내다|관찰하다|믿다|소유하다',
  l45:'무시하다|용서하다|촉진하다|과장하다',
  n61:'비인도적인|거주 가능한|취약한|불모의',n62:'사소한|지루한|시선을 끄는|단조로운',
  l61:'악화되는|개선되는|회복하는|전진하는',l62:'신중하게|공개적으로|큰소리로|겉으로'
};
const oldOptions = [
  'solve|create|imitate|publicize','hidden|luxurious|empty|solid',
  'was very satisfied|was very surprised|became extremely calm|became extremely angry',
  'technician|equivalent|network|simulation','brush up on|hear out|stick up for|lay off'
];
export function vocabulary(q) {
  if(q.vocabulary)return q.vocabulary;
  if (q.subjectId!=='english'||q.year<2022||q.kind!=='official'||!q.text||q.id.startsWith('added-')||!['national','local'].includes(q.examType)) return [];
  const key=q.examType[0]+(q.year%10)+q.number;
  const gloss=meanings[key]?.split('|');
  if(!gloss)return [];
  const words=key.startsWith('n2')?oldOptions[q.number-1].split('|'):q.text.split(/[①②③④]/).slice(1);
  return words.map((word,i)=>({word:word.trim(),meaning:gloss[i]}));
}

export const grammar = [
  ['보어와 부사어','되다·아니다 앞에서 주어를 보충하는 말은 보어입니다. “물이 얼음이 되었다”의 얼음이가 그 예입니다.'],
  ['규칙과 불규칙 활용','어간 끝 ㄷ이 모음 앞에서 ㄹ로 바뀌는 듣다→들어와 그대로인 굳다→굳어를 비교하세요.'],
  ['음운 변동','색연필 → 색년필 → [생년필]. ㄴ이 첨가된 뒤 받침 ㄱ이 뒤의 ㄴ을 만나 ㅇ으로 바뀝니다.'],
  ['형태소','먹다의 먹-은 단독으로 쓰지 못하는 의존 형태소이면서 어휘 의미를 가진 실질 형태소입니다.'],
  ['띄어쓰기','성을 이름과 붙여 쓰는 것이 원칙입니다. 경계가 모호하면 성과 이름을 띄어 구별할 수 있습니다.'],
  ['사이시옷','아랫집은 두 고유어의 결합입니다. 한자어끼리의 결합은 원칙적으로 쓰지 않지만 전셋방 등은 예외입니다.'],
  ['대등한 문장 구조','명사구와 동사구를 뒤섞지 말고 “편의를 높이고 불편을 줄인다”처럼 대등한 구조로 연결합니다.'],
  ['다의어와 동음이의어','뜻 사이에 연결이 있는지 살펴보세요. 먹는 배와 타는 배는 뜻의 관련성이 없는 동음이의어입니다.']
];
export const cases = [
  ['전입신고','실제로 생활 근거를 옮기는지 심사합니다. 지자체의 재정 부담을 이유로 거절할 수 없습니다.','주민등록법','전입신고'],
  ['신뢰보호','건축이 가능하다는 민원 회신이 개발부담금 면제 약속까지 의미하지는 않습니다. 견해표명의 범위를 구별하세요.','행정기본법','개발부담금'],
  ['대집행','건물 철거와 달리 점유를 옮기는 인도의무는 다른 사람이 대신 이행하기 어렵습니다.','행정대집행법','대집행'],
  ['재결과 보상금','수용 자체와 보상액을 구분하세요. 보상금 증액을 구하는 토지소유자는 사업시행자를 상대로 소송합니다.','공익사업을 위한 토지 등의 취득 및 보상에 관한 법률','손실보상'],
  ['처분의 하자','하자가 중대해도 객관적 명백성이 없으면 통상 취소사유입니다. 법률 해석상 다툼이 있는 과세가 예입니다.','행정소송법','무효'],
  ['정보공개','공개 거부를 다투기 위해 정보와의 직접적 이해관계까지 증명할 필요는 없습니다.','공공기관의 정보공개에 관한 법률','정보공개']
];

// Rotate the bank daily and bring back expressions from wrong answers first.
export function dailyWords(pool, progress, today) {
  const words = pool.flatMap(q=>vocabulary(q).map(v=>({...v,id:q.id})));
  if (!words.length) return [];
  const offset = Math.floor(Date.parse(today)/86400000)*31 % words.length;
  const priority = ({id}) => {
    const p=progress[id];
    return !p ? 2 : !p.correct ? 0 : p.confidence!=='sure' ? 1 : 3;
  };
  const ordered = words.slice(offset).concat(words.slice(0,offset)).sort((a,b)=>priority(a)-priority(b));
  const seen = new Set();
  return ordered.filter(({word})=>{
    const key=word.toLowerCase();
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  }).slice(0,30);
}
