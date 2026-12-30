#!/usr/bin/env python3
import hashlib,json,pathlib,sys,subprocess,tarfile,shutil
root=pathlib.Path(__file__).resolve().parent.parent
rows=json.loads((root/'reference/qtaddons-source-lock.json').read_text())
mods=['qttools','qt5compat','qtimageformats','qtwayland','qttranslations']
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir()
cache=pathlib.Path(sys.argv[2]).resolve() if len(sys.argv)==3 else None
src=out/'source';src.mkdir()
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
for r in rows:
    p=src/r['filename']
    if cache:shutil.copyfile(cache/p.name,p)
    else:subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','300','--proto','=https','--proto-redir','=https',r['url'],'-o',str(p)],check=True)
    assert p.stat().st_size==r['size'] and digest(p)==r['sha256'],p
for m in mods:
    d=out/(m+'-everywhere-src-6.10.3')
    with tarfile.open(src/(d.name+'.tar.xz')) as t:
        assert all(pathlib.PurePosixPath(v.name).parts[0]==d.name for v in t.getmembers())
        t.extractall(out,filter='data')
patches=['CVE-2026-9499-qt5compat-6.10.diff','CVE-2026-101201-qtqt5compat-6.10-0001.diff','CVE-2026-101201-qtqt5compat-6.10-0002.diff']
receipt=[]
d=out/'qt5compat-everywhere-src-6.10.3'
for n in patches:
    p=src/n
    args=['patch','--batch','--fuzz=0','-p1','-d',str(d)]
    if subprocess.run(args+['--forward','--dry-run'],input=p.read_bytes()).returncode==0:
        subprocess.run(args+['--forward'],input=p.read_bytes(),check=True);status='applied'
    elif subprocess.run(args+['--reverse','--dry-run'],input=p.read_bytes()).returncode==0:
        status='already present; exact reverse dry-run'
    else:raise SystemExit('CVE patch context mismatch '+n)
    receipt.append({'name':n,'sha256':digest(p),'status':status})
(out/'VERIFIED-ADDON-SOURCES.json').write_text(json.dumps({'sources':rows,'patches':receipt},indent=2)+'\n')
