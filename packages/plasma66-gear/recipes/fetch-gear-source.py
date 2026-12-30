#!/usr/bin/env python3
"""Fetch exact official checksum-pinned and OpenPGP-authenticated Gear source."""
import hashlib,json,pathlib,subprocess,sys,urllib.request
if len(sys.argv)!=3: raise SystemExit("Usage: fetch-gear-source.py APP EXISTING_EMPTY_WORKDIR")
name=sys.argv[1]; work=pathlib.Path(sys.argv[2]).resolve(strict=True)
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/gear-25.12.4-source-lock.json').read_text())
entry=next((r for r in lock['sources'] if r['name']==name),None)
if not entry: raise SystemExit("Unknown locked source")
def download(url,path,digest=None):
    if not url.startswith('https://'): raise SystemExit("HTTPS required")
    with urllib.request.urlopen(url,timeout=90) as r:
        if not r.geturl().startswith('https://'): raise SystemExit("Insecure redirect")
        data=r.read()
    if digest and hashlib.sha256(data).hexdigest()!=digest: raise SystemExit(f"SHA256 mismatch: {path.name}")
    with path.open('xb') as f: f.write(data)
archive=work/entry['url'].rsplit('/',1)[1]
sig=archive.with_name(archive.name+'.sig')
key=work/'gear-release-key.asc'
download(entry['url'],archive,entry['sha256'])
download(entry['url']+'.sig',sig)
download(lock['public_key_url'],key,lock['public_key_sha256'])
# sqv prints verified signing CERTIFICATE primary fingerprint (not just an
# untrusted issuer field). Must equal the release page's exact fingerprint.
p=subprocess.run(['sqv','--keyring',str(key),str(sig),str(archive)],check=True,text=True,capture_output=True)
if p.stdout.strip()!=lock['signer_primary']: raise SystemExit("Wrong signing certificate")
print("Official SHA256 and detached signature verified:",archive.name)
