// PDF reading order is not guaranteed. Keep uncertain rows in the draft and
// always require manual source/answer verification before publication.
export function extractRows(text) {
  const starts=[...text.matchAll(/(?:^|\n)\s*(?:문\s*)?(\d{1,3})\s*[.)]\s*/gu)];
  return starts.map((m,index)=>{
    const body=text.slice(m.index+m[0].length,starts[index+1]?.index).trim();
    const [prompt,...options]=body.split(/[①②③④⑤]/).map(s=>s.trim());
    return {number:Number(m[1]),prompt,options,answer:null,unit:'',explanation:'',choiceNotes:options.map(()=>'')};
  });
}
export function readKey(text,optionCount=4) {
  if(![4,5].includes(optionCount)||!new RegExp('^[1-'+optionCount+'\\s,]+$').test(text)) return [];
  return text.replace(/[\s,]/g,'').split('').map(n=>Number(n)-1);
}
export async function pdfText(file) {
  const pdf=await import('/vendor/pdf.min.mjs');
  pdf.GlobalWorkerOptions.workerSrc='/vendor/pdf.worker.min.mjs';
  const doc=await pdf.getDocument({data:await file.arrayBuffer(),isEvalSupported:false}).promise;
  try {
    const pages=[];
    for(let page=1;page<=doc.numPages;page++){
      const p=await doc.getPage(page);
      const {items}=await p.getTextContent();
      pages.push(items.map(item=>item.str+(item.hasEOL?'\n':' ')).join(''));
    }
    return pages.join('\n');
  } finally { await doc.destroy(); }
}
