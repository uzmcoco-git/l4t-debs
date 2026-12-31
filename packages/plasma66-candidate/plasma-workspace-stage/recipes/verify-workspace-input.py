import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,collections
raw,out=map(pathlib.Path,sys.argv[1:]);out.mkdir()
root=pathlib.Path(__file__).resolve().parent.parent
P='opt/switch-plasma6/'
prefixes=[P+x for x in ['qt-6.10.3','wayland-1.26.0','kf6-6.24.1','plasma-6.6.7','plasma-helpers-6.6.7','plasma-extras-6.6.7']]
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(t):
 rows={}
 for l in t.splitlines():
  h,n=l.split('  ',1);assert re.fullmatch('[0-9a-f]{64}',h)
  p=pathlib.PurePosixPath(n);assert not p.is_absolute() and '..' not in p.parts
  n=p.as_posix();assert n not in rows;rows[n]=h
 return rows
assert digest(raw)=='2ea8862f8af869115d97e3284b9efe6ec96c60170ee0e4977edbc1fac85b9312'
expected=manifest((root/'reference/plasma-kwin-artifact.sha256').read_text());assert len(expected)==33
with zipfile.ZipFile(raw) as z:
 assert len(z.namelist())==34 and set(z.namelist())==set(expected)|{'SHA256SUMS'}
 assert z.testzip() is None and manifest(z.read('SHA256SUMS').decode())==expected
 for i in z.infolist():
  assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
  if i.filename in expected:
   with z.open(i) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==expected[i.filename]
 rows=manifest(z.read('payload.sha256').decode());assert len(rows)==44551
 links={};seen=set()
 with tarfile.open(fileobj=z.open('plasma-kwin-combined-payload.tar.gz'),mode='r|gz') as t:
  for m in t:
   n=pathlib.PurePosixPath(m.name).as_posix()
   assert not n.startswith('/') and '..' not in pathlib.PurePosixPath(n).parts and n not in seen and any(n==p or n.startswith(p+'/') for p in prefixes),n
   seen.add(n);assert m.isdir() or m.isfile() or m.issym(),n
   if m.issym():links[n]=m.linkname
   t.extract(m,out,filter='data')
 assert {p.relative_to(out).as_posix() for p in out.rglob('*') if p.is_file() and not p.is_symlink()}==set(rows)
 assert {p.relative_to(out).as_posix():str(p.readlink()) for p in out.rglob('*') if p.is_symlink()}==links
 assert len(links)==24915
 counts=collections.Counter()
 for n,h in rows.items():
  p=out/n;assert digest(p)==h,n
  with p.open('rb') as f:
   if f.read(4)!=b'\x7fELF':continue
  assert 'AArch64' in subprocess.check_output(['readelf','-h',str(p)],text=True),n
  v=subprocess.check_output(['readelf','--version-info',str(p)],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),n
  counts[n.split('/')[2]]+=1
 print('Accepted SDK:',len(rows),len(links),dict(counts))
 assert counts['qt-6.10.3']==317 and counts['kf6-6.24.1']==320 and counts['wayland-1.26.0']==5 and counts['plasma-helpers-6.6.7']==20 and counts['plasma-6.6.7']==156 and counts['plasma-extras-6.6.7']==6
