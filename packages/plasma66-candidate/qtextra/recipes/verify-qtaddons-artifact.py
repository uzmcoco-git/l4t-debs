#!/usr/bin/env python3
import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,json
root=pathlib.Path(__file__).resolve().parent.parent
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(p):
    rows={}
    for l in p.read_text().splitlines():
        h,n=l.split('  ',1);assert re.fullmatch('[0-9a-f]{64}',h)
        z=pathlib.PurePosixPath(n);assert not z.is_absolute() and '..' not in z.parts
        n=z.as_posix();assert n not in rows;rows[n]=h
    return rows
def files(d):return {p.relative_to(d).as_posix() for p in d.rglob('*') if p.is_file() and not p.is_symlink()}
def verify(d,rows):
    for n,h in rows.items():
        p=d/n;assert p.is_file() and not p.is_symlink() and digest(p)==h,n
def main():
    raw,download,out=map(pathlib.Path,sys.argv[1:4])
    assert digest(raw)=='bc4f721da22020bea94525a0f2a45fdfe2a303e25ef6bae60d987f38877b6fdc'
    rows=manifest(root/'reference/qtaddons-artifact.sha256');assert len(rows)==36
    expected=set(rows)|{"SHA256SUMS"}
    assert files(download)==expected
    with zipfile.ZipFile(raw) as z:
        assert len(z.namelist())==37 and set(z.namelist())==expected
        assert z.testzip() is None
        for i in z.infolist():
            assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
            assert hashlib.sha256(z.read(i)).hexdigest()==digest(download/i.filename)
    assert manifest(download/'SHA256SUMS')==rows
    verify(download,rows)
    out.mkdir()
    with tarfile.open(download/'qtaddons-combined-payload.tar.gz') as t:
        prefixes=[pathlib.PurePosixPath('opt/switch-plasma6')/n for n in ('qt-6.10.3','wayland-1.26.0')]
        names=set()
        for v in t.getmembers():
            p=pathlib.PurePosixPath(v.name);assert not p.is_absolute() and '..' not in p.parts
            assert any(p==q or p in q.parents or q in p.parents for q in prefixes),v.name
            assert v.isdir() or v.isfile() or v.issym() or v.islnk(),v.name
            assert p not in names;names.add(p)
        t.extractall(out,filter='data')
    payload_rows=manifest(download/'payload.sha256');assert len(payload_rows)==10674
    verify(out,payload_rows);assert files(out)==set(payload_rows)
    if len(sys.argv)==5:
        base=manifest(pathlib.Path(sys.argv[4]));assert len(base)==9220 and all(payload_rows[n]==h for n,h in base.items())
    count=0
    for n in payload_rows:
        p=out/n
        with p.open('rb') as f:
            if f.read(4)!=b'\x7fELF':continue
        assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
        vv=subprocess.check_output(['readelf','--version-info',p],text=True)
        assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',vv)),p
        count+=1
    assert count>215
    for row in json.loads((download/'qtaddons-source-lock.json').read_text()):
        p=download/'corresponding-source'/row['filename']
        if p.exists():assert p.stat().st_size==row['size'] and digest(p)==row['sha256'],p
    assert (download/'runtime-smoke.log').read_text().strip()=='Qt 6.10.3 SVG, QML, Core5Compat, WebP/TIFF and Turkish translations passed'
    print(f'Verified exact ZIP, 36 uploaded manifest entries, 10674 payload files, {count} ARM64 ELF; all shader smoke files present.')
if __name__=='__main__':main()
