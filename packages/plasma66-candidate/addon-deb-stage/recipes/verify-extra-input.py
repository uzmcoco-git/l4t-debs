import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,collections
raw,out=map(pathlib.Path,sys.argv[1:3]);assert out.is_dir()
part=sys.argv[3]
specs={
 'discover':('708a2bd6d83b20cf7c928485909cbccaaa897c763f80b66a3ff824e615a904f6','plasma-discover-6.6.7','plasma-discover-payload.tar.gz',30,276,0,11),
 'spectacle':('5f3b453de228d3e4b6b7b6fc6339c942b2b81db1762e0c6f7d3ab4b1e37947cf','plasma-spectacle-6.6.7','plasma-spectacle-payload.tar.gz',47,339,7,10),
 'media':('c8cac7e223bb2c8e4e034d3a0350222848a5a5993bb4a8c7f06173ec6f664b6b','gear-media-25.12.4','gear-media-payload.tar.gz',48,3253,4,65),
 'accessories':('137149ee299d336f59d4a4895fe2ef77b2a3d37313f50e9c6ffc401dea74d277','plasma-accessories-6.6.7','plasma-accessories-payload.tar.gz',52,863,0,16),
 'device':('796f8d1c6b30b8c79fb7e8d63334bfc034e490ada21e905c530f8ef0423f528d','plasma-device-6.6.7','plasma-device-integration-payload.tar.gz',58,1986,3,54),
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
def discover_manifest_bytes(z,n):
 if n in z.namelist():return z.read(n)
 if n=='discover-private-rpath.patch':return z.read('corresponding-source/discover-private-rpath.patch')
 if n=='discover-CMakeLists.original':
  with tarfile.open(fileobj=z.open('corresponding-source/discover-6.6.7.tar.xz'),mode='r:xz') as t:
   m=[m for m in t if m.name.count('/')==1 and m.name.endswith('/CMakeLists.txt')];assert len(m)==1
   return t.extractfile(m[0]).read()
 raise KeyError(n)
assert digest(raw)==expected
with zipfile.ZipFile(raw) as z:
 assert z.testzip() is None
 expected=manifest(z.read('SHA256SUMS').decode());assert len(expected)==nmanifest
 missing={'discover-private-rpath.patch','discover-CMakeLists.original'} if part=='discover' else set()
 assert len(z.namelist())==nmanifest+1-len(missing) and set(z.namelist())==(set(expected)|{'SHA256SUMS'})-missing
 for n in missing:assert hashlib.sha256(discover_manifest_bytes(z,n)).hexdigest()==expected[n]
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

