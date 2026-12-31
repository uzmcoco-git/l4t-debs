#!/usr/bin/env python3
import hashlib, pathlib, re, stat, subprocess, sys, tarfile, zipfile
root=pathlib.Path(__file__).resolve().parent.parent
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def manifest(t):
    rows={}
    for l in t.splitlines():
        h,n=l.split('  ',1);assert re.fullmatch('[0-9a-f]{64}',h)
        p=pathlib.PurePosixPath(n);assert not p.is_absolute() and '..' not in p.parts
        n=p.as_posix();assert n not in rows;rows[n]=h
    return rows
raw,out=map(pathlib.Path,sys.argv[1:])
assert digest(raw)=='5a23a117d50670edbdd9c5b3d045d52a169aec735f5139ba7bda533eae1f73c9'
expected=manifest((root/'reference/kf-stage10-artifact.sha256').read_text());assert len(expected)==54
download=out.parent/'kf-stage10-inner';download.mkdir()
with zipfile.ZipFile(raw) as z:
    assert len(z.namelist())==55 and set(z.namelist())==set(expected)|{'SHA256SUMS'}
    assert z.testzip() is None
    assert manifest(z.read('SHA256SUMS').decode())==expected
    for i in z.infolist():
        assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
        if i.filename in expected:assert hashlib.sha256(z.read(i)).hexdigest()==expected[i.filename]
    z.extractall(download)
out.mkdir()
with tarfile.open(download/'kf-stage10-combined-payload.tar.gz') as t:
    prefixes=[pathlib.PurePosixPath('opt/switch-plasma6')/n for n in ('qt-6.10.3','wayland-1.26.0','kf6-6.24.1')]
    seen=set()
    for m in t.getmembers():
        p=pathlib.PurePosixPath(m.name)
        assert not p.is_absolute() and '..' not in p.parts and any(p==q or p in q.parents or q in p.parents for q in prefixes),m.name
        assert m.isdir() or m.isfile() or m.issym() or m.islnk()
        assert p not in seen;seen.add(p)
    t.extractall(out,filter='data')
files={p.relative_to(out).as_posix() for p in out.rglob('*') if p.is_file() and not p.is_symlink()}
rows=manifest((download/'payload.sha256').read_text())
assert len(rows)==39610 and files==set(rows)
count=0
for n,h in rows.items():
    p=out/n;assert digest(p)==h,n
    with p.open('rb') as f:
        if f.read(4)!=b'\x7fELF':continue
    assert 'AArch64' in subprocess.check_output(['readelf','-h',str(p)],text=True)
    vers=subprocess.check_output(['readelf','--version-info',str(p)],text=True)
    assert all(tuple(map(int,v))<=(2,39) for v in re.findall(r'GLIBC_(\d+)\.(\d+)',vers));count+=1
assert count==642
assert sum(x.is_symlink() for x in out.rglob('*'))==24571
print(f'Accepted Qt/KF stage10 SDK: {len(rows)} files, {count} ARM64 ELFs.')

