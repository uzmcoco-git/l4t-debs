#!/usr/bin/env python3
# Candidate-only local APT component. No production signing, release or deployment.
import pathlib,hashlib,json,zipfile,subprocess,sys,shutil,collections,os,re
inputs,root=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:3]);root.mkdir()
pool=root/'pool/plasma66';pool.mkdir(parents=True)
index=root/'dists/l4t/plasma66/binary-arm64';index.mkdir(parents=True)
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def checked(path,h):
 assert sha(path)==h
 z=zipfile.ZipFile(path);assert z.testzip() is None and len(set(z.namelist()))==len(z.namelist())
 return z
specs=[
 ('core','975ff21b0d368b388a746e6b8a5e5d0c90e612c718f414a9d46ea5db8349fbe3',12),
 ('addons','09bbbf485910a1163bb4a667a016a3b8497b072a8ef68141d577561556148843',48),
 ('session','dbbfc581f9b03842b81f848fb199c7e6209a2724eeb3c56af703424f833b3813',1),
]
receipts={}
for part,h,count in specs:
 z=checked(inputs/(part+'.zip'),h)
 manifest='session-debs/SHA256SUMS' if part=='session' else 'SHA256SUMS'
 checks={}
 for line in z.read(manifest).decode().splitlines():
  dig,n=line.split('  ',1);n=pathlib.PurePosixPath(n).as_posix()
  n='session-debs/'+n if part=='session' else n
  assert n not in checks;checks[n]=dig
  with z.open(n) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==dig,n
 if part!='session':assert set(z.namelist())==set(checks)|{'SHA256SUMS'}
 files=[n for n in checks if n.endswith('.deb')]
 assert len(files)==count
 receipt=None if part=='session' else json.loads(z.read('package-receipt.json'))
 for n in files:
  f=pool/pathlib.PurePosixPath(n).name
  assert not f.exists()
  with z.open(n) as s,f.open('wb') as d:shutil.copyfileobj(s,d)
  assert sha(f)==checks[n]
  def field(k):return subprocess.check_output(['dpkg-deb','-f',f,k],text=True).strip()
  name=field('Package');version=field('Version')
  assert name.startswith('switch-plasma66-') and field('Architecture')=='arm64' and name not in receipts
  if receipt:
   v=receipt[name];assert v['version']==version and v['sha256']==sha(f) and v['size']==f.stat().st_size and v['deb']==f.name
  else:assert name=='switch-plasma66-session' and version=='6.6.7-4+24.04'
  receipts[name]={'name':name,'version':version,'sha256':sha(f),'size':f.stat().st_size,'filename':f.relative_to(root).as_posix(),'depends':field('Depends'),'source_artifact_sha256':h}
assert len(receipts)==61 and sum(not n.endswith('-dev') for n in receipts)==40
# No original L4T/noble package or other component can be included.
for n in receipts:assert n.startswith('switch-plasma66-')
# Standard APT metadata for the independent opt-in component.
with (index/'Packages').open('wb') as f:subprocess.run(['apt-ftparchive','packages','pool/plasma66'],cwd=root,stdout=f,check=True)
text=(index/'Packages').read_text()
rows={}
for st in text.strip().split('\n\n'):
 def field(k):return re.search(r'^'+k+r': (.*)$',st,re.M)[1]
 n=field('Package');assert n not in rows
 v=receipts[n]
 assert field('Version')==v['version'] and field('Architecture')=='arm64' and field('SHA256')==v['sha256'] and field('Filename')==v['filename'] and int(field('Size'))==v['size']
 rows[n]=st
assert set(rows)==set(receipts)
import gzip,lzma
raw=(index/'Packages').read_bytes()
(index/'Packages.gz').write_bytes(gzip.compress(raw,mtime=0));(index/'Packages.xz').write_bytes(lzma.compress(raw,preset=6))
# The final production Release must be regenerated with the already maintained
# noble component and real archive signing key after approval, not replaced.
rel=root/'dists/l4t/Release'
args=['apt-ftparchive','-o','APT::FTPArchive::Release::Origin=Switch L4T private candidate','-o','APT::FTPArchive::Release::Label=Plasma 6.6 candidate','-o','APT::FTPArchive::Release::Suite=l4t','-o','APT::FTPArchive::Release::Codename=l4t','-o','APT::FTPArchive::Release::Architectures=arm64','-o','APT::FTPArchive::Release::Components=plasma66','release','dists/l4t']
with rel.open('wb') as f:subprocess.run(args,cwd=root,stdout=f,check=True)
release=rel.read_text()
assert 'Components: plasma66' in release and 'Architectures: arm64' in release
for path in [index/'Packages',index/'Packages.gz',index/'Packages.xz']:
 assert re.search(r'(?m)^\s*'+sha(path)+r'\s+'+str(path.stat().st_size)+r'\s+'+re.escape(path.relative_to(rel.parent).as_posix())+'$',release)
(root/'candidate-package-receipt.json').write_text(json.dumps(receipts,indent=2)+'\n')
(root/'README.candidate').write_text('Internal unsigned opt-in APT component. Not a public release. The ephemeral signing key used only in the isolated CI test is not a repository key. Production Release must combine existing noble + plasma66 and use the existing authorized archive key after source/license audit and owner approval.\n')
print('61 exact candidate packages, 40 runtime, 21 development; pool bytes',sum(v['size'] for v in receipts.values()),flush=True)

