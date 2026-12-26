import {renderMath} from './math.js';
const escape = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' }[c]));
export function validImagePath(value) {
  return typeof value === 'string' && /^images\/(?:[a-z0-9_-]+\/)*[a-z0-9_-]+\.webp$/.test(value);
}
function figure(image) {
  if(image.inline && validImagePath(image.path)){
    const h=Math.max(.7,Math.min(5,Number(image.displayHeight)||1.2));
    return `<button type="button" class="equation-source image-expand" data-action="expand-image" data-src="/${escape(image.path)}" data-alt="${escape(image.alt)}" aria-label="${escape(image.alt)} 확대"><img src="/${escape(image.path)}" alt="${escape(image.alt)}" style="height:${h}em" loading="lazy" decoding="async"></button>`;
  }
  if (!validImagePath(image.path)) return '';
  return `<figure class="question-figure"><button type="button" class="image-expand" data-action="expand-image" data-src="/${escape(image.path)}" data-alt="${escape(image.alt)}" aria-label="${escape(image.alt)} 확대"><img src="/${escape(image.path)}" alt="${escape(image.alt)}" loading="lazy" decoding="async"></button><figcaption>${escape(image.caption || image.alt)} · 눌러서 확대</figcaption></figure>`;
}
function sourceTable(token){
  const rows=token.rows;
  if(!Array.isArray(rows)||rows.length<2||rows.some(row=>!Array.isArray(row)||row.length!==rows[0].length||row.some(cell=>typeof cell!=='string')))throw Error('잘못된 원문 표');
  return `<div class="source-table-scroll" tabindex="0"><table class="source-table"><caption>${escape(token.caption)}</caption><tbody>${rows.map((row,r)=>'<tr>'+row.map((cell,c)=>{const header=r===0||c===0;const tag=header?'th':'td';return `<${tag}${header?' scope="'+(r===0?'col':'row')+'"':''}>${escape(cell)}</${tag}>`;}).join('')+'</tr>').join('')}</tbody></table></div>`;
}
// afterParagraph: zero-based paragraph index in prompt or option; text remains text.
export function renderQuestionText(question, target = 'prompt', optionIndex = null) {
  if (question.content) {
    const blocks = target === 'prompt' ? question.content.prompt : question.content.options[optionIndex];
    return blocks.map(block => {
      let leading=true;
      return `<div class="source-paragraph">${block.map(token => {
      if (token.type === 'equation') {leading=false;return (token.layoutSeparatorBefore?escape(token.layoutSeparatorBefore):'')+renderMath(token.math, token.label);}
      if (token.type === 'image') {leading=false;return figure(token);}
      if (token.type === 'table') {leading=false;return sourceTable(token);}
      if (token.type !== 'text') throw Error('지원하지 않는 원문 요소');
      const value=leading?token.text.trimStart():token.text;
      if(value.trim())leading=false;
      let text = escape(value).replace(/\n/g, '<br>');
      if (token.sup) text = `<sup>${text}</sup>`;
      if (token.sub) text = `<sub>${text}</sub>`;
      if (token.underline) text = `<u>${text}</u>`;
      if (token.bold) text = `<b>${text}</b>`;
      return text;
    }).join('')}</div>`;
    }).join('');
  }
  const text = target === 'prompt' ? question.prompt : question.options[optionIndex];
  const paragraphs = String(text).split('\n\n');
  const media = (question.media || []).filter(item => item.target === target && (target !== 'option' || item.optionIndex === optionIndex));
  return paragraphs.map((paragraph, index) => {
    const tag = target === 'prompt' && index === 0 ? 'h1' : 'div';
    const cls = target === 'prompt' ? index === 0 ? 'question-prompt' : 'passage' : 'option-text';
    return `<${tag} class="${cls}">${escape(paragraph).replace(/\n/g, '<br>')}</${tag}>${media.filter(item => item.afterParagraph === index).map(figure).join('')}`;
  }).join('');
}
