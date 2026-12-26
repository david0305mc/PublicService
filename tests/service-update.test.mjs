import test from'node:test';import assert from'node:assert/strict';import{JSDOM}from'jsdom';import{watchServiceUpdate}from'../src/service-update.js';
test('activated update waits for explicit apply and first install never interrupts study',()=>{
 const dom=new JSDOM('<body><main>active question</main></body>'),{document,Event,EventTarget}=dom.window;
 const worker=new EventTarget();worker.controller=null;let applied=0;watchServiceUpdate(worker,document,()=>applied++);
 worker.controller={id:1};worker.dispatchEvent(new Event('controllerchange'));assert.equal(document.querySelector('#content-update'),null);
 worker.controller={id:2};worker.dispatchEvent(new Event('controllerchange'));assert.equal(applied,0);assert.equal(document.querySelector('main').textContent,'active question');
 worker.dispatchEvent(new Event('controllerchange'));assert.equal(document.querySelectorAll('#content-update').length,1);
 document.querySelector('#content-update button').click();assert.equal(applied,1);
 document.querySelector('#content-update button:last-child').click();assert.equal(document.querySelector('#content-update'),null);
});
