import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,collections
raw,out=map(pathlib.Path,sys.argv[1:]);assert out.is_dir()
root=pathlib.Path(__file__).resolve().parent.parent
P='opt/switch-plasma6/gear-25.12.4'
assert not (out/P).exists()
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(t):
 rows={}
 for l in t.splitlines():
  h,n=l.split('  ',1);assert re.fullmatch('[0-9a-f]{64}',h)
  p=pathlib.PurePosixPath(n);assert not p.is_absolute() and '..' not in p.parts
  n=p.as_posix();assert n not in rows;rows[n]=h
 return rows
assert digest(raw)=='f7b5d1e7058564812ef14f88f7420e26fc9b5344c1559a857c598b79fd6c3c4a'
expected=manifest((root/'reference/gear-foundation-artifact.sha256').read_text());assert len(expected)==71
with zipfile.ZipFile(raw) as z:
 assert len(z.namelist())==72 and set(z.namelist())==set(expected)|{'SHA256SUMS'}
 assert z.testzip() is None and manifest(z.read('SHA256SUMS').decode())==expected
 for i in z.infolist():
  assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
  if i.filename in expected:
   with z.open(i) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==expected[i.filename]
 rows=manifest(z.read('payload.sha256').decode());assert len(rows)==2779
 links={};seen=set()
 with tarfile.open(fileobj=z.open('gear-foundation-payload.tar.gz'),mode='r|gz') as t:
  for m in t:
   n=pathlib.PurePosixPath(m.name).as_posix()
   assert not n.startswith('/') and '..' not in pathlib.PurePosixPath(n).parts and n not in seen and (n==P or n.startswith(P+'/')),n
   seen.add(n);assert m.isdir() or m.isfile() or m.issym(),n
   if m.issym():links[n]=m.linkname
   t.extract(m,out,filter='data')
 assert {p.relative_to(out).as_posix() for p in (out/P).rglob('*') if p.is_file() and not p.is_symlink()}==set(rows)
 assert {p.relative_to(out).as_posix():str(p.readlink()) for p in (out/P).rglob('*') if p.is_symlink()}==links and len(links)==6
 count=0
 for n,h in rows.items():
  p=out/n;assert digest(p)==h,n
  with p.open('rb') as f:
   if f.read(4)!=b'\x7fELF':continue
  assert 'AArch64' in subprocess.check_output(['readelf','-h',str(p)],text=True),n
  v=subprocess.check_output(['readelf','--version-info',str(p)],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),n
  count+=1
 print('Accepted Gear foundation:',len(rows),len(links),count)
 assert count==64
