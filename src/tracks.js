// Exam names denote a source. A track may use only a subset of the source's subjects.
export const exams={
  national:'국가직 9급',local:'지방직 9급',national7:'국가직 7급',local7:'지방직 7급',
  court:'법원직 9급',assembly:'국회직 8급',police1:'경찰 순경 1차',police2:'경찰 순경 2차',
  fire:'소방 공채',firecareer:'소방 경채',fireofficer:'소방간부',military9:'군무원 9급',
  military7:'군무원 7급',post:'계리직 9급',example:'인사혁신처 예시문제'
};
const extra={
  education:'교육학개론',tax:'세법개론',accounting:'회계학',welfare:'사회복지학개론',customs:'관세법개론',
  corrections:'교정학개론',criminal:'형법',procedure:'형사소송법',procedureintro:'형사소송법개론',international:'국제법개론',
  computer:'컴퓨터일반',security:'정보보호론',mechanics:'응용역학개론',civil:'토목설계',construction:'건축계획',
  structure:'건축구조',crop:'재배학개론',food:'식용작물',forest:'조림',management:'임업경영',
  chemistry:'화학',engineering:'환경공학개론',publichealth:'공중보건',health:'보건행정',
  constitution:'헌법',economics:'경제학',finance:'재정학',labor:'노동법',business:'경영학',statistics:'통계학',
  internationalfull:'국제법',politics:'국제정치학',civillaw:'민법',civilprocedure:'민사소송법',
  police:'경찰학',criminalintegrated:'형사법',firetheory:'소방학개론',firerules:'소방관계법규',emergency:'응급처치학개론',
  postal:'우편일반',savings:'예금일반',insurance:'보험일반',computing:'컴퓨터일반 및 기초영어',
  history:'한국사',audit:'회계학(감사)',taxfull:'세법',customsfull:'관세법',correctionfull:'교정학',
  publiclaw:'행정법',publicadmin:'행정학',publicfinance:'지방재정론',regional:'지방자치론',science:'자연과학개론',
  physics:'물리학개론',electrical:'전기이론',machines:'전기기기',machine:'기계일반',design:'기계설계',biology:'생물',network:'네트워크 보안'
};
export const otherSubjects=Object.entries(extra).map(([id,name])=>({id,name,short:name[0],icon:'book',description:'전문 과목',tint:'#eaf5ef',color:'#187767'}));
const nine={
  'education-admin':['교육행정','law education'],tax:['세무','tax accounting'],welfare:['사회복지','law welfare'],
  customs:['관세','customs accounting'],corrections:['교정','corrections procedureintro'],prosecution:['검찰','criminal procedure'],
  migration:['출입국관리','law international'],computer:['전산개발','computer security'],civil:['일반토목','mechanics civil'],
  building:['건축','construction structure'],farmer:['농업','crop food'],forest:['산림자원','forest management'],
  environment:['일반환경','chemistry engineering'],health:['보건','publichealth health'],electric:['전기','electrical machines'],
  machine:['일반기계','machine design']
};
const seven={
  admin:['일반행정','constitution publiclaw publicadmin economics'],finance:['재경','constitution publiclaw economics finance'],
  tax:['세무','constitution taxfull accounting economics'],customs:['관세','constitution publiclaw customsfull internationalfull'],
  audit:['감사','constitution publiclaw accounting business'],foreign:['외무영사','constitution internationalfull politics'],
  labor:['고용노동','constitution labor publiclaw economics'],prosecution:['검찰','constitution criminal procedure publiclaw'],
  correction:['교정','constitution correctionfull criminal procedure'],legal:['법무행정','constitution publiclaw civillaw civilprocedure']
};
export const otherTracks=[
  ...Object.entries(nine).map(([id,[name,ids]])=>({id:id+'-9',grade:'9급',name,subjectIds:['korean','english',...ids.split(' ')],available:true})),
  ...Object.entries(seven).map(([id,[name,ids]])=>({id:id+'-7',grade:'국가직 7급',name,source:'national7',subjectIds:ids.split(' ')})),
  ...[
    ['local7','일반행정','korean constitution publiclaw publicadmin regional'],['court','법원사무','korean english constitution history civillaw civilprocedure criminal procedure'],
    ['assembly','일반행정','korean english constitution publiclaw publicadmin economics'],
    ['police1','순경','constitution criminalintegrated police'],['police2','순경','constitution criminalintegrated police'],
    ['fire','소방','firetheory firerules law'],['firecareer','구급','firetheory emergency'],['fireofficer','인문사회','constitution publiclaw firetheory'],
    ['military9','행정','korean publiclaw publicadmin'],['military7','행정','korean publiclaw publicadmin economics'],
    ['post','계리','postal savings insurance computing']
  ].map(([source,name,ids])=>({id:source,source,grade:exams[source],name,subjectIds:ids.split(' ')}))
];
export function availableFor(track,q,includeOther=false,commonUnits=new Set()) {
  if(!track.subjectIds.includes(q.subjectId)) return false;
  const native=track.source?[track.source]:['national','local','example'];
  if(native.includes(q.examType))return true;
  if(q.kind==='sample')return !track.source;
  if(!includeOther)return false;
  if(q.examType?.endsWith('7')&&!track.source?.endsWith('7'))return commonUnits.has(q.subjectId+':'+q.unit);
  return true;
}
