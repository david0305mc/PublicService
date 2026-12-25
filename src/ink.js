// Strokes are normalized to the problem bounds. Redraw when a scan loads,
// the tablet rotates, or the reader changes the split-screen width.
let currentMode='scroll';
let observer;
const tools=[['scroll','이동'],['pen','펜'],['marker','형광펜'],['erase','지우개'],['undo','실행 취소'],['clear','전체 지우기']];
export function inkBar(id) {
  return `<div class="ink-tools" role="group" aria-label="문제 필기">${tools.map(([key,label])=>
    `<button type="button" data-tool="${key}" aria-pressed="${key===currentMode}">${label}</button>`).join('')}
    <button class="flag" data-action="report" data-id="${id}">⚑ 오류 제보</button></div>`;
}
export function setupInk(storage,warn) {
  observer?.disconnect();
  const surface=document.querySelector('.ink-area');
  if(!surface)return;
  const key='gongbu:ink:'+surface.dataset.id;
  let paths=[];
  try { paths=JSON.parse(storage.getItem(key)||'[]'); if(!Array.isArray(paths))paths=[]; }catch{paths=[];}
  const canvas=surface.querySelector('canvas');
  const ctx=canvas.getContext('2d');
  let pointer=null;
  let active=null;
  const store=()=>{
    try { storage.setItem(key,JSON.stringify(paths)); }
    catch {warn('기기 저장 공간을 확인하세요. 필기가 저장되지 않았습니다.');}
  };
  function draw() {
    const {width:w,height:h}=canvas;
    ctx.clearRect(0,0,w,h);
    ctx.lineCap='round';ctx.lineJoin='round';
    for (const {mode,points} of paths) {
      ctx.globalCompositeOperation=mode==='erase'?'destination-out':'source-over';
      ctx.strokeStyle=mode==='marker'?'rgba(255,204,0,.45)':'#2962d2';
      ctx.lineWidth=w*(mode==='erase'?.048:mode==='marker'?.032:.004);
      ctx.beginPath();
      points.forEach(([x,y],i)=>i?ctx.lineTo(x*w,y*h):ctx.moveTo(x*w,y*h));
      if(points.length===1) ctx.lineTo(points[0][0]*w+.1,points[0][1]*h+.1);
      ctx.stroke();
    }
  }
  function resize() {
    const ratio=Math.min(devicePixelRatio||1,2);
    canvas.width=Math.round(surface.clientWidth*ratio);
    canvas.height=Math.round(surface.clientHeight*ratio);
    draw();
  }
  observer=new ResizeObserver(resize); observer.observe(surface);
  function modeUpdate(){
    canvas.classList.toggle('inking',currentMode!=='scroll');
    document.querySelectorAll('[data-tool]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.tool===currentMode)));
  }
  document.querySelectorAll('[data-tool]').forEach(button=>button.onclick=()=>{
    const tool=button.dataset.tool;
    if(tool==='undo') paths.pop();
    else if(tool==='clear') {if(confirm('이 문제의 필기를 모두 지울까요?')) paths=[];}
    else currentMode=tool;
    modeUpdate();store();draw();
  });
  function move(e) {
    if(pointer!==e.pointerId||!active)return;
    const r=canvas.getBoundingClientRect();
    const p=[Math.round(10000*(e.clientX-r.left)/r.width)/10000,Math.round(10000*(e.clientY-r.top)/r.height)/10000];
    active.points.push(p); draw();
  }
  canvas.onpointerdown=e=>{
    if(currentMode==='scroll'||pointer!==null||!e.isPrimary)return;
    e.preventDefault();
    pointer=e.pointerId;
    canvas.setPointerCapture(pointer);
    active={mode:e.button===5?'erase':currentMode,points:[]};
    paths.push(active);move(e);
  };
  canvas.onpointermove=move;
  canvas.onpointerup=canvas.onpointercancel=canvas.onlostpointercapture=e=>{
    if(pointer===e.pointerId){pointer=null;active=null;store();}
  };
  modeUpdate();resize();
}
