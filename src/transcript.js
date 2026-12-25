import {underlines} from './text-marks.js';
import {renderQuestionText} from './media.js';

// q.prompt is a shortened index entry on transcribed papers. The full passage,
// shared directions and choices (including in-sentence choices) live in q.text.
export const hasTranscript = q => q.kind==='official' && Boolean(q.text);

const escapeText = text => text.replace(/[&<>"']/g,c=>'&#'+c.charCodeAt(0)+';');

export function transcript(q, crossed=[]) {
  if (q.content) return '<div class="paper-text structured-paper">' + renderQuestionText(q) +
    '<ol class="paper-choices">' + q.options.map((_, i) => '<li' + (crossed.includes(i) ? ' class="removed"' : '') + '><span>' + '①②③④⑤'[i] + '</span><div>' + renderQuestionText(q, 'option', i) + '</div></li>').join('') + '</ol></div>';
  const t=q.text;
  const ranges=underlines[q.id]||[];
  function section(from,to) {
    let html='',cursor=from;
    for(const [a,b] of ranges){
      if(b<=from || a>=to)continue;
      const first=Math.max(a,from);
      html+=escapeText(t.slice(cursor,first));
      cursor=Math.min(b,to);
      html+='<u>'+escapeText(t.slice(first,cursor))+'</u>';
    }
    return (html+escapeText(t.slice(cursor,to))).trim();
  }

  // Some passages quote numbered statutes or dictionary definitions.
  // Only the last four markers can be the actual answer row.
  const markers=[...t.matchAll(/[①②③④]/g)].slice(-4);
  const numbered=markers.map(m=>m[0]).join('')==='①②③④';
  const end=numbered?markers[0].index:t.length;
  const intro=t.slice(0,end);
  const split=intro.match(/\n|[?？](?=\s|$)/);
  const titleEnd=split && split.index<180?split.index+1:0;
  const title=titleEnd?'<strong class="paper-stem">'+section(0,titleEnd)+'</strong>':'';
  const inText=numbered && (/\(\s*$/.test(intro) ||
    (/흐름|밑줄 친 부분 중|어법상/.test(intro.slice(0,120)) && end>90 && q.subjectId==='english'));
  let body=section(titleEnd,inText?t.length:end);
  if(body)body='<div class="paper-passage">'+body+'</div>';
  if(numbered&&!inText){
    const rows=markers.map((m,i)=>{
      const value=section(m.index+1,markers[i+1]?.index??t.length);
      return '<li'+(crossed.includes(i)?' class="removed"':'')+'><span>'+m[0]+'</span><span>'+value+'</span></li>';
    });
    body+='<ol class="paper-choices">'+rows.join('')+'</ol>';
  }
  return '<div class="paper-text">'+title+body+'</div>';
}

export function paperLink(q) {
  if (q.content) return '';
  if(hasTranscript(q) && /^https:\/\//.test(q.questionPdf)) {
    try {const url=new URL(q.questionPdf);return '<div class="paper-link">도표·그림·기호 확인 <a href="'+escapeText(url.href)+'" target="_blank" rel="noopener noreferrer">공식 문제 공개 공고 · 원본 '+q.page+'쪽</a></div>';}catch{return '';}
  }
  if(!hasTranscript(q)||!/^\/exams\/[a-z0-9-]+\.pdf$/.test(q.questionPdf)||!Number.isInteger(q.page))return '';
  return '<div class="paper-link">도표·그림·기호 확인 <a href="'+q.questionPdf+'#page='+q.page+
    '" target="_blank" rel="noopener noreferrer">원본 PDF '+q.page+'쪽</a></div>';
}
