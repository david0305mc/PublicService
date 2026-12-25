import {QUESTIONS} from '../src/data.js';
import korean from '../src/notes-korean.js';
import english from '../src/notes-english.js';
import law from '../src/notes-law.js';
import admin from '../src/notes-admin.js';

export const notes = {...korean, ...english, ...law, ...admin, ...Object.fromEntries(QUESTIONS.filter(q=>q.choiceNotes).map(q=>[q.id,q.choiceNotes]))};

const laws = [
  ['행정기본법', /신뢰보호|제재처분|일반원칙|비례원칙|자기구속|이행강제금|처분재심사|행정효력|취소철회/],
  ['행정소송법', /소송|제소기간|원고적격|피고적격|사정판결|처분성|집행정지|재판관할/],
  ['행정절차법', /행정절차|청문|공청회|송달|행정지도|이유제시/],
  ['국가배상법', /영조물|국가배상/], ['행정대집행법', /대집행/],
  ['공공기관의 정보공개에 관한 법률', /정보공개/],
  ['공익사업을 위한 토지 등의 취득 및 보상에 관한 법률', /수용|손실보상/],
  ['국가재정법', /예산|국가결산|예비타당성|기금/],
  ['지방자치법', /지방자치단체|지방의회/], ['공직자윤리법', /재산등록/],
  ['국가공무원법', /공무원|징계/], ['정부조직법',/정부조직|기획재정부장관/],
  ...['행정심판법','행정조사기본법','질서위반행위규제법','지방공무원법','지방교부세법','지방공기업법','지방재정법','공직자의 이해충돌 방지법','전자정부법','건축법','국가회계법','개인정보 보호법','주민등록법','국유재산법','헌법'].map(law=>[law,null])
];

export function legalContext(q) {
  if (!['law','admin','publiclaw','publicadmin'].includes(q.subjectId)) return null;
  const text = [q.unit,q.prompt,q.text,...q.options].join(' ').replace(/\s/g,'');
  const explicit = laws.filter(([name])=>text.includes(name.replace(/\s/g,'')));
  const inferred = laws.filter(([,match])=>match?.test(text));
  const links = [...new Set([...explicit,...inferred].map(([name])=>name))].slice(0,3);
  if (q.subjectId==='law' && !links.length) links.push('행정기본법');
  const updated = q.year<2026 && text.includes('기획재정부장관');
  if (!links.length && !updated) return null;
  return {links,updated};
}
