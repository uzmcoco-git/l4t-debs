#!/usr/bin/env python3
import hashlib,json,pathlib,re,subprocess,sys,tarfile
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/gear-file-manager-source-lock.json').read_text())
fp='BB3BBC09300B996BB6410F0DA46B764DA84B2EE8';signer='CC3A9DCD1869200ADDB6224C1289A87E760890E1'
assert lock['primary']==fp and lock['version']=='25.12.4'
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir();src=out/'corresponding-source';src.mkdir()
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def fetch(url,p):
 subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','180','--proto','=https','--proto-redir','=https',url,'-o',str(p)],check=True)
assert sha(root/'reference/gear-release-key.asc')==lock['public_key_sha256']
keyring=out/'release-keyring.gpg'
subprocess.run(['gpg','--batch','--yes','--dearmor','-o',str(keyring),str(root/'reference/gear-release-key.asc')],check=True)
for row in lock['verified']:
 n=row['filename'];assert re.fullmatch(r'[a-z0-9-]+-25\.12\.4\.tar\.xz',n)
 assert row['primary']==fp and row['signer']==signer
 assert row['url']=='https://download.kde.org/stable/release-service/25.12.4/src/'+n
 p=src/n;sig=src/(n+'.sig');fetch(row['url'],p);fetch(row['url']+'.sig',sig)
 assert p.stat().st_size==row['size'] and sha(p)==row['sha256'] and sig.stat().st_size==row['sig_size'] and sha(sig)==row['sig_sha256']
 gpg=subprocess.run(['gpg','--batch','--no-default-keyring','--keyring',str(keyring),'--status-fd','1','--verify',str(sig),str(p)],check=True,text=True,capture_output=True)
 assert any(l.startswith('[GNUPG:] VALIDSIG '+signer+' ') and l.endswith(fp) for l in gpg.stdout.splitlines()),n
 (out/(row['name']+'-signature.log')).write_text(gpg.stdout)
 with tarfile.open(p) as t:
  assert all(pathlib.PurePosixPath(m.name).parts[0]==n.removesuffix('.tar.xz') for m in t.getmembers())
  t.extractall(out,filter='data')
 print('Verified exact independently authenticated source and detached signature:',n,flush=True)
(out/'VERIFIED-GEAR-FILE-MANAGER-SOURCES.json').write_text(json.dumps(dict(lock,ci_verification='exact source and detached signature SHA256; independent OpenPGP verified'),indent=2)+'\n')
