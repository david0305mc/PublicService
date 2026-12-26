"""Cache an official historical article for manual exam review; never approve answers.

Uses the public statutory-link reader (GET). No account, credentials, protection
bypass, inferred amendment history, or automated legal conclusion is involved.
"""
import argparse,datetime,hashlib,json,re
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlencode,urlparse
from urllib.request import urlopen
ROOT=Path(__file__).resolve().parent.parent
class Text(HTMLParser):
 def __init__(self):super().__init__();self.parts=[];self.skip=0
 def handle_starttag(self,tag,attrs):
  if tag in ('script','style'):self.skip+=1
  if tag in ('p','div','br','li'):self.parts.append('\n')
 def handle_endtag(self,tag):
  if tag in ('script','style'):self.skip=max(0,self.skip-1)
 def handle_data(self,data):
  if not self.skip:self.parts.append(data)
def request_url(law,article,as_of):
 date=datetime.date.fromisoformat(as_of)
 if date>datetime.date.today():raise ValueError('미래 시행 기준 조회 금지')
 if not re.fullmatch(r'[가-힣A-Za-z0-9ㆍ·() ]{2,100}',law):raise ValueError('법령명 확인 필요')
 m=re.fullmatch(r'([1-9][0-9]{0,3})(?:-([1-9][0-9]?))?',article)
 if not m:raise ValueError('조문 번호는 4 또는 30-2 형식')
 jo=f'{int(m[1]):04}{int(m[2]or 0):02}'
 return 'https://www.law.go.kr/LSW/lsLinkProc.do?'+urlencode(dict(lsNm=law,joNo=jo,efYd=date.strftime('%Y%m%d'),mode='11'))
def inspect_html(data,law,article,as_of):
 parser=Text();parser.feed(data.decode('utf8'));text='\n'.join(re.sub(r'\s+',' ',s).strip()for s in ''.join(parser.parts).splitlines()if s.strip())
 norm=lambda s:re.sub(r'\s','',s)
 if norm(law)not in norm(text):raise ValueError('요청 법령명과 응답 불일치')
 a,*b=article.split('-');needle='제'+a+'조'+('의'+b[0]if b else'')
 if needle+'(' not in norm(text):raise ValueError('요청 조문과 응답 불일치')
 m=re.search(r'\[시행\s*(\d{4})\.\s*(\d{1,2})\.\s*(\d{1,2})\.',text)
 if not m:raise ValueError('공식 시행일 표제 없음')
 effective=datetime.date(*map(int,m.groups()))
 if effective>datetime.date.fromisoformat(as_of):raise ValueError('응답 시행일이 출제 기준일 이후임')
 return text,effective.isoformat()
def fetch_article(law,article,as_of,root=ROOT,fetch=None):
 url=request_url(law,article,as_of);key=hashlib.sha256(url.encode()).hexdigest();folder=root/'data/staging/law-review';folder.mkdir(parents=True,exist_ok=True);raw=folder/(key+'.html');receipt=folder/(key+'.json')
 if receipt.exists():
  saved=json.loads(receipt.read_text(encoding='utf8'));data=raw.read_bytes()
  if saved['sourceUrl']!=url or hashlib.sha256(data).hexdigest()!=saved['sha256']:raise ValueError('기존 법령 캐시 해시 불일치: 덮어쓰지 않음')
  text,_=inspect_html(data,law,article,as_of)
  if raw.with_suffix('.txt').read_text(encoding='utf8')!=text:raise ValueError('기존 법령 전사 캐시 불일치: 덮어쓰지 않음')
  saved.setdefault('versionSelectionVerified',False)
  return saved
 if raw.exists():raise ValueError('영수증 없는 기존 법령 캐시: 덮어쓰지 않음')
 if fetch:data,final_url=fetch(url)
 else:
  with urlopen(url,timeout=25)as response:data=response.read(1024*1024+1);final_url=response.url
 if len(data)>1024*1024:raise ValueError('단일 조문 응답 크기 초과')
 if urlparse(final_url).scheme!='https'or urlparse(final_url).hostname not in ('law.go.kr','www.law.go.kr'):raise ValueError('비공식 응답 출처')
 text,effective=inspect_html(data,law,article,as_of)
 raw.write_bytes(data)
 out=dict(schemaVersion=1,law=law,article=article,asOf=as_of,sourceUrl=url,resolvedUrl=final_url,observedEffectiveDate=effective,sha256=hashlib.sha256(data).hexdigest(),bytes=len(data),rawFile=raw.relative_to(root).as_posix(),textFile=raw.with_suffix('.txt').relative_to(root).as_posix(),status='official-article-retrieved-manual-review-required',versionSelectionVerified=False,currentStandardReviewed=False,answerApproved=False)
 raw.with_suffix('.txt').write_text(text,encoding='utf8');receipt.write_text(json.dumps(out,ensure_ascii=False,indent=2)+'\n',encoding='utf8');return out
if __name__=='__main__':
 p=argparse.ArgumentParser(description=__doc__);p.add_argument('--law',required=True);p.add_argument('--article',required=True);p.add_argument('--as-of',required=True);a=p.parse_args();print(json.dumps(fetch_article(a.law,a.article,a.as_of),ensure_ascii=False))
