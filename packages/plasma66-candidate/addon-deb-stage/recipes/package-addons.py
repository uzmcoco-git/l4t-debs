#!/usr/bin/env python3
# Reuse the immutable core DEBs; package each accepted add-on source separately.
import pathlib,sys,os,subprocess,hashlib,stat,json,collections,re,shutil,zipfile,tarfile
base,core,artdir,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:]);out.mkdir()
pfx=pathlib.Path('/opt/switch-plasma6');source=base/pfx.relative_to('/')
assert pfx.is_dir() and source.is_dir()
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def discover_manifest_bytes(z,n):
 if n in z.namelist():return z.read(n)
 if n=='discover-private-rpath.patch':return z.read('corresponding-source/discover-private-rpath.patch')
 if n=='discover-CMakeLists.original':
  with tarfile.open(fileobj=z.open('corresponding-source/discover-6.6.7.tar.xz'),mode='r:xz') as t:
   m=[m for m in t if m.name.count('/')==1 and m.name.endswith('/CMakeLists.txt')];assert len(m)==1
   return t.extractfile(m[0]).read()
 raise KeyError(n)
def zipped(path,h):
 assert sha(path)==h
 z=zipfile.ZipFile(path);assert z.testzip() is None
 checks={}
 for l in z.read('SHA256SUMS').decode().splitlines():
  k,n=l.split('  ',1);n=pathlib.PurePosixPath(n).as_posix()
  assert n not in checks;checks[n]=k
  if path.name=='discover.zip':assert hashlib.sha256(discover_manifest_bytes(z,n)).hexdigest()==k,n
  else:
   with z.open(n) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==k,n
 missing={'discover-private-rpath.patch','discover-CMakeLists.original'} if path.name=='discover.zip' else set()
 assert set(z.namelist())==(set(checks)|{'SHA256SUMS'})-missing and len(z.namelist())==len(checks)+1-len(missing)
 return z
z=zipped(core,'975ff21b0d368b388a746e6b8a5e5d0c90e612c718f414a9d46ea5db8349fbe3')
coreowners=json.loads(z.read('package-payload-ownership.json'))
versions={k:v['version'] for k,v in json.loads(z.read('package-receipt.json')).items()}
assert len(coreowners)==80036 and len(versions)==12
entries={pathlib.Path(k):dict(v,source=str(base/pathlib.Path(k).relative_to('/')),core=True) for k,v in coreowners.items()}
specs={
 'discover':('708a2bd6d83b20cf7c928485909cbccaaa897c763f80b66a3ff824e615a904f6','plasma-discover-6.6.7',{'discover':'6.6.7'}),
 'foundation':('f7b5d1e7058564812ef14f88f7420e26fc9b5344c1559a857c598b79fd6c3c4a','gear-25.12.4',{'ark':'25.12.4','baloo-widgets':'25.12.4','kate':'25.12.4','kcalc':'25.12.4','konsole':'25.12.4','libkexiv2':'25.12.4'}),
 'filemanager':('91969a1a1127d8d4abe46ffcc582e2af240425cb6e79afbe04cfa09dea120416','gear-file-manager-25.12.4',{'dolphin':'25.12.4','kdegraphics-mobipocket':'25.12.4','libkdcraw':'25.12.4'}),
 'support':('e5941c7a5f35936051c9638b9e721d198dbeeac9c9821d9e194d86ee2fb4a58b','gear-support-qt6',{'kcolorpicker':'0.3.1','kdsoap':'2.2.0+dfsg','kdsoap-ws-discovery-client':'0.4.0','kimageannotator':'0.7.1','kio-fuse':'5.1.0','packagekit-qt':'1.1.1','phonon-backend-vlc':'0.12.0','phonon':'4.12.0'}),
 'device':('796f8d1c6b30b8c79fb7e8d63334bfc034e490ada21e905c530f8ef0423f528d','plasma-device-6.6.7',{'kscreen':'6.6.7','plasma-integration':'6.6.7','plasma-nm':'6.6.7','plasma-pa':'6.6.7','powerdevil':'6.6.7'}),
 'media':('c8cac7e223bb2c8e4e034d3a0350222848a5a5993bb4a8c7f06173ec6f664b6b','gear-media-25.12.4',{'kio-extras':'25.12.4','gwenview':'25.12.4','okular':'25.12.4'}),
 'spectacle':('5f3b453de228d3e4b6b7b6fc6339c942b2b81db1762e0c6f7d3ab4b1e37947cf','plasma-spectacle-6.6.7',{'opencv':'4.10.0+dfsg','kquickimageeditor':'0.6.2.1','spectacle':'6.6.7'}),
 'accessories':('137149ee299d336f59d4a4895fe2ef77b2a3d37313f50e9c6ffc401dea74d277','plasma-accessories-6.6.7',{'bluedevil':'6.6.7','breeze-gtk':'6.6.7','kde-gtk-config':'6.6.7','xdg-desktop-portal-kde':'6.6.7'}),
}
def devel(rel):
 a=rel.parts
 return a[0] in ('include','mkspecs','metatypes') or a[:2] in (('lib','cmake'),('lib','pkgconfig'),('share','pkgconfig'),('share','ECM')) or (a[0]=='lib' and rel.suffix in ('.a','.prl','.la'))
for archive,(digest,component,modules) in specs.items():
 z=zipped(artdir/(archive+'.zip'),digest)
 assert {x.removesuffix('-ownership.json') for x in z.namelist() if x.endswith('-ownership.json')}==set(modules)
 for mod,upstream in modules.items():
  n='switch-plasma66-'+mod;v=upstream+'-1+24.04'
  versions[n]=v;versions[n+'-dev']=v
  j=json.loads(z.read(mod+'-ownership.json'))
  for kind,fields in [('sha256',j['files']),('link',j['links'])]:
   for k,value in fields.items():
    path=pathlib.Path(k);assert path.is_relative_to(pfx/component) and path not in entries
    package=n+'-dev' if devel(path.relative_to(pfx/component)) else n
    entries[path]={kind:value,'source':str(base/path.relative_to('/')),'package':package,'core':False,'module':mod}
assert len(entries)==80036+2785+398+635+1989+3257+863+346+276
# No path in any accepted source may be dropped or assigned twice; verify both copies.
actual={pfx/p.relative_to(source) for p in source.rglob('*') if p.is_file() or p.is_symlink()}
assert actual==set(entries)
for path,e in entries.items():
 src=pathlib.Path(e['source'])
 if 'link' in e:
  assert src.is_symlink() and path.is_symlink() and str(src.readlink())==str(path.readlink())==e['link'] and not src.readlink().is_absolute()
  assert src.resolve().is_relative_to(source)
 else:
  assert not src.is_symlink() and sha(src)==sha(path)==e['sha256'] and stat.S_IMODE(src.stat().st_mode)&0o6000==0
# Runtime symlinks needing a dev target follow that target to the SDK.
for path,e in entries.items():
 if e['core'] or 'link' not in e or e['package'].endswith('-dev'):continue
 target=path.resolve()
 if target in entries and entries[target]['package'].endswith('-dev'):e['package']+='-dev'
owned=collections.defaultdict(list);elfs=collections.defaultdict(list);sonames={};privateneeded=collections.defaultdict(set)
for path,e in entries.items():
 n=e['package']
 if not e['core']:owned[n].append(path)
 if 'sha256' not in e or n.endswith('-dev'):continue
 with path.open('rb') as f:
  if f.read(4)!=b'\x7fELF':continue
 dyn=subprocess.check_output(['readelf','-d',str(path)],text=True)
 if '(NEEDED)' in dyn and not e['core']:elfs[n].append(path)
 for soname in re.findall(r'\(SONAME\).*?\[([^]]+)\]',dyn):
  assert soname not in sonames or sonames[soname][0]==n,(path,soname,sonames.get(soname))
  sonames[soname]=(n,versions[n])
debian=out/'dependency-work'/'debian';debian.mkdir(parents=True)
control='Source: switch-plasma66-addons\nSection: kde\nPriority: optional\nMaintainer: Switch L4T Packaging <packages@localhost>\nStandards-Version: 4.6.2\n\n'
for n in sorted(set(owned)|set(v['package'] for v in coreowners.values())):
 control+=f'Package: {n}\nArchitecture: arm64\nDescription: Private Switch Plasma 6.6 candidate\n\n'
(debian/'control').write_text(control)
data=[]
for soname,(n,v) in sorted(sonames.items()):
 m=re.fullmatch(r'(.+)\.so\.(.+)',soname)
 if m:data.append(f'{m.group(1)} {m.group(2)} {n} (= {v})')
(debian/'shlibs.local').write_text('\n'.join(data)+'\n')
libdirs=sorted(str(p/'lib') for p in pfx.iterdir() if (p/'lib').is_dir())
libdirs.append(str(pfx/'plasma-discover-6.6.7/lib/plasma-discover'))
declared={}
for n,paths in elfs.items():
 with (out/(n+'-ldd.log')).open('w') as log:
  for p in paths:
   r=subprocess.check_output(['ldd',str(p)],text=True);assert 'not found' not in r and 'libQt5' not in r,(p,r);log.write(str(p)+'\n'+r+'\n')
   for lib,dest in re.findall(r'(\S+)\s+=>\s+(\S+)',r):
    if lib.startswith('libQt6'):assert dest.startswith(str(pfx/'qt-6.10.3/lib')+'/'),(p,lib,dest)
    if not dest.startswith(str(pfx)+'/'):continue
    owner=entries.get(pathlib.Path(dest),entries.get(pathlib.Path(dest).resolve()))
    assert owner is not None,(lib,dest)
    dep=owner['package'];assert not dep.endswith('-dev'),(p,dest)
    if dep!=n:privateneeded[n].add(f'{dep} (= {versions[dep]})')
 args=['dpkg-shlibdeps','-O','-x'+n]+['-l'+d for d in libdirs]+['-e'+str(f) for f in paths]
 r=subprocess.run(args,cwd=debian.parent,text=True,capture_output=True)
 (out/(n+'-shlibdeps.log')).write_text(r.stdout+r.stderr)
 assert r.returncode==0,(n,r.stderr[-3000:])
 dep=next((l.removeprefix('shlibs:Depends=') for l in r.stdout.splitlines() if l.startswith('shlibs:Depends=')),'')
 declared[n]=sorted(set(x.strip() for x in dep.split(',') if x.strip())|privateneeded[n])
# Explicit data, D-Bus and dynamically loaded plugin dependencies.
extra={
 'discover':['switch-plasma66-desktop-core','packagekit','flatpak','fwupd'],
 'spectacle':['switch-plasma66-desktop-core','switch-plasma66-kquickimageeditor'],
 'kquickimageeditor':['switch-plasma66-opencv'],
 'dolphin':['switch-plasma66-baloo-widgets','switch-plasma66-konsole','switch-plasma66-desktop-core','shared-mime-info'],
 'ark':['p7zip-full','zip','unzip','switch-plasma66-desktop-core'],
 'kate':['switch-plasma66-desktop-core','switch-plasma66-konsole'],
 'kcalc':['switch-plasma66-desktop-core'],
 'konsole':['switch-plasma66-desktop-core'],
 'kscreen':['switch-plasma66-desktop-core'],
 'plasma-integration':['switch-plasma66-desktop-core'],
 'plasma-nm':['switch-plasma66-desktop-core','network-manager','mobile-broadband-provider-info'],
 'plasma-pa':['switch-plasma66-desktop-core','pulseaudio | pipewire-pulse','sound-theme-freedesktop'],
 'powerdevil':['switch-plasma66-desktop-core','upower'],
 'phonon-backend-vlc':['switch-plasma66-phonon','vlc-plugin-base','vlc-plugin-video-output'],
 'kio-fuse':['fuse3','switch-plasma66-desktop-core'],
 'packagekit-qt':['packagekit'],
 'kio-extras':['switch-plasma66-desktop-core','switch-plasma66-kdsoap-ws-discovery-client','switch-plasma66-libkdcraw'],
 'gwenview':['switch-plasma66-desktop-core','switch-plasma66-kimageannotator','switch-plasma66-kio-extras'],
 'okular':['switch-plasma66-desktop-core','switch-plasma66-phonon','switch-plasma66-phonon-backend-vlc','switch-plasma66-kio-extras','poppler-data'],
 'bluedevil':['switch-plasma66-desktop-core','bluez','bluez-obexd'],
 'breeze-gtk':['gtk2-engines-pixbuf'],
 'kde-gtk-config':['switch-plasma66-desktop-core','switch-plasma66-breeze-gtk','xsettingsd','gsettings-desktop-schemas'],
 'xdg-desktop-portal-kde':['switch-plasma66-desktop-core','switch-plasma66-kio-fuse','xdg-desktop-portal'],
}
roots=out/'roots';roots.mkdir()
receipt={}
for n,paths in sorted(owned.items()):
 v=versions[n];root=roots/n;root.mkdir()
 for p in paths:
  e=entries[p];dst=root/p.relative_to('/');dst.parent.mkdir(parents=True,exist_ok=True)
  if 'link' in e:dst.symlink_to(e['link'])
  else:shutil.copy2(e['source'],dst)
 subs=set(declared.get(n,[]))
 mod=entries[paths[0]]['module']
 if n.endswith('-dev'):
  runtime=n.removesuffix('-dev');subs.add(f'{runtime} (= {v})')
  for k in ('switch-plasma66-qt6-dev','switch-plasma66-kf6-dev','switch-plasma66-desktop-core-dev'):
   subs.add(f'{k} (= {versions[k]})')
  for dep in privateneeded.get(runtime,[]):
   k=dep.split(' (',1)[0]+'-dev'
   if k in owned or k in {x['package'] for x in coreowners.values()}:subs.add(f'{k} (= {versions[k]})')
 else:
  for dep in extra.get(mod,[]):
   subs.add(f'{dep} (= {versions[dep]})' if dep in versions else dep)
 info=root/'DEBIAN';info.mkdir();doc=root/'usr/share/doc'/n;doc.mkdir(parents=True)
 (doc/'README.Switch-candidate').write_text('Native Ubuntu Noble ARM64 staging package. Original independently authenticated source and payload ownership in immutable CI input '+mod+'; no global session or privileged service activation. Not a public repository release or Switch hardware test.\n')
 size=int(subprocess.check_output(['du','-sk',str(root)],text=True).split()[0]);subs=sorted(subs)
 ctl=f'Package: {n}\nVersion: {v}\nArchitecture: arm64\nMaintainer: Switch L4T Packaging <packages@localhost>\nSection: kde\nPriority: optional\nInstalled-Size: {size}\n'
 if subs:ctl+='Depends: '+', '.join(subs)+'\n'
 ctl+=f'Description: Switch private Plasma 6.6 candidate {mod}\n Native Noble ARM64 staging package, private /opt paths only.\n'
 (info/'control').write_text(ctl)
 fname=out/f'{n}_{v}_arm64.deb';subprocess.run(['dpkg-deb','--root-owner-group','-Zxz','-z5','--build',str(root),str(fname)],check=True)
 receipt[n]={'version':v,'files':len(paths),'depends':subs,'deb':fname.name,'sha256':sha(fname),'size':fname.stat().st_size}
 shutil.rmtree(root);print(n,len(paths),fname.stat().st_size,flush=True)
new={str(p):{k:v for k,v in e.items() if k not in ('source','core')} for p,e in entries.items() if not e['core']}
assert len(new)==10549 and sum(x['files'] for x in receipt.values())==len(new)
(out/'package-receipt.json').write_text(json.dumps(receipt,indent=2)+'\n')
(out/'package-payload-ownership.json').write_text(json.dumps(new,indent=2)+'\n')
(out/'private-shlibs.local').write_text((debian/'shlibs.local').read_text())
(out/'runtime-payload.sha256').write_text(''.join(e['sha256']+'  '+k+'\n' for k,e in sorted(new.items()) if 'sha256' in e and not e['package'].endswith('-dev')))
(out/'runtime-links.json').write_text(json.dumps({k:e['link'] for k,e in new.items() if 'link'in e and not e['package'].endswith('-dev')},indent=2)+'\n')

