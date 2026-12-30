#!/usr/bin/env python3
"""Fetch pinned first-stage Qt module sources, apply/verify every applicable published patch."""
import hashlib,json,pathlib,subprocess,sys,tarfile
root=pathlib.Path(__file__).resolve().parent.parent
rows={r['filename']:r for r in json.loads((root/'reference/qtmodules-source-lock.json').read_text())}
modules=('qtshadertools','qtsvg','qtdeclarative')
def digest(p): return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
def check(p,row):
    if p.stat().st_size != row['size'] or digest(p)!=row['sha256']: raise SystemExit(f"Source mismatch: {p.name}")
def runpatch(d,p,mode,dry=False):
    args=['patch','--batch',mode,'--fuzz=0','-p1','-d',str(d)]
    if dry: args.append('--dry-run')
    subprocess.run(args,input=p.read_bytes(),check=True)
def main():
    if len(sys.argv) not in (2,3): raise SystemExit('Usage: prepare-qtmodules.py NEW_WORKDIR [VERIFIED_CACHE]')
    out=pathlib.Path(sys.argv[1]).resolve(); out.mkdir()
    cache=pathlib.Path(sys.argv[2]).resolve() if len(sys.argv)==3 else None
    src=out/'source'; src.mkdir()
    receipt=[]
    for m in modules:
        for name in [m+'-everywhere-src-6.10.3.tar.xz']+[n for n in rows if f'-{m}-6.10' in n]:
            row=rows[name]; p=src/name
            if cache:
                import shutil; shutil.copyfile(cache/name,p)
            else:
                subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','300','--proto','=https','--proto-redir','=https',row['url'],'-o',str(p)],check=True)
            check(p,row); receipt.append(dict(name=name,sha256=row['sha256']))
        d=out/(m+'-everywhere-src-6.10.3')
        with tarfile.open(src/(d.name+'.tar.xz')) as t:
            if any(pathlib.PurePosixPath(v.name).parts[0]!=d.name for v in t.getmembers()): raise SystemExit('Unexpected tar root')
            t.extractall(out,filter='data')
        if m=='qtsvg':
            for n in ['CVE-2026-6210-qtsvg-6.10.diff']+[f'CVE-2026-8168-qtsvg-6.10-{i:04}.diff' for i in range(5)]:
                p=src/n
                if n.endswith('0001.diff'):
                    old=b'     QSvgRefCounter<QSvgPaintStyleProperty> m_style;\n'
                    new=b'     QSvgPaintStyleProperty *m_style;\n'
                    raw=p.read_bytes(); assert raw.count(old)==1
                    p=src/'CVE-2026-8168-qtsvg-6.10-0001-context.diff'
                    p.write_bytes(raw.replace(old,new))
                    assert digest(p)=='b03ff8a5b24775e6e010a8e8c28c2087181d666096db041fa35d36d46b12cf40'
                    receipt.append(dict(name=p.name,sha256=digest(p),status='context-only adaptation, unchanged +/- lines'))
                runpatch(d,p,'--forward')
                receipt.append(dict(name=n,status='applied'))
        if m=='qtdeclarative':
            # 2025 CVEs already upstream in 6.10.3. Verify exact reverse hunks;
            # the first patch's test has subsequent contextual evolution.
            n='CVE-2025-12385-qtdeclarative-6.10-0001.diff'; raw=(src/n).read_bytes()
            runtime,tests=raw.split(b'diff --git a/tests/',1)
            p=src/'CVE-2025-12385-qtdeclarative-runtime-only.diff'; p.write_bytes(runtime)
            runpatch(d,p,'--reverse',True)
            expected=[x[1:] for x in tests.splitlines() if x.startswith(b'+') and not x.startswith(b'+++')]
            assert len(expected)==81
            actual=(d/'tests/auto/quick/qquicktext/tst_qquicktext.cpp').read_bytes()
            assert all(x in actual for x in expected)
            receipt.append(dict(name=n,status='already present: exact runtime reverse and all 81 test addition lines'))
            for n in ['CVE-2025-12385-qtdeclarative-6.10-0002.diff','CVE-2025-14576-qtdeclarative-6.10.diff']:
                runpatch(d,src/n,'--reverse',True);receipt.append(dict(name=n,status='already present'))
            n='CVE-2026-79616-qtdeclarative-6.10.diff'; runpatch(d,src/n,'--forward');receipt.append(dict(name=n,status='applied'))
    (out/'VERIFIED-MODULE-SOURCES.json').write_text(json.dumps(receipt,indent=2)+'\n')
if __name__=='__main__': main()
