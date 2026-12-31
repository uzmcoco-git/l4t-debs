#!/usr/bin/env python3
import hashlib,json,pathlib,re,subprocess,sys,tarfile,shutil
root=pathlib.Path(__file__).resolve().parent.parent/'reference';out=pathlib.Path(sys.argv[1]).resolve()
out.mkdir();src=out/'corresponding-source';src.mkdir()
def fetch(row, filename=None):
 n=filename or row.get('filename') or row['archive'];p=src/n
 assert pathlib.Path(n).name==n and row['url'].startswith(('https://codeload.github.com/','https://www.freedesktop.org/software/'))
 subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','180','--proto','=https','--proto-redir','=https',row['url'],'-o',str(p)],check=True)
 assert p.stat().st_size==row['size'] and hashlib.sha256(p.read_bytes()).hexdigest()==row['sha256'],p
 return p
def unpack(p,d):
 d.mkdir()
 with tarfile.open(p) as t:
  members=t.getmembers()
  tops={pathlib.PurePosixPath(m.name).parts[0] for m in members}
  assert len(tops)==1
  # This signed AppStream test fixture is deliberately a broken absolute link.
  # It is not needed for the library build; omit only that fixture on extraction.
  safe=[m for m in members if not (p.name.startswith('AppStream-') and m.issym() and m.linkname=='/nonexistent' and m.name.endswith('org.example.nonexistent-badlink.metainfo.xml'))]
  t.extractall(d,members=safe,filter='data')
 return d/next(iter(tops))
jxl=json.loads((root/'jxl-native-source-lock.json').read_text())
assert jxl['version']=='0.13.0'
paths={}
for row in jxl['sources']:
 p=fetch(row);paths[row['name']]=unpack(p,out/row['name'])
for n in ['brotli','highway']:
 to=paths['jxl']/'third_party'/n
 assert to.is_dir() and not list(to.iterdir())
 to.rmdir();shutil.move(paths[n],to)
# Exact original archives retained; source edits below are isolated build recipes.
(paths['jxl']).rename(out/'jxl-source')
for name in ['packagekitqt','appstream']:
 lock=json.loads((root/(name+'-source-lock.json')).read_text())
 p=fetch(lock['archive']);sig=fetch(lock['signature'])
 key=root/'debian-key.asc'
 assert hashlib.sha256(key.read_bytes()).hexdigest()=='240b7a8ffdc8e1db4a9ecfefe40396265c2630894f07ab4de96fd3ea0ee626fd'
 gpg=out/(name+'-gpg');gpg.mkdir(mode=0o700)
 args=['gpg','--batch','--no-auto-key-retrieve','--homedir',str(gpg)]
 subprocess.run(args+['--import',str(key)],check=True)
 v=subprocess.check_output(args+['--status-fd','1','--verify',str(sig),str(p)],text=True)
 valid=[line.split() for line in v.splitlines() if line.startswith('[GNUPG:] VALIDSIG ')]
 fp='D33A3F0CA16B0ACC51A60738494C8A5FBF4DECEB'
 assert len(valid)==1 and valid[0][2]==fp and valid[0][-1]==fp and lock['primary']==fp,valid
 (out/(name+'-signature.log')).write_text(v)
 unpack(p,out/name).rename(out/(name+'-source'))
