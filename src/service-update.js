// Ask for a page refresh only after a replacement worker has activated. Never
// reload during an answer or clear the user's in-progress learning records.
export function watchServiceUpdate(worker,document,onApply){
  let previous=worker.controller;
  worker.addEventListener('controllerchange',()=>{
    const replaced=Boolean(previous)&&previous!==worker.controller;previous=worker.controller;
    if(!replaced||document.getElementById('content-update'))return;
    const panel=document.createElement('aside');panel.id='content-update';panel.className='content-update';panel.setAttribute('role','status');
    const message=document.createElement('span');message.textContent='새 학습 자료가 준비됐어요.';
    const apply=document.createElement('button');apply.type='button';apply.textContent='저장하고 적용';apply.addEventListener('click',onApply);
    const later=document.createElement('button');later.type='button';later.textContent='나중에';later.addEventListener('click',()=>panel.remove());
    panel.append(message,apply,later);document.body.append(panel);
  });
}
