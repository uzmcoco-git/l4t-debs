import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,collections
raw,out=map(pathlib.Path,sys.argv[1:3]);assert out.is_dir()
part=sys.argv[3]
specs={
 'file-manager':('91969a1a1127d8d4abe46ffcc582e2af240425cb6e79afbe04cfa09dea120416','gear-file-manager-25.12.4','gear-file-manager-payload.tar.gz',45,390,8,13),
 'support':('e5941c7a5f35936051c9638b9e721d198dbeeac9c9821d9e194d86ee2fb4a58b','gear-support-qt6','gear-support-payload.tar.gz',90,619,16,13),
}
expected,prefix,payload,nmanifest,nfiles,nlinks,nelf=specs[part]
P='opt/switch-plasma6/'+prefix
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
assert digest(raw)==expected
with zipfile.ZipFile(raw) as z:
 assert z.testzip() is None
 expected=manifest(z.read('SHA256SUMS').decode());assert len(expected)==nmanifest
 assert len(z.namelist())==nmanifest+1 and set(z.namelist())==set(expected)|{'SHA256SUMS'}
 for i in z.infolist():
  assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
  if i.filename in expected:
   with z.open(i) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==expected[i.filename]
 rows=manifest(z.read('payload.sha256').decode());assert len(rows)==nfiles
 links={};seen=set()
 with tarfile.open(fileobj=z.open(payload),mode='r|gz') as t:
  for m in t:
   n=pathlib.PurePosixPath(m.name).as_posix()
   assert not n.startswith('/') and '..' not in pathlib.PurePosixPath(n).parts and n not in seen and (n==P or n.startswith(P+'/')),n
   seen.add(n);assert m.isdir() or m.isfile() or m.issym(),n
   if m.issym():
    assert not m.linkname.startswith('/')
    links[n]=m.linkname
   t.extract(m,out,filter='data')
 assert {p.relative_to(out).as_posix() for p in (out/P).rglob('*') if p.is_file() and not p.is_symlink()}==set(rows)
 assert {p.relative_to(out).as_posix():str(p.readlink()) for p in (out/P).rglob('*') if p.is_symlink()}==links and len(links)==nlinks
 count=0
 for n,h in rows.items():
  p=out/n;assert digest(p)==h,n
  with p.open('rb') as f:
   if f.read(4)!=b'\x7fELF':continue
  assert 'AArch64' in subprocess.check_output(['readelf','-h',str(p)],text=True),n
  v=subprocess.check_output(['readelf','--version-info',str(p)],text=True)
  assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v)),n
  count+=1
 print('Accepted '+part,len(rows),len(links),count)
 assert count==nelf
