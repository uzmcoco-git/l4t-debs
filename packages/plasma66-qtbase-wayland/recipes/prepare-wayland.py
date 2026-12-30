#!/usr/bin/env python3
"""Authenticate Wayland release archive and detached signing cert, then extract."""
import hashlib,json,pathlib,shutil,subprocess,sys,tarfile
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/wayland-source-lock.json').read_text())
if len(sys.argv) not in (2,3):raise SystemExit('Usage: prepare-wayland.py NEW_OUTPUT [VERIFIED_CACHE]')
out=pathlib.Path(sys.argv[1]).resolve()
out.mkdir()
downloads=out/'downloads';downloads.mkdir()
cache=pathlib.Path(sys.argv[2]).resolve() if len(sys.argv)==3 else None
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def verify(p,row):
 if p.is_symlink() or not p.is_file() or p.stat().st_size!=row['size'] or digest(p)!=row['sha256']:raise SystemExit('Source mismatch: '+p.name)
 if 'sha512' in row:
  with p.open('rb') as f:
   if hashlib.file_digest(f,'sha512').hexdigest()!=row['sha512']:raise SystemExit('SHA512 mismatch: '+p.name)
for row in lock['files']:
 p=downloads/row['filename']
 if cache:shutil.copyfile(cache/row['filename'],p)
 else:
  subprocess.run(['curl','--proto','=https','--proto-redir','=https','--fail','--silent','--show-error','--location','--retry','3','--max-time','180',row['url'],'-o',str(p)],check=True)
 verify(p,row)
cert=downloads/lock['key']['filename']
shutil.copyfile(root/'reference'/lock['key']['filename'],cert)
verify(cert,lock['key'])
# GnuPG authenticates against the pinned public certificate only. No personal
# keyrings, no keyserver lookup or arbitrary trusted keys in CI.
gpg=out/'gpg';gpg.mkdir(mode=0o700)
kr=gpg/'release.gpg'
subprocess.run(['gpg','--homedir',str(gpg),'--batch','--dearmor','--output',str(kr),str(cert)],check=True)
p=subprocess.run(['gpg','--homedir',str(gpg),'--batch','--no-default-keyring','--keyring',str(kr),'--no-auto-key-retrieve','--no-auto-key-import','--status-fd','1','--verify',str(downloads/'wayland-1.26.0.tar.xz.sig'),str(downloads/'wayland-1.26.0.tar.xz')],check=True,text=True,capture_output=True)
valid=[l.split() for l in p.stdout.splitlines() if l.startswith('[GNUPG:] VALIDSIG ')]
if len(valid)!=1 or valid[0][2]!=lock['signing_fingerprint'] or valid[0][-1]!=lock['primary_fingerprint']:
 raise SystemExit('Unexpected signing identity: '+p.stdout)
(out/'signature-status.log').write_text(p.stdout+p.stderr)
arc=downloads/'wayland-1.26.0.tar.xz'
with tarfile.open(arc) as t:
 if any(not m.name or pathlib.PurePosixPath(m.name).parts[0]!='wayland-1.26.0' for m in t.getmembers()):raise SystemExit('Unexpected tar root')
 t.extractall(out,filter='data')
(out/'VERIFIED-WAYLAND-SOURCE.json').write_text(json.dumps(dict(version='1.26.0',source_sha256=digest(arc),signing_fingerprint=lock['signing_fingerprint'],primary_fingerprint=lock['primary_fingerprint'],signature_sha256=digest(downloads/'wayland-1.26.0.tar.xz.sig'),key_sha256=digest(cert)),indent=2)+'\n')
print('Official Wayland source checksum and detached signature verified.')
