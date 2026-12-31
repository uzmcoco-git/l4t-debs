#!/usr/bin/env python3
import pathlib,hashlib,tarfile,subprocess,sys,json
root=pathlib.Path(__file__).resolve().parent.parent
ref=root/'reference';lock=json.loads((ref/'plasma-helper-source-lock.json').read_text())
out=pathlib.Path(sys.argv[1]);out.mkdir();src=out/'corresponding-source';src.mkdir();gpg_home=out/'gpg-home';gpg_home.mkdir(mode=0o700)
def check(p,r):
 with p.open('rb') as f:assert hashlib.file_digest(f,'sha256').hexdigest()==r['sha256'],p
 assert p.stat().st_size==r['size'],p
for row in lock['sources']:
 arc,sig,key=[row[x] for x in ('archive','signature','key')]
 for r in arc,sig:
  p=src/r['file'];subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','180','--proto','=https','--proto-redir','=https',r['url'],'-o',str(p)],check=True);check(p,r)
 keyfile=ref/key['file'];check(keyfile,key)
 ring=out/(keyfile.stem+'.gpg')
 subprocess.run(['gpg','--batch','--dearmor','--output',str(ring),str(keyfile)],check=True)
 gpg=subprocess.check_output(['gpg','--batch','--homedir',str(gpg_home.resolve()),'--no-default-keyring','--no-auto-key-retrieve','--keyring',str(ring.resolve()),'--status-fd','1','--verify',str(src/sig['file']),str(src/arc['file'])],text=True)
 (out/(keyfile.stem+'-signature.log')).write_text(gpg)
 valid=[x.split() for x in gpg.splitlines() if x.startswith('[GNUPG:] VALIDSIG ')]
 assert len(valid)==1 and row['fingerprint'] in (valid[0][2],valid[0][-1]),valid
 name=arc['file'].removesuffix('.tar.xz')
 with tarfile.open(src/arc['file']) as t:
  assert all(pathlib.PurePosixPath(m.name).parts[0]==name for m in t.getmembers())
  t.extractall(out,filter='data')
 print('Verified exact source and detached signature VALIDSIG:',name,flush=True)
(out/'VERIFIED-PLASMA-HELPERS.json').write_text(json.dumps(lock,indent=2)+'\n')
