#!/usr/bin/env python3
# Internal native staging; not an APT publication or device installation.
import pathlib,sys,os,subprocess,hashlib,stat,json,collections,re,shutil
base,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:]);out.mkdir()
pfx=pathlib.Path('/opt/switch-plasma6');assert pfx.is_dir()
specs={
 'wayland-1.26.0':('switch-plasma66-wayland','1.26.0-1+24.04'),
 'qt-6.10.3':('switch-plasma66-qt6','6.10.3-1+24.04'),
 'kf6-6.24.1':('switch-plasma66-kf6','6.24.1-1+24.04'),
 'plasma-helpers-6.6.7':('switch-plasma66-helpers','6.6.7-1+24.04'),
 'plasma-extras-6.6.7':('switch-plasma66-extras','6.6.7-1+24.04'),
 'plasma-6.6.7':('switch-plasma66-desktop-core','6.6.7-1+24.04'),
}
source=base/pfx.relative_to('/')
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
entries={};owned={};elfs=collections.defaultdict(list);sonames={};privateneeded=collections.defaultdict(set)
def devel(rel):
 a=rel.parts
 return a[0] in ('include','mkspecs','metatypes') or a[:2] in (('lib','cmake'),('lib','pkgconfig'),('share','pkgconfig'),('share','ECM')) or (a[0]=='lib' and rel.suffix in ('.a','.prl','.la'))
for component,(name,ver) in specs.items():
 for src in sorted((source/component).rglob('*')):
  if not(src.is_file() or src.is_symlink()):continue
  rel=src.relative_to(source/component);path=pfx/component/rel
  package=name+'-dev' if devel(rel) else name
  if src.is_symlink():
   target=src.readlink();assert not target.is_absolute()
   resolve=(src.parent/target).resolve();assert resolve.is_relative_to(source)
   entries[path]={'link':str(target),'source':str(src),'package':package}
  else:
   assert stat.S_IMODE(src.stat().st_mode)&0o6000==0,path
   entries[path]={'sha256':sha(src),'source':str(src),'package':package}
# Close development-only link dependencies without removing any original bytes.
for path,e in entries.items():
 if 'link' not in e or e['package'].endswith('-dev'):continue
 target=(path.parent/e['link']).resolve()
 if target in entries and entries[target]['package'].endswith('-dev'):
  e['package']+='-dev'
assert len(entries)==55096+24940
for path,e in entries.items():
 owned.setdefault(e['package'],[]).append(path)
 if 'sha256' not in e or e['package'].endswith('-dev'):continue
 with path.open('rb') as f:
  if f.read(4)!=b'\x7fELF':continue
 dyn=subprocess.check_output(['readelf','-d',str(path)],text=True)
 if '(NEEDED)' in dyn:elfs[e['package']].append(path)
 for n in re.findall(r'\(SONAME\).*?\[([^]]+)\]',dyn):
  assert n not in sonames or sonames[n][0]==e['package'],(path,n,sonames.get(n))
  sonames[n]=(e['package'],specs[path.relative_to(pfx).parts[0]][1])
# Canonical isolated SDK paths intentionally are not registered in system ldconfig.
debian=out/'dependency-work'/'debian';debian.mkdir(parents=True)
control='Source: switch-plasma66-candidate\nSection: kde\nPriority: optional\nMaintainer: Switch L4T Packaging <packages@localhost>\nStandards-Version: 4.6.2\n\n'
for k,(n,v) in specs.items():
 for suffix in ('','-dev'):
  control+=f'Package: {n}{suffix}\nArchitecture: arm64\nDescription: Private Switch Plasma 6.6 candidate\n\n'
(debian/'control').write_text(control)
data=[]
for soname,(n,v) in sorted(sonames.items()):
 m=re.fullmatch(r'(.+)\.so\.(.+)',soname)
 if m:data.append(f'{m.group(1)} {m.group(2)} {n} (= {v})')
(debian/'shlibs.local').write_text('\n'.join(data)+'\n')
libdirs=[str(pfx/k/'lib') for k in specs]
declared={}
versions=dict(specs.values())
for n,paths in elfs.items():
 # Require real resolution of every dynamic ELF and account for even
 # unversioned private NEEDED libraries not represented by shlibs format.
 with (out/(n+'-ldd.log')).open('w') as log:
  for f in paths:
   r=subprocess.check_output(['ldd',str(f)],text=True);assert 'not found' not in r and 'libQt5' not in r,(f,r);log.write(str(f)+'\n'+r+'\n')
   for lib,dest in re.findall(r'(\S+)\s+=>\s+(\S+)',r):
    if not dest.startswith(str(pfx)+'/'):continue
    owner=entries.get(pathlib.Path(dest),entries.get(pathlib.Path(dest).resolve()))
    assert owner is not None,(lib,dest)
    dep=owner['package'];assert not dep.endswith('-dev'),(f,dest)
    if dep!=n:privateneeded[n].add(f'{dep} (= {versions[dep]})')
 args=['dpkg-shlibdeps','-O','-x'+n]+['-l'+d for d in libdirs]+['-e'+str(f) for f in paths]
 r=subprocess.run(args,cwd=debian.parent,text=True,capture_output=True)
 (out/(n+'-shlibdeps.log')).write_text(r.stdout+r.stderr)
 assert r.returncode==0,(n,r.stderr[-3000:])
 dep=next((l.removeprefix('shlibs:Depends=') for l in r.stdout.splitlines() if l.startswith('shlibs:Depends=')),'')
 declared[n]=sorted(set([x.strip() for x in dep.split(',') if x.strip()])|privateneeded[n])
print('All native linker dependencies resolved with real dpkg-shlibdeps and private SONAME map.',flush=True)
runtime_extra={'switch-plasma66-desktop-core':['dbus-user-session','dbus-x11','shared-mime-info','xdg-user-dirs','fonts-noto-core','fonts-noto-color-emoji','x11-xserver-utils','libgl1-mesa-dri','xauth']}
roots=out/'roots';roots.mkdir()
receipt={}
for component,(name,version) in specs.items():
 for suffix in ('','-dev'):
  n=name+suffix;paths=owned.get(n,[]);assert paths,n
  root=roots/n;root.mkdir()
  for path in paths:
   e=entries[path];dst=root/path.relative_to('/');dst.parent.mkdir(parents=True,exist_ok=True)
   if 'link' in e:dst.symlink_to(e['link'])
   else:shutil.copy2(e['source'],dst)
  subs=sorted(set(declared.get(n,[]))|set(runtime_extra.get(n,[])))
  if suffix:
   graph={'switch-plasma66-wayland':[],'switch-plasma66-qt6':['switch-plasma66-wayland'],'switch-plasma66-kf6':['switch-plasma66-qt6','switch-plasma66-wayland'],'switch-plasma66-helpers':['switch-plasma66-kf6','switch-plasma66-qt6'],'switch-plasma66-extras':['switch-plasma66-qt6'],'switch-plasma66-desktop-core':['switch-plasma66-kf6','switch-plasma66-helpers','switch-plasma66-extras','switch-plasma66-qt6','switch-plasma66-wayland']}
   subs=[f'{name} (= {version})']+[f'{dep}-dev (= {versions[dep]})' for dep in graph[name]]
  # This private SDK is intentionally coinstallable with the working Plasma5 packages.
  info=root/'DEBIAN';info.mkdir()
  doc=root/'usr/share/doc'/n;doc.mkdir(parents=True)
  (doc/'README.Switch-candidate').write_text('Native Ubuntu Noble ARM64 staging package. Not a full tested Switch desktop or public repository release. No global login entry, service activation, ldconfig edits, or system configuration changes. Payload from accepted Desktop CI artifact SHA256 a0f00a5071c8cb7036975e289481a12daaa90380fe85e19d165dbcd700f98168. Corresponding original sources, patches and signed build manifests in artifact chain.\n')
  size=int(subprocess.check_output(['du','-sk',str(root)],text=True).split()[0])
  text=f'Package: {n}\nVersion: {version}\nArchitecture: arm64\nMaintainer: Switch L4T Packaging <packages@localhost>\nSection: kde\nPriority: optional\nInstalled-Size: {size}\n'
  if subs:text+='Depends: '+', '.join(subs)+'\n'
  text+=f'Description: Switch private Plasma 6.6 candidate {component}'+(' development files' if suffix else ' runtime files')+'\n Native Noble ARM64 staging package, private /opt paths only.\n'
  (info/'control').write_text(text)
  fname=out/f'{n}_{version}_arm64.deb';subprocess.run(['dpkg-deb','--root-owner-group','-Zxz','-z5','--build',str(root),str(fname)],check=True)
  receipt[n]={'version':version,'files':len(paths),'depends':subs,'deb':fname.name,'sha256':sha(fname),'size':fname.stat().st_size}
  print(n,len(paths),fname.stat().st_size,flush=True)
  shutil.rmtree(root)
# Verify every one of the signed/staged original payload files and links is assigned once.
assert sum(x['files'] for x in receipt.values())==len(entries)
(out/'package-receipt.json').write_text(json.dumps(receipt,indent=2)+'\n')
(out/'package-payload-ownership.json').write_text(json.dumps({str(k):{x:v for x,v in e.items() if x!='source'} for k,e in entries.items()},indent=2)+'\n')
(out/'private-shlibs.local').write_text((debian/'shlibs.local').read_text())
(out/'runtime-payload.sha256').write_text(''.join(e['sha256']+'  '+str(k)+'\n' for k,e in sorted(entries.items()) if 'sha256' in e and not e['package'].endswith('-dev')))
(out/'runtime-links.json').write_text(json.dumps({str(k):e['link'] for k,e in entries.items() if 'link' in e and not e['package'].endswith('-dev')},indent=2)+'\n')
