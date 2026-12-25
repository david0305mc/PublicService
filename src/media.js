const escape = value => String(value ?? '').replace(/[&<>"']/g, c => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#39;' }[c]));
export function validImagePath(value) {
  return typeof value === 'string' && /^images\/(?:[a-z0-9_-]+\/)*[a-z0-9_-]+\.webp$/.test(value);
}
function figure(image) {
  if (!validImagePath(image.path)) return '';
  return `<figure class="question-figure"><button type="button" class="image-expand" data-action="expand-image" data-src="/${escape(image.path)}" data-alt="${escape(image.alt)}" aria-label="${escape(image.alt)} 확대"><img src="/${escape(image.path)}" alt="${escape(image.alt)}" loading="lazy" decoding="async"></button><figcaption>${escape(image.caption || image.alt)} · 눌러서 확대</figcaption></figure>`;
}
// afterParagraph: zero-based paragraph index in prompt or option; text remains text.
export function renderQuestionText(question, target = 'prompt', optionIndex = null) {
  const text = target === 'prompt' ? question.prompt : question.options[optionIndex];
  const paragraphs = String(text).split('\n\n');
  const media = (question.media || []).filter(item => item.target === target && (target !== 'option' || item.optionIndex === optionIndex));
  return paragraphs.map((paragraph, index) => {
    const tag = target === 'prompt' && index === 0 ? 'h1' : 'div';
    const cls = target === 'prompt' ? index === 0 ? 'question-prompt' : 'passage' : 'option-text';
    return `<${tag} class="${cls}">${escape(paragraph).replace(/\n/g, '<br>')}</${tag}>${media.filter(item => item.afterParagraph === index).map(figure).join('')}`;
  }).join('');
}
