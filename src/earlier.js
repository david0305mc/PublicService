import { earlierPapers } from './earlier-papers.js';

const notice = id => 'https://gongmuwon.gosi.kr/oprut/EvmArPrblmCransGdDtl.do?bbsId=BBSMSTR_000000000138&pstId='+id;

export const earlierQuestions = earlierPapers.flatMap(paper=>{
  const {exam,subjectId,examDate,answerPublished,booklet,answerPage,questionPost,answerPost,items}=paper;
  const [examType,edition]=exam.split('-');
  const year=Number(edition.slice(0,4));
  const extra=edition.endsWith('extra');
  const examName=(examType==='national'?'국가직':'지방직')+' 9급'+(extra?' 추가선발':'');
  const path='/exams/'+exam+'-'+subjectId;
  const answerFile=paper.educationOffice?path:'/exams/'+exam;
  return items.map(([page,printed,unit,text,explanation],i)=>{
    const number=i+1;
    const accepted=Array.isArray(printed)?printed.map(v=>v-1):null;
    const stem=text.replace(/^※\s*/,'').replace(/\[문[^\]]*\]\s*/,' ').replace(/(^|\s)문\s*\d+\.\s*/,' ').split(/[?①\n]/)[0].trim();
    return {
      id:`official-${edition}-${examType}-${subjectId}-${String(number).padStart(2,'0')}`,
      examId:`${examType}-9-${edition}`,examName,examType,examDate,year,subjectId,unit,booklet,number,page,
      edition, kind:'official',source:'인사혁신처',sourceUrl:notice(questionPost),answerSourceUrl:notice(answerPost),answerPublished,
      prompt:stem.slice(0,110)+(stem.length>110?'…':text.includes(stem+'?')?'?':''),text,
      options:['①','②','③','④'],image:path+'-'+number+'.webp',questionPdf:path+'.pdf',
      answerPdf:answerFile+'-answers.pdf#page='+answerPage,
      answer:printed===null?null:accepted?accepted[0]:printed-1,
      ...(accepted?{acceptedAnswers:accepted}:{}),...(printed===null?{voided:true}:{}),
      explanation, choiceNotes:[]
    };
  });
});
