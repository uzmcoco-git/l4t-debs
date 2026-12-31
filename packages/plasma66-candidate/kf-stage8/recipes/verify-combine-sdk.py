#!/usr/bin/env python3
import hashlib,pathlib,re,stat,subprocess,sys,tarfile,zipfile,shutil,json,collections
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
prefix=pathlib.PurePosixPath('opt/switch-plasma6')
qt=prefix/'qt-6.10.3';kf=prefix/'kf6-6.24.1';wl=prefix/'wayland-1.26.0'
def inside(n,p):return pathlib.PurePosixPath(n)==p or p in pathlib.PurePosixPath(n).parents
def verify(raw,out,checksum,manifest_name,tar_name,entry_count,file_count,expected_counts):
    assert digest(raw)==checksum
    expected=manifest((root/'reference'/manifest_name).read_text());assert len(expected)==entry_count
    out.mkdir()
    with zipfile.ZipFile(raw) as z:
        assert len(z.namelist())==entry_count+1 and set(z.namelist())==set(expected)|{'SHA256SUMS'}
        assert z.testzip() is None and manifest(z.read('SHA256SUMS').decode())==expected
        for i in z.infolist():
            assert not i.is_dir() and not stat.S_ISLNK(i.external_attr>>16)
            if i.filename in expected:assert hashlib.sha256(z.read(i)).hexdigest()==expected[i.filename]
        rows=manifest(z.read('payload.sha256').decode())
        with tarfile.open(fileobj=z.open(tar_name),mode='r|gz') as t:
            seen=set()
            for m in t:
                p=pathlib.PurePosixPath(m.name)
                assert not p.is_absolute() and '..' not in p.parts and any(inside(p,q) for q in (qt,kf,wl)),m.name
                assert m.isdir() or m.isfile() or m.issym() or m.islnk()
                assert p not in seen;seen.add(p)
                t.extract(m,out,filter='data')
    counts=collections.Counter()
    paths={p.relative_to(out).as_posix():p for p in out.rglob('*') if p.is_file() and not p.is_symlink()}
    assert len(rows)==file_count and set(paths)==set(rows)
    for n,p in paths.items():
        assert digest(p)==rows[n],n
        with p.open('rb') as f:
            if f.read(4)!=b'\x7fELF':continue
        assert 'AArch64' in subprocess.check_output(['readelf','-h',str(p)],text=True)
        v=subprocess.check_output(['readelf','--version-info',str(p)],text=True)
        assert all(tuple(map(int,x))<=(2,39) for x in re.findall(r'GLIBC_(\d+)\.(\d+)',v))
        counts[pathlib.PurePosixPath(n).parts[2]]+=1
    assert dict(counts)==expected_counts
    links={p.relative_to(out).as_posix():str(p.readlink()) for p in out.rglob('*') if p.is_symlink()}
    return rows,links
a,b,out=map(pathlib.Path,sys.argv[1:]);hw=out.parent/'qt-hardware-verified'
s7,s7links=verify(a,out,'74612b1ea2acc87ca3fc185ad9218e35dd847665df2b84125e1182ffa56b51d9','kf-stage7-artifact.sha256','kf-stage7-combined-payload.tar.gz',81,35409,{'qt-6.10.3':301,'kf6-6.24.1':180,'wayland-1.26.0':5})
h,hl=verify(b,hw,'cd7de4a51ddf4b2fcddb84981ecf79a96cd96c63263d78236f55aa2d6670f5aa','qt-hardware-artifact.sha256','qt-hardware-combined-payload.tar.gz',26,34680,{'qt-6.10.3':317,'kf6-6.24.1':135,'wayland-1.26.0':5})
# Both independent artifacts extend the same verified stage6 base. Compare
# files AND symbolic links, never copy the older KF6 prefix over stage7.
for old,new in ((s7,h),(s7links,hl)):
    assert all(new.get(n)==v for n,v in old.items() if inside(n,qt))
    assert all(old.get(n)==v for n,v in new.items() if inside(n,kf))
    assert {n:v for n,v in old.items() if inside(n,wl)}=={n:v for n,v in new.items() if inside(n,wl)}
shutil.rmtree(out/qt)
shutil.copytree(hw/qt,out/qt,symlinks=True)
combined=dict(s7,**{n:v for n,v in h.items() if inside(n,qt)})
combined_links=dict(s7links,**{n:v for n,v in hl.items() if inside(n,qt)})
assert len(combined)==36040
files={p.relative_to(out).as_posix():p for p in out.rglob('*') if p.is_file() and not p.is_symlink()}
links={p.relative_to(out).as_posix():str(p.readlink()) for p in out.rglob('*') if p.is_symlink()}
assert set(files)==set(combined) and links==combined_links
assert all(digest(p)==combined[n] for n,p in files.items())
receipt={'files':len(combined),'symlinks':len(links),'elf_counts':{'qt-6.10.3':317,'kf6-6.24.1':180,'wayland-1.26.0':5},'stage7_artifact_sha256':digest(a),'hardware_artifact_sha256':digest(b)}
(out.parent/'combined-sdk-verification.json').write_text(json.dumps(receipt,indent=2)+'\n')
print(receipt)
shutil.rmtree(hw)
