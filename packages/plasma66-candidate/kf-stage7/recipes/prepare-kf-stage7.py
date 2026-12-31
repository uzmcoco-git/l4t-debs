#!/usr/bin/env python3
import hashlib,json,pathlib,re,subprocess,sys,tarfile
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/kf-stage7-source-lock.json').read_text())
fp='1FA881591C26B276D7A5518EEAAF29B42A678C20';assert lock['signer_primary']==fp and lock['version']=='6.24.1'
assert lock['independent_authentication']['tool']=='GnuPG 2.4.7'
verify_pgp='--verify-pgp' in sys.argv[2:]
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir();src=out/'corresponding-source';src.mkdir()
gpg=out/'gpg';gpg.mkdir(mode=0o700)
args=['gpg','--batch','--no-auto-key-retrieve','--homedir',str(gpg)]
keyring=gpg/'pinned-release-key.gpg'
subprocess.run(args+['--output',str(keyring),'--dearmor',str(root/'reference/framework-release-key.asc')],check=True)
# This legacy release key has no importable UID on Noble. Verify the exact
# pinned key packets directly without relying on ambient keyrings or trustdb.
p=subprocess.check_output(args+['--with-colons','--show-keys',str(keyring)],text=True)
assert [s.split(':')[9] for s in p.splitlines() if s.startswith('fpr:')]==[fp,'E6D56D758B304D6FE27ABE1994757AC607FFD259']
def sha(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def fetch(url,p):
    subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','180','--proto','=https','--proto-redir','=https',url,'-o',str(p)],check=True)
for row in lock['sources']:
    n=row['file'];assert re.fullmatch(r'[a-z0-9-]+-6\.24\.1\.tar\.xz',n)
    assert row['primary']==fp and row['url']=='https://download.kde.org/stable/frameworks/6.24.1/'+n
    p=src/n;sig=src/(n+'.sig');fetch(row['url'],p);fetch(row['url']+'.sig',sig)
    assert p.stat().st_size==row['size'] and sha(p)==row['sha256'] and sha(sig)==row['sig_sha256']
    assert row['signing_key']==fp
    if verify_pgp:
        s=subprocess.check_output(args+['--no-default-keyring','--keyring',str(keyring),'--status-fd','1','--verify',str(sig),str(p)],text=True)
        v=[x.split() for x in s.splitlines() if x.startswith('[GNUPG:] VALIDSIG ')]
        assert len(v)==1 and v[0][2]==row['signing_key'] and fp in (v[0][2],v[0][-1])
    with tarfile.open(p) as t:
        assert all(pathlib.PurePosixPath(m.name).parts[0]==n.removesuffix('.tar.xz') for m in t.getmembers())
        t.extractall(out,filter='data')
    print('Verified exact SHA256 archive and detached signature bytes:',n,flush=True)
(out/'VERIFIED-KF-STAGE7-SOURCES.json').write_text(json.dumps(dict(lock,ci_verification='exact source and detached-signature SHA256; OpenPGP independently verified' if not verify_pgp else 'exact SHA256 and VALIDSIG'),indent=2)+'\n')
polkit=json.loads((root/'reference/polkit-source-lock.json').read_text())
assert polkit['primary']=='D81C0CB38EB725EF6691C385BB463350D6EF31EF' and polkit['version']=='0.201.1'
for k in ('archive','signature','public_key'):
    a=polkit[k];p=root/'reference'/a['filename'] if k=='public_key' else src/a['filename']
    if k!='public_key':fetch(a['url'],p)
    assert p.stat().st_size==a['size'] and sha(p)==a['sha256']
# This release key has a valid UID and modern RSA/SHA256, unlike the legacy KF key.
gpg2=out/'gpg-polkit';gpg2.mkdir(mode=0o700)
gargs=['gpg','--batch','--no-auto-key-retrieve','--homedir',str(gpg2)]
subprocess.run(gargs+['--import',str(root/'reference'/polkit['public_key']['filename'])],check=True)
status=subprocess.check_output(gargs+['--status-fd','1','--verify',str(src/polkit['signature']['filename']),str(src/polkit['archive']['filename'])],text=True)
valid=[x.split() for x in status.splitlines() if x.startswith('[GNUPG:] VALIDSIG ')]
assert len(valid)==1 and valid[0][2]==polkit['signing'] and valid[0][-1]==polkit['primary']
with tarfile.open(src/polkit['archive']['filename']) as t:
    assert all(pathlib.PurePosixPath(m.name).parts[0]=='polkit-qt-1-0.201.1' for m in t.getmembers())
    t.extractall(out,filter='data')
(out/'VERIFIED-POLKIT-SOURCE.json').write_text(json.dumps(polkit,indent=2)+'\n')

qca=json.loads((root/'reference/qca-source-lock.json').read_text())
assert qca['primary']=='CB9387521E1EE0127DA804843FDBB55084CC5D84' and qca['signing']=='994BCE565F5319CEA385EE9FB92A5F04EC949121' and qca['version']=='2.3.12'
for k in ('archive','signature','public_key'):
    a=qca[k];p=root/'reference'/a['filename'] if k=='public_key' else src/a['filename']
    if k!='public_key':fetch(a['url'],p)
    assert p.stat().st_size==a['size'] and sha(p)==a['sha256']
gpg3=out/'gpg-qca';gpg3.mkdir(mode=0o700)
gargs=['gpg','--batch','--no-auto-key-retrieve','--homedir',str(gpg3)]
subprocess.run(gargs+['--import',str(root/'reference'/qca['public_key']['filename'])],check=True)
status=subprocess.check_output(gargs+['--status-fd','1','--verify',str(src/qca['signature']['filename']),str(src/qca['archive']['filename'])],text=True)
valid=[x.split() for x in status.splitlines() if x.startswith('[GNUPG:] VALIDSIG ')]
assert len(valid)==1 and valid[0][2]==qca['signing'] and valid[0][-1]==qca['primary']
with tarfile.open(src/qca['archive']['filename']) as t:
    assert all(pathlib.PurePosixPath(m.name).parts[0]=='qca-2.3.12' for m in t.getmembers())
    t.extractall(out,filter='data')
(out/'VERIFIED-QCA-SOURCE.json').write_text(json.dumps(qca,indent=2)+'\n')
