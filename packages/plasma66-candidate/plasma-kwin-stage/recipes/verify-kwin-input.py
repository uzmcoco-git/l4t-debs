import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,collections,json
base,extra,out=map(pathlib.Path,sys.argv[1:]);out.mkdir()
root=pathlib.Path(__file__).resolve().parent.parent
P='opt/switch-plasma6/'
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(t):
 rows={}
 for l in t.splitlines():
  h,n=l.split('  ',1);assert re.fullmatch('[0-9a-f]{64}',h)
  p=pathlib.PurePosixPath(n);assert not p.is_absolute() and '..' not in p.parts
  n=p.as_posix();assert n not in rows;rows[n]=h
 return rows
allrows={};alllinks={};allnames=set();counts=collections.Counter()
def verify(raw,digest_expected,ref,tarname,prefixes,files,linksnum,entries):
 assert digest(raw)==digest_expected
 expected=manifest((root/'reference'/ref).read_text());assert len(expected)==entries
 with zipfile.ZipFile(raw) as z:
  assert len(z.namelist())==entries+1 and set(z.namelist())==set(expected)|{'SHA256SUMS'}
  assert z.testzip() is None and manifest(z.read('SHA256SUMS').decode())==expected
  for i in z.infolist():
   assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
   if i.filename in expected:
    with z.open(i) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==expected[i.filename]
  rows=manifest(z.read('payload.sha256').decode());assert len(rows)==files
  links={}
  with tarfile.open(fileobj=z.open(tarname),mode='r|gz') as t:
   for m in t:
    n=pathlib.PurePosixPath(m.name).as_posix()
    assert not n.startswith('/') and '..' not in pathlib.PurePosixPath(n).parts and n not in allnames and any(n==p or n.startswith(p+'/') for p in prefixes),n
    allnames.add(n);assert m.isdir() or m.isfile() or m.issym(),n
    if m.issym():links[n]=m.linkname
    t.extract(m,out,filter='data')
  assert len(links)==linksnum
  assert not set(allrows)&set(rows) and not set(alllinks)&set(links)
  allrows.update(rows);alllinks.update(links)
  for n,h in rows.items():
   p=out/n;assert digest(p)==h,n
   with p.open('rb') as f:
    if f.read(4)!=b'\x7fELF':continue
   assert 'AArch64' in subprocess.check_output(['readelf','-h',str(p)],text=True),n
   v=subprocess.check_output(['readelf','--version-info',str(p)],text=True)
   assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),n
   counts[n.split('/')[2]]+=1
verify(base,'73042ae97ae71d65135d16baeb0c5012cf7a4202e0c8a0afdef2915aff90c672','plasma-stage3-artifact.sha256','plasma-stage3-combined-payload.tar.gz',[P+x for x in ['qt-6.10.3','wayland-1.26.0','kf6-6.24.1','plasma-6.6.7','plasma-helpers-6.6.7']],42845,24900,38)
verify(extra,'d5433a0a996f50c46cdcc343bd4aafb2fa1377b6526b5efd20aa7eaa3421c88e','plasma-extras-artifact.sha256','plasma-extras-payload.tar.gz',[P+'plasma-extras-6.6.7'],120,12,32)
assert {p.relative_to(out).as_posix() for p in out.rglob('*') if p.is_file() and not p.is_symlink()}==set(allrows)
assert {p.relative_to(out).as_posix():str(p.readlink()) for p in out.rglob('*') if p.is_symlink()}==alllinks
assert all(digest(out/n)==h for n,h in allrows.items())
assert len(allrows)==42965 and len(alllinks)==24912 and counts=={'qt-6.10.3':317,'kf6-6.24.1':320,'wayland-1.26.0':5,'plasma-helpers-6.6.7':20,'plasma-6.6.7':106,'plasma-extras-6.6.7':6}
print('Accepted combined SDK:',len(allrows),len(alllinks),dict(counts))
