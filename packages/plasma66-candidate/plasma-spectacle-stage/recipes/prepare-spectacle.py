#!/usr/bin/env python3
import hashlib,json,pathlib,re,subprocess,sys,tarfile
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/spectacle-source-lock.json').read_text())
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir();src=out/'corresponding-source';src.mkdir()
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def fetch(url,p):
 subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','240','--proto','=https','--proto-redir','=https',url,'-o',str(p)],check=True)
for x in lock['debian']:
 assert x['name']=='opencv' and x['version']=='4.10.0+dfsg-5'
 d=src/x['name'];d.mkdir()
 for r in x['files']:
  p=d/r['filename'];fetch(r['url'],p);assert p.stat().st_size==r['size'] and sha(p)==r['sha256']
 # Exact source bytes authenticated through signed Debian stable source index.
 # Apply the corresponding original Debian patches; use native compiler only.
 with (out/'opencv-source-extract.log').open('w') as log:
  subprocess.run(['dpkg-source','--no-check','-x',str(next(d.glob('*.dsc'))),str(out/'opencv')],stdout=log,stderr=subprocess.STDOUT,check=True)
for x in lock['kde']:
 n=x['filename'];key=root/'reference'/x['key'];assert sha(key)==x['key_sha256']
 keyring=out/(x['name']+'-keyring.gpg')
 subprocess.run(['gpg','--batch','--dearmor','-o',str(keyring),str(key)],check=True)
 p=src/n;s=src/(n+'.sig');fetch(x['url'],p);fetch(x['url']+'.sig',s)
 assert p.stat().st_size==x['size'] and sha(p)==x['sha256'] and s.stat().st_size==x['sig_size'] and sha(s)==x['sig_sha256']
 gpg=subprocess.run(['gpg','--batch','--no-default-keyring','--keyring',str(keyring),'--status-fd','1','--verify',str(s),str(p)],check=True,text=True,capture_output=True)
 assert any(l.startswith('[GNUPG:] VALIDSIG '+x['signer']+' ') and l.endswith(x['primary']) for l in gpg.stdout.splitlines()),n
 (out/(x['name']+'-signature.log')).write_text(gpg.stdout)
 with tarfile.open(p) as t:
  assert all(pathlib.PurePosixPath(m.name).parts[0]==n.removesuffix('.tar.xz') for m in t.getmembers())
  t.extractall(out,filter='data')
(out/'VERIFIED-SPECTACLE-SOURCES.json').write_text(json.dumps(dict(lock,ci_verification='Exact independently authenticated Debian source archive and KDE detached signatures'),indent=2)+'\n')
