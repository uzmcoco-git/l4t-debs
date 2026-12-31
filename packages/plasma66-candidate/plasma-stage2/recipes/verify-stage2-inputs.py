import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,json,collections
root=pathlib.Path(__file__).resolve().parent.parent
a,b,out=map(pathlib.Path,sys.argv[1:]);out.mkdir()
P='opt/switch-plasma6/'
helper=P+'plasma-helpers-6.6.7/'
plasma=P+'plasma-6.6.7/'
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(t):
 rows={}
 for l in t.splitlines():
  h,n=l.split('  ',1);assert re.fullmatch('[0-9a-f]{64}',h)
  p=pathlib.PurePosixPath(n);assert not p.is_absolute() and '..' not in p.parts
  n=p.as_posix();assert n not in rows;rows[n]=h
 return rows
def check(path,sha,count,missing,payload,extra,extract_data):
 assert digest(path)==sha
 with zipfile.ZipFile(path) as z:
  assert len(z.namelist())==len(set(z.namelist())) and z.testzip() is None
  rows=manifest(z.read('SHA256SUMS').decode())
  assert len(rows)==count+len(missing)
  assert set(rows)-set(z.namelist())==missing and set(z.namelist())==set(rows)-missing|{'SHA256SUMS'}
  if extra==plasma:assert rows==manifest((root/'reference/plasma-stage1-artifact.sha256').read_text())
  for i in z.infolist():
   assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
   if i.filename in rows:
    with z.open(i) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==rows[i.filename]
  r=manifest(z.read('payload.sha256').decode());links={};seen=set();actual={}
  with tarfile.open(fileobj=z.open(payload),mode='r|gz') as t:
   for m in t:
    n=pathlib.PurePosixPath(m.name).as_posix()
    assert n.startswith(P) and '..' not in pathlib.PurePosixPath(n).parts and not n.startswith('/') and n not in seen,n;seen.add(n)
    assert any(n.startswith(P+x+'/') or n==P+x for x in ['qt-6.10.3','wayland-1.26.0','kf6-6.24.1',extra[len(P):-1]]),n
    assert m.isdir() or m.isfile() or m.issym()
    if m.issym():links[n]=m.linkname
    elif m.isfile():
     # Read and hash exact bytes even for common paths, not merely compare manifests.
     with t.extractfile(m) as f:actual[n]=hashlib.file_digest(f,'sha256').hexdigest()
     assert actual[n]==r[n],n
  assert actual==r
  # Reopen and extract only approved subtrees once verified.
  with tarfile.open(fileobj=z.open(payload),mode='r|gz') as t:
   for m in t:
    n=pathlib.PurePosixPath(m.name).as_posix()
    if extract_data or n==helper[:-1] or n.startswith(helper):t.extract(m,out,filter='data')
 return r,links
x,l=check(a,'b51f602f4185815de4132805e4347cd4bb2475292f71762831360c978a9b1636',51,{'ranges-probe','ranges-probe.cpp'},'plasma-stage1-combined-payload.tar.gz',plasma,True)
y,m=check(b,'5249f4465db830ae1e2508822b6db67ac65333ca7aff29c70f7289dbb05efa04',37,set(),'plasma-helpers-combined-payload.tar.gz',helper,False)
assert {k:v for k,v in x.items() if not k.startswith(plasma)}=={k:v for k,v in y.items() if not k.startswith(helper)}
assert {k:v for k,v in l.items() if not k.startswith(plasma)}=={k:v for k,v in m.items() if not k.startswith(helper)}
common={k:v for k,v in x.items() if not k.startswith(plasma)};assert len(common)==39610
assert len({k:v for k,v in l.items() if not k.startswith(plasma)})==24571
combined=x|y;links=l|m
assert {p.relative_to(out).as_posix():digest(p) for p in out.rglob('*') if p.is_file() and not p.is_symlink()}==combined
assert {p.relative_to(out).as_posix():str(p.readlink()) for p in out.rglob('*') if p.is_symlink()}==links
(out.parent/'combined-input-receipt.json').write_text(json.dumps({'stage1_sha256':digest(a),'helper_sha256':digest(b),'common_files':len(common),'files':len(combined),'symlinks':len(links),'missing_stage1_nonpayload_probe_entries':['ranges-probe','ranges-probe.cpp'],'retest':'stage2 independently compiles and executes C++23 probe'},indent=2)+'\n')
print('Verified combined SDK',len(combined),'files',len(links),'symlinks; all shared bytes identical.')
