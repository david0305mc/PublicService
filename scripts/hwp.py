"""Read unencrypted official HWP5 papers via pyhwp; preserve source scripts/pixels.

This adapter deliberately rejects password/distribution-protected documents.
It never attempts decryption. Unsupported native objects require manual review.
"""
import hashlib,io,json,re,struct,subprocess,sys,zlib
from pathlib import Path
from xml.etree import ElementTree as ET
import olefile
from PIL import Image,ImageChops
try:from .hwpx import split_questions,write_json
except ImportError:from hwpx import split_questions,write_json

VERSION=4

def sha(data):return hashlib.sha256(data).hexdigest()

def picture(source,name):
    from hwp5.xmlmodel import Hwp5File
    hwp=Hwp5File(str(source))
    try:
        stream=hwp['BinData'][name].open()
        try:return stream.read()
        finally:stream.close()
    finally:hwp.close()

def extract_hwp(source,root):
    data=source.read_bytes();fingerprint=sha(data);dest=root/'data/staging'/fingerprint;dest.mkdir(parents=True,exist_ok=True)
    cache=dest/'questions.json'
    previous=json.loads(cache.read_text(encoding='utf8')) if cache.exists() else {}
    # Older papers use "문  1.". Revisit only caches whose unpartitioned
    # preamble contains that numbering; preserve all established question tokens.
    legacy_preamble = ''.join(t.get('text','') for b in previous.get('preamble',[]) for t in b)
    if previous.get('extractorVersion')==VERSION and not (not previous.get('questions') and re.search(r'문\s*1\.',legacy_preamble)):return previous
    equations=[]
    with olefile.OleFileIO(source) as ole:
        flags=struct.unpack_from('<I',ole.openstream('FileHeader').read(),36)[0]
        if flags & 6:raise ValueError('Protected HWP is unsupported; no decryption attempted')
        for stream in sorted(s for s in ole.listdir() if s[0]=='BodyText'):
            raw=ole.openstream(stream).read();raw=zlib.decompress(raw,-15) if flags&1 else raw
            pos=0
            while pos<len(raw):
                value=struct.unpack_from('<I',raw,pos)[0];pos+=4;size=value>>20
                if size==4095:size=struct.unpack_from('<I',raw,pos)[0];pos+=4
                payload=raw[pos:pos+size];pos+=size
                if value&1023==88:
                    length=struct.unpack_from('<H',payload,4)[0]
                    equations.append(payload[6:6+length*2].decode('utf-16le'))
    # --embedbin copies the remaining base64 text for every 64 characters, so a few
    # megabytes of pictures never finish. Read the same BinData streams directly.
    xml=subprocess.check_output([sys.executable,'-c','from hwp5.hwp5proc import main; main()','xml',str(source)],timeout=90)
    (dest/'source.xml').write_bytes(xml)
    tree=ET.fromstring(xml);eqs=list(tree.iter('EqEdit'))
    assert len(eqs)==len(equations)
    eqmap={id(node):value for node,value in zip(eqs,equations)}
    bins=list(tree.iter('BinDataEmbedding'));images={};native=[]
    def tokens(node):
        if node.tag in ('Header','Footer'):return []
        if node.tag=='Text':return [dict(type='text',text=node.text or '',charStyle=node.get('charshape-id','0'))]
        if node.tag=='ControlChar':
            return [dict(type='text',text='\t' if node.get('name')=='TAB' else ' ',charStyle=node.get('charshape-id','0'))]
        if node.tag=='EqEdit':return [dict(type='equation',sourceScript=eqmap[id(node)],status='unreviewed')]
        if node.tag=='TableControl' and node.get('table-id')=='2':
            body=node.find('TableBody')
            if body is not None and body.get('rows')=='2' and body.get('cols')=='3':
                result=[]
                for row in body.findall('TableRow'):
                    for cell in row.findall('TableCell'):
                        values=[]
                        for child in cell:values.extend(tokens(child))
                        if cell.get('row')=='1' and cell.get('col')=='1' and values:values[0]['layoutSeparatorBefore']=' / '
                        result.extend(values)
                return result
        if node.tag=='GShapeObjectControl':
            pic=node.find('.//PictureInfo')
            if pic is None:
                native.append(dict(type='hwp-native-object',sourceXml=ET.tostring(node,encoding='unicode')));return []
            index=int(pic.get('bindata-id'));entry=bins[index-1]
            member='BinData/'+entry.get('storage-id')+'.'+entry.get('ext')
            images[member]=picture(source,Path(member).name)
            return [dict(type='image',imageId=member,sourceMember=member,status='unreviewed')]
        result=[]
        for child in node:result.extend(tokens(child))
        return result
    body=tree.find('BodyText');blocks=[]
    for columns in body.findall('./SectionDef/ColumnSet'):
        for paragraph in columns:
            if paragraph.tag=='Paragraph':blocks.append(tokens(paragraph))
    preamble,questions,issues=split_questions(blocks)
    candidates=[]
    for member,original in images.items():
        placements=[]
        for q in questions:
            for target,opt,group in [('prompt',None,q['promptBlocks'])]+[('option',o['number']-1,o['blocks']) for o in q['options']]:
                for pi,block in enumerate(group):
                    for ti,t in enumerate(block):
                        if t.get('sourceMember')==member:placements.append(dict(number=q['number'],target=target,optionIndex=opt,paragraphIndex=pi,tokenIndex=ti))
        if not placements:continue
        image=Image.open(io.BytesIO(original)).convert('RGB')
        box=ImageChops.difference(image,Image.new('RGB',image.size,'white')).getbbox()
        if box:box=(max(0,box[0]-8),max(0,box[1]-8),min(image.width,box[2]+8),min(image.height,box[3]+8));image=image.crop(box)
        cached=next((c for c in previous.get('imageCandidates',[]) if c['sourceMember']==member and c['sourceMemberSha256']==sha(original)),None)
        if cached and (root/cached['optimizedFile']).is_file():encoded=(root/cached['optimizedFile']).read_bytes()
        else:
            out=io.BytesIO();image.save(out,format='WEBP',lossless=True,quality=100,method=6);encoded=out.getvalue()
        origfile=dest/'images/original'/Path(member).name;optfile=dest/'images/optimized'/(sha(encoded)+'.webp')
        origfile.parent.mkdir(parents=True,exist_ok=True);optfile.parent.mkdir(parents=True,exist_ok=True);origfile.write_bytes(original);optfile.write_bytes(encoded)
        candidates.append(dict(sourceMember=member,sourceMemberSha256=sha(original),originalFile=origfile.relative_to(root).as_posix(),optimizedFile=optfile.relative_to(root).as_posix(),sha256=sha(encoded),bytes=len(encoded),width=image.width,height=image.height,cropPixels=list(box) if box else None,lossless=True,resized=False,placements=placements))
    styles=[]
    for index,s in enumerate(tree.iter('CharShape')):
        element=ET.Element('charPr',id=str(index))
        flags=int(s.get('charshapeflags','0'),16)
        if flags & (1<<15):ET.SubElement(element,'supscript')
        if flags & (1<<16):ET.SubElement(element,'subscript')
        if s.get('bold')=='1':ET.SubElement(element,'bold')
        if s.get('underline')!='none':ET.SubElement(element,'underline',type='BOTTOM')
        styles.append(ET.tostring(element,encoding='unicode'))
    result=dict(extractorVersion=VERSION,sourceFormat='hwp',sourceFile=source.relative_to(root).as_posix(),sourceSha256=fingerprint,status='unreviewed',questionCount=len(questions),questions=questions,issues=issues,nativeObjects=native,preamble=preamble,charStylesXml=styles,imageCandidates=candidates,equationCount=len(equations),officialAnswerStatus='not-verified')
    write_json(cache,result);print(source.name,len(questions),'questions',len(candidates),'figures',len(equations),'equations',issues,'native',len(native));return result
