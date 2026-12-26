import {androidDownloads} from './src/download-server.js';

function response(body, status = 200) {
  return Response.json(body, {status, headers:{'Cache-Control':'private, no-store'}});
}

const safeId=value=>typeof value==='string' && /^[a-z0-9-]{1,110}$/.test(value);
const line=(v,n=200)=>typeof v==='string' && v.trim().length>0 && v.length<=n;
const date=v=>typeof v==='string' && /^\d{4}-\d\d-\d\d$/.test(v) && !isNaN(Date.parse(v));
const web=v=>{
  try {return line(v,1000) && new URL(v).protocol==='https:' && !/["'<>\s]/.test(v);}
  catch {return false;}
};
const answers=(v,count=4)=>Number.isInteger(v)&&v>=0&&v<count;
const tags=v=>line(v,70) && !/["<>&]/.test(v);
function questionData(data,original) {
  const {explanation,choiceNotes,unit,review}=data;
  if(!tags(unit)||!line(explanation,6000)||!Array.isArray(choiceNotes)||
     (choiceNotes.length!==(original?.options?.length||(['hann','realtor-stage1'].includes(data.examType)?5:4)) && !(original?.choiceNotes?.length===0 && choiceNotes.length===0))||
     !choiceNotes.every(v=>line(v,3000))) throw Error('invalid');
  let q=original;
  if(!q) {
    const {subjectId,examType,examName,year,examDate,booklet,number,sourceUrl,answerSourceUrl,
      options,prompt,answer,answerPublished,source,license,id,examId}=data;
    if(!safeId(id)||!id.startsWith('added-')|| !safeId(examId)|| !safeId(subjectId)||!safeId(examType)||
       !tags(examName)||!(tags(booklet)||(examType==='realtor-stage1'&&(booklet===''||booklet==null)))||!Number.isInteger(number)||number<1||number>200||
       !Number.isInteger(year)||year<2013||year>2100||!date(examDate)||Number(examDate.slice(0,4))!==year||
       !web(sourceUrl)||!web(answerSourceUrl)||!date(answerPublished)||!tags(source)||!line(license,500)||
       !Array.isArray(options)||options.length!==(['hann','realtor-stage1'].includes(examType)?5:4)||!options.every(o=>line(o,4000))||
       !line(prompt,18000)||!answers(answer,options.length)) throw Error('invalid');
    if(examType==='realtor-stage1'&&(!['realtor-realty','realtor-civil'].includes(subjectId)||number>80||(subjectId==='realtor-realty'?number>40:number<41)))throw Error('invalid');
    q={id,subjectId,examType,examName,year,examDate,booklet,number,sourceUrl,answerSourceUrl,options,
      prompt,answer,answerPublished,source,license,examId,...(examType==='hann'?{programId:'hann',profileId:'hann-advanced',points:data.points}:{}),...(examType==='realtor-stage1'?{programId:'realtor',profileId:'realtor-stage1',subjectNumber:subjectId==='realtor-civil'?number-40:number}:{}),kind:'official',questionPdf:sourceUrl,answerPdf:answerSourceUrl,page:1};
  }
  if(q.profileId==='hann-advanced'&&![1,2,3].includes(q.points))throw Error('invalid');
  let current=null;
  if(review) {
    if(q.voided||!date(review.checked)||!web(review.url)||!line(review.basis,4000)||
        !(answers(review.answer,q.options.length)||review.answer===null)) throw Error('invalid');
    current={answer:review.answer,checked:review.checked,basis:review.basis,url:review.url};
  }
  return {...q,unit,explanation,choiceNotes,review:current};
}

async function library(request,env,url,owner) {
  const path=url.pathname;
  const email=request.headers.get('oai-authenticated-user-email');
  const admin=!!(owner&&email&&env.STUDY_ADMIN_EMAIL&&email.toLowerCase()===env.STUDY_ADMIN_EMAIL.trim().toLowerCase());
  const db=env.DB;
  const limit=40;
  if(path==='/api/library' && request.method==='GET') {
    const cursor=url.searchParams.get('after')||'';
    const {results}=await db.prepare(`SELECT v.record,v.revision,v.question_id FROM question_versions v
      WHERE v.question_id>? AND v.revision>0 AND v.revision=(SELECT MAX(revision) FROM question_versions WHERE question_id=v.question_id)
      ORDER BY v.question_id LIMIT ?`).bind(cursor,limit).all();
    return response({admin,rows:results.map(r=>({...JSON.parse(r.record),revision:r.revision})),
      after:results.length===limit?results.at(-1).question_id:''});
  }
  if(!owner) return response({},401);
  if(path!=='/api/report'&&!admin) return response({},403);
  if(request.method==='GET' && admin) {
    if(path==='/api/admin/history') {
      const {results}=await db.prepare('SELECT revision,reason,created,record FROM question_versions WHERE question_id=? ORDER BY revision DESC LIMIT 40').bind(url.searchParams.get('id')||'').all();
      return response(results.map(r=>({...r,record:JSON.parse(r.record)})));
    }
    if(path==='/api/admin/reports') {
      const {results}=await db.prepare('SELECT id,question_id,message,created,resolved,response FROM reports ORDER BY resolved IS NULL DESC, id DESC LIMIT 200').all();
      return response(results);
    }
  }
  if(request.method!=='POST') return response({},405);
  if(request.headers.get('origin')!==url.origin||request.headers.get('content-type')!=='application/json') return response({},403);
  const text=await request.text();
  if(text.length>600000) return response({},413);
  let body;
  try {body=JSON.parse(text);} catch {return response({},400);}
  if(!body || typeof body!=='object') return response({},400);
  if(path==='/api/report') {
    if(!safeId(body.id)||!line(body.message,1500)) return response({},400);
    const written=await db.prepare(`INSERT INTO reports(question_id,reporter,message) SELECT ?,?,?
      WHERE (SELECT count(*) FROM reports WHERE reporter=? AND created>datetime('now','-1 hour'))<30`)
      .bind(body.id,owner,body.message.trim(),owner).run();
    return response({},written.meta.changes?201:429);
  }
  if(path==='/api/admin/resolve') {
    if(!Number.isInteger(body.id)||!line(body.message,1500)) return response({},400);
    const change=await db.prepare('UPDATE reports SET resolved=CURRENT_TIMESTAMP,response=? WHERE id=? AND resolved IS NULL').bind(body.message,body.id).run();
    return response({},change.meta.changes?200:409);
  }
  if(path==='/api/admin/seed') {
    // Immutable baseline from this deployment. Never accept client-supplied baseline rows.
    if(!Number.isInteger(body.page)||body.page<0||body.page>9999) return response({},400);
    const asset=await env.ASSETS.fetch(new Request(new URL('/catalog/'+body.page+'.json',url)));
    if(!asset.ok) return response({},404);
    let rows=await asset.json();
    // New catalog pages point to the same immutable subject/year files used
    // by learners. Older array pages remain compatible during rollout.
    if(!Array.isArray(rows)){
      if(!rows||!/^\/content\/[a-z-]+\/(?:\d{4}|samples)\/[a-f0-9]{16}\.json$/.test(rows.chunk||''))return response({},400);
      const chunk=await env.ASSETS.fetch(new Request(new URL(rows.chunk,url)));
      if(!chunk.ok)return response({},404);rows=await chunk.json();
    }
    if(!Array.isArray(rows)||rows.length>100)return response({},400);
    const saved=await db.batch(rows.map(q=>db.prepare(`INSERT OR IGNORE INTO question_versions
      (question_id,revision,subject,exam,year,unit,record,reason) VALUES (?,0,?,?,?,?,?,?)`)
      .bind(q.id,q.subjectId,q.examType||'sample',q.year,q.unit,JSON.stringify(q),'기본 문항 등록')));
    return response({count:saved.filter(r=>r.meta.changes).length});
  }
  if(path==='/api/admin/save') {
    if(!line(body.reason,400)||body.verified!==true||!Array.isArray(body.items)||!body.items.length||body.items.length>40)
      return response({},400);
    const writes=[];
    for(const item of body.items) {
      if(!item || !safeId(item.id)) return response({},400);
      const row=await db.prepare('SELECT revision,record FROM question_versions WHERE question_id=? ORDER BY revision DESC LIMIT 1').bind(item.id).first();
      if((row?.revision??-1)!==item.revision) return response({},409);
      let q;
      try {q=questionData(item,row?JSON.parse(row.record):null);} catch {return response({},400);}
      const revision=item.revision+1;
      writes.push(db.prepare(`INSERT INTO question_versions
        (question_id,revision,subject,exam,year,unit,record,reason) VALUES (?,?,?,?,?,?,?,?)`)
        .bind(q.id,Math.max(1,revision),q.subjectId,q.examType||'sample',q.year,q.unit,JSON.stringify(q),body.reason));
    }
    try {await db.batch(writes);} catch(e) {
      if(/unique|constraint/i.test(e.message))return response({},409);
      throw e;
    }
    return response({count:writes.length});
  }
  return response({},404);
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname.startsWith('/downloads/') || ['/api/android-release','/api/admin/android-release'].includes(url.pathname)) {
      return androidDownloads(request, env);
    }
    if (!url.pathname.startsWith('/api/')) return env.ASSETS.fetch(request);
    const owner = request.headers.get('oai-authenticated-user-id');
    if (url.pathname!=='/api/progress') return library(request,env,url,owner);
    if (!owner) return response({error:'login'},401);
    // Echo a site-scoped account tag. Compare it again on write in case the
    // visitor signed into a different account between the read and the PUT.
    const account = Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(owner))),
      byte=>byte.toString(16).padStart(2,'0')).join('');
    if (request.method === 'GET') {
      const row = await env.DB.prepare('SELECT revision, updated, payload FROM study_progress WHERE owner = ?').bind(owner).first();
      return response(row ? {account,revision:row.revision, updated:row.updated, state:JSON.parse(row.payload)} : {account,revision:0});
    }
    if (request.method !== 'PUT') return response({},405);
    if (request.headers.get('origin') !== url.origin || request.headers.get('content-type') !== 'application/json') return response({},403);
    const data = await request.json().catch(()=>null);
    if (!data || !Number.isSafeInteger(data.revision) || data.revision<0 || data.state?.version!==1 ||
        !Array.isArray(data.state.attempts) || !data.state.progress || !data.state.settings) return response({},400);
    if (data.account!==account) return response({},403);
    const payload = JSON.stringify(data.state);
    if (new TextEncoder().encode(payload).length>1800000) return response({},413);
    const updated = new Date().toISOString();
    const result = data.revision===0
      ? await env.DB.prepare('INSERT OR IGNORE INTO study_progress(owner,revision,updated,payload) VALUES (?,1,?,?)').bind(owner,updated,payload).run()
      : await env.DB.prepare('UPDATE study_progress SET revision=revision+1,updated=?,payload=? WHERE owner=? AND revision=?').bind(updated,payload,owner,data.revision).run();
    return result.meta.changes === 1 ? response({updated,revision:data.revision+1}) : response({},409);
  }
};
