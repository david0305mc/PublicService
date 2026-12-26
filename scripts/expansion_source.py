"""Text-only original adapters for explicitly reviewed expansion papers.

No OCR, missing-text reconstruction, image synthesis, or protection bypass.
"""
import copy,re,unicodedata
from collections import Counter
from pathlib import Path
from xml.etree import ElementTree as ET
import fitz
from hwp import extract_hwp
from hwpx import split_questions

def norm(s):return re.sub(r'\s','',unicodedata.normalize('NFKC',s))

def hwp_text(source,root):
    raw=copy.deepcopy(extract_hwp(source,root))
    if raw['imageCandidates']or raw['nativeObjects']or raw['equationCount']or raw['issues']:raise ValueError('HWP text-only adapter requires reviewed text without unresolved objects')
    tree=ET.fromstring((root/'data/staging'/raw['sourceSha256']/'source.xml').read_bytes())
    def tokens(node,depth=0):
        if node.tag in ['Header','Footer']:return []
        if node.tag=='Text':return [dict(type='text',text=node.text or '',charStyle=node.get('charshape-id','0'))]
        if node.tag=='ControlChar':return [dict(type='text',text='\t'if node.get('name')=='TAB'else' ',charStyle=node.get('charshape-id','0'))]
        if node.tag=='GShapeObjectControl':return [] # preamble only; extract_hwp rejects question images above
        if node.tag=='EqEdit':raise ValueError('Non-text HWP object requires a separate reviewed adapter')
        result=[]
        for child in node:result.extend(tokens(child,depth+1))
        if node.tag=='Paragraph'and depth>0:result.append(dict(type='text',text='\n',charStyle='0'))
        return result
    blocks=[]
    for columns in tree.findall('./BodyText/SectionDef/ColumnSet'):
        for p in columns:
            if p.tag=='Paragraph':blocks.append(tokens(p))
    _,questions,issues=split_questions(blocks)
    assert not issues and len(questions)==20
    raw.update(questions=questions,issues=issues)
    return raw

def pdf_text(source,review):
    """Check each reviewed literal against its original PDF question rectangle."""
    assert review.get('figures')==0 and review.get('fullPageVisualSelfChecked')is True
    rows=[];doc=fitz.open(source)
    if doc.needs_pass:raise ValueError('Protected PDF is unsupported')
    for own in review['questions']:
        n=own['number'];page=own['page'];rect=fitz.Rect(own['bounds']);p=doc[page-1];assert rect in p.rect
        original=p.get_text(clip=rect,sort=True)
        pattern=r'^\s*'+str(n)+r'\.\s*';assert re.match(pattern,original),(n,'question heading missing')
        original=re.sub(pattern,'',original,count=1)
        # Some PDF font maps omit law-title corner quotes. The reviewer checks
        # them visually; all remaining literal characters must match exactly.
        literal=own['prompt']+''.join(own['options'])
        if Counter(c for c in original if c in '「」')!=Counter(c for c in literal if c in '「」'):
            assert own.get('legalTitleCornerQuotesVisualSelfChecked')is True,('Unreviewed PDF quote omission',n)
        normalize=lambda s:re.sub('[「」]','',norm(s))
        actual=Counter(normalize(original));labels=Counter(normalize('①②③④'));assert all(actual[k]>=v for k,v in labels.items());actual.subtract(labels)
        expected=Counter(normalize(own['prompt']+''.join(own['options'])))
        assert +actual==expected,('PDF literal mismatch',n,+actual-expected,expected-(+actual))
        normal=normalize(original)
        for i,value in enumerate(own['options']):assert normalize('①②③④'[i]+value)in normal,('PDF option order/text mismatch',n,i+1)
        # Underline only the independently reviewed spans, never inferred terms.
        def marked(text):
            words=own.get('underlines',[]);out=[];cursor=0
            for m in re.finditer('|'.join(re.escape(w)for w in words),text)if words else []:
                if m.start()>cursor:out.append(dict(type='text',text=text[cursor:m.start()]))
                out.append(dict(type='text',text=m[0],underline=True));cursor=m.end()
            if cursor<len(text):out.append(dict(type='text',text=text[cursor:]))
            return out
        content={'prompt':[marked(own['prompt'])],'options':[[[dict(type='text',text=o)]]for o in own['options']]}
        rows.append(dict(number=n,prompt=own['prompt'],options=own['options'],content=content,page=page,bounds=list(rect)))
    assert [r['number']for r in rows]==list(range(1,21));return rows
