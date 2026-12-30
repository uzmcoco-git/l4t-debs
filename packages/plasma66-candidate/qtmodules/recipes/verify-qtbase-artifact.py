#!/usr/bin/env python3
"""Authenticate exact native Qtbase+Wayland artifact; validate both prefixes."""
import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,json
root=pathlib.Path(__file__).resolve().parent.parent
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(p):
    rows={}
    for l in p.read_text().splitlines():
        h,n=l.split('  ',1); assert re.fullmatch('[0-9a-f]{64}',h)
        z=pathlib.PurePosixPath(n); assert not z.is_absolute() and '..' not in z.parts
        n=z.as_posix(); assert n not in rows; rows[n]=h
    return rows
def verify(d,rows):
    for n,h in rows.items():
        p=d/n; assert not p.is_symlink() and p.is_file() and digest(p)==h,n
def files(d):return {p.relative_to(d).as_posix() for p in d.rglob('*') if p.is_file() and not p.is_symlink()}
def main():
    raw,download,out=map(pathlib.Path,sys.argv[1:])
    assert digest(raw)=='969ae7ddd192558045dc29f3625cdb98b00b698a202f3f7f14cbd1fe375ff397'
    rows=manifest(root/'reference/qtbase-artifact.sha256'); assert len(rows)==46
    expected=set(rows)|{'SHA256SUMS'}
    assert files(download)==expected
    with zipfile.ZipFile(raw) as z:
        assert len(z.namelist())==47 and set(z.namelist())==expected
        for i in z.infolist():
            assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
            assert hashlib.sha256(z.read(i)).hexdigest()==digest(download/i.filename)
    assert manifest(download/'SHA256SUMS')==rows
    verify(download,rows)
    out.mkdir()
    with tarfile.open(download/'qtbase-payload.tar.gz') as t:
        prefixes=[pathlib.PurePosixPath('payload/opt/switch-plasma6')/n for n in ('qt-6.10.3','wayland-1.26.0')]
        names=set()
        for v in t.getmembers():
            p=pathlib.PurePosixPath(v.name)
            assert not p.is_absolute() and '..' not in p.parts
            assert any(p==q or p in q.parents or q in p.parents for q in prefixes),v.name
            assert v.isdir() or v.isfile() or v.issym() or v.islnk(),v.name
            assert p not in names; names.add(p)
        t.extractall(out,filter='data')
    payload=out/'payload'; payload_rows=manifest(download/'payload.sha256')
    assert len(payload_rows)==4517
    verify(payload,payload_rows)
    assert files(payload)==set(payload_rows)
    count=0
    for n in payload_rows:
        p=payload/n
        with p.open('rb') as f:
            if f.read(4)!=b'\x7fELF':continue
        assert 'AArch64' in subprocess.check_output(['readelf','-h',p],text=True),p
        vv=subprocess.check_output(['readelf','--version-info',p],text=True)
        assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',vv)),p
        count+=1
    assert count>0
    for row in json.loads((download/'qtbase-source-lock.json').read_text()):
        p=download/'corresponding-source'/row['filename']; assert p.stat().st_size==row['size'] and digest(p)==row['sha256'],p
    wl=json.loads((download/'wayland-source-lock.json').read_text())
    for row in wl['files']+[wl['key']]:
        p=download/'corresponding-source'/row['filename']; assert p.stat().st_size==row['size'] and digest(p)==row['sha256'],p
    for log,platform in [('xcb-default-smoke.log','xcb'),('offscreen-smoke.log','offscreen')]:
        assert (download/log).read_text().strip()==f'Qt 6.10.3 QPA {platform}; public/private WaylandClient SDK and library load passed'
    print(f'Verified exact ZIP, 46 inner entries, 4517 payload files, {count} ARM64 ELF, paired SDK and source checks.')
if __name__=='__main__':main()
