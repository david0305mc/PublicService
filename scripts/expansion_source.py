"""Text-only original adapters for explicitly reviewed expansion papers.

No OCR, missing-text reconstruction, image synthesis, or protection bypass.
"""
import copy,hashlib,re,unicodedata
from collections import Counter
from pathlib import Path
from xml.etree import ElementTree as ET
import fitz
from hwp import extract_hwp
from hwpx import split_questions

def norm(s):return re.sub(r'\s','',unicodedata.normalize('NFKC',s))

def publication_numbers(meta,review):
    """An incomplete review needs an explicit, question-level publication list."""
    selected=meta.get('publishedQuestionNumbers')
    if selected is None:
        if review.get('publishReady')is False:raise ValueError('Publication blocked by unresolved original/content review')
        return set(range(1,21))
    if not selected or len(selected)!=len(set(selected))or any(type(n)is not int or not 1<=n<=20 for n in selected):
        raise ValueError('Explicit unique original question numbers required')
    pending={p['number']if isinstance(p,dict)else p for p in review.get('pendingQuestions',[])}
    own={q['number']:q for q in review['questions']}
    if pending.intersection(selected)or any(own[n].get('publishReady')is not True for n in selected):
        raise ValueError('Unreviewed question cannot enter a partial publication')
    return set(selected)

def reviewed_characters(tree,raw,review):
    replacements=review.get('sourceCharacterReplacements',[])
    if not replacements:return {}
    if review.get('sourceSha256')!=raw['sourceSha256']or review.get('fullPageVisualSelfChecked')is not True:
        raise ValueError('Character mapping requires source-bound full-page visual review')
    text=''.join(n.text or ''for n in tree.iter('Text'));mapping={}
    for item in replacements:
        a,b=item['from'],item['to']
        if len(a)!=1 or unicodedata.category(a)!='Co'or len(b)!=1 or unicodedata.category(b)in('Co','Cc','Cs')or a in mapping:
            raise ValueError('Only explicit private-use glyph mappings are supported')
        if type(item.get('sourceCount'))is not int or item['sourceCount']<=0 or text.count(a)!=item['sourceCount']or not item.get('reason')or not item.get('pdfPage'):
            raise ValueError('Unverified source character count/visual evidence')
        mapping[a]=b
    return mapping

def reviewed_tables(content,tables):
    """Re-layout only the exact original text cells, with no numeric inference."""
    for spec in tables:
        if spec['target']!='prompt':raise ValueError('Only reviewed prompt tables are supported')
        index=spec['paragraphIndex'];rows=spec['rows']
        if type(index)is not int or not 0<=index<len(content['prompt'])or not 2<=len(rows)<=50 or not 2<=len(rows[0])<=30 or any(len(row)!=len(rows[0])or any(not isinstance(cell,str)for cell in row)for row in rows):
            raise ValueError('Invalid reviewed table dimensions')
        original=content['prompt'][index]
        if any(t['type']!='text'for t in original):raise ValueError('Table must preserve literal text only')
        source=''.join(t['text']for t in original)
        if norm(source)!=norm(''.join(cell for row in rows for cell in row)):raise ValueError('Table cells differ from the original text/order')
        if spec.get('pdfVisualSelfChecked')is not True:raise ValueError('Table needs explicit PDF visual review')
        content['prompt'][index]=[dict(type='table',rows=rows,caption=spec['caption'],sourceText=source,headerRows=1,headerColumns=1)]

def reviewed_title_objects(raw,review):
    """Exclude only source-bound, explicitly reviewed preamble title objects."""
    approved=review.get('preambleDecorationSha256',[])
    if not approved:return
    if review.get('sourceSha256')!=raw['sourceSha256']:
        raise ValueError('Title review belongs to a different source')
    ignored=[];kept=[]
    for entry in raw['nativeObjects']:
        digest=hashlib.sha256(entry['sourceXml'].encode('utf8')).hexdigest()
        if digest not in approved:kept.append(entry);continue
        node=ET.fromstring(entry['sourceXml'])
        if ''.join(n.text or ''for n in node.iter('Text')).strip()!=review.get('subjectName'):
            raise ValueError('Reviewed object is not the exact subject title')
        if any(list(node.iter(t))for t in ('PictureInfo','EqEdit','TableControl')):
            raise ValueError('Title contains unresolved visual objects')
        ignored.append(dict(entry,sha256=digest))
    if {e['sha256']for e in ignored}!=set(approved):raise ValueError('Reviewed title is missing')
    raw.update(nativeObjects=kept,ignoredPreambleNativeObjects=ignored)

def hwp_text(source,root,review=None):
    raw=copy.deepcopy(extract_hwp(source,root))
    reviewed_title_objects(raw,review or {})
    if raw['imageCandidates']or raw['nativeObjects']or raw['equationCount']or raw['issues']:raise ValueError('HWP text-only adapter requires reviewed text without unresolved objects')
    tree=ET.fromstring((root/'data/staging'/raw['sourceSha256']/'source.xml').read_bytes())
    mapping=reviewed_characters(tree,raw,review or {})
    def tokens(node,depth=0):
        if node.tag in ['Header','Footer']:return []
        if node.tag=='Text':return [dict(type='text',text=''.join(mapping.get(c,c)for c in(node.text or '')),charStyle=node.get('charshape-id','0'))]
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
