// Render data, never executable HTML or HWP commands. Native MathML is offline.
const escape = value => String(value ?? '').replace(/[&<>"']/g, c => `&#${c.charCodeAt(0)};`);
const leaves = new Set(['mi', 'mn', 'mo']);
const arity = {mrow:null, mfrac:2, msqrt:1, msub:2, msup:2, munder:2, mroot:2, mbold:1};
export function renderMath(tree, label = '') {
  let count = 0;
  function node(value, depth = 0) {
    if (++count > 500 || depth > 20 || !Array.isArray(value)) throw Error('잘못된 수식');
    const [tag, ...children] = value;
    if (leaves.has(tag) && children.length === 1 && typeof children[0] === 'string') return `<${tag}${tag==='mo'&&children[0]==='_'?' stretchy="true"':''}>${escape(children[0])}</${tag}>`;
    if (!Object.hasOwn(arity, tag) || (arity[tag] !== null && children.length !== arity[tag])) throw Error('지원하지 않는 수식');
    if (tag === 'mbold') return `<mstyle mathvariant="bold">${node(children[0],depth+1)}</mstyle>`;
    return `<${tag}${tag==='munder'?' accentunder="true"':''}>${children.map(child => node(child, depth + 1)).join('')}</${tag}>`;
  }
  return `<math xmlns="http://www.w3.org/1998/Math/MathML" class="inline-math" display="inline" aria-label="${escape(label)}">${node(tree)}</math>`;
}
