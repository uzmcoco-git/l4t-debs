#!/usr/bin/env python3
"""Rebuild only the session wrapper and package control version, preserving raw tar spans."""
import argparse, hashlib, json, pathlib, shutil, subprocess, tarfile, tempfile
BASE_SHA="aa7f9b03ec7490fe33734b415444273bfc9faa31a4eb7f088f60c0e836993301"
BASE_VERSION=b"Version: 5.1.2-39+24.04\n"
NEXT_VERSION=b"Version: 5.1.2-40+24.04\n"
WRAPPER="usr/libexec/switch-bsp-indicator"
BASE_WRAPPER_SHA="7ce6d282f19051e3331f51ee45c6ff49a75aefe0fda972d1c18156ece11c9408"
HERE=pathlib.Path(__file__).resolve().parent
def sha(desc):
    h=hashlib.sha256()
    with pathlib.Path(desc).open("rb") as f:
        for b in iter(lambda:f.read(1024*1024),b""):h.update(b)
    return h.hexdigest()
def memsha(b):return hashlib.sha256(b).hexdigest()
def canon(n):
    p=pathlib.PurePosixPath(n)
    assert not p.is_absolute() and ".." not in p.parts
    return p.as_posix()
def members(path):
    result={}
    with tarfile.open(path) as t,path.open("rb") as raw:
        seq=t.getmembers()
        for i,m in enumerate(seq):
            n=canon(m.name)
            assert n not in result,n
            assert m.type in (tarfile.REGTYPE,tarfile.DIRTYPE,tarfile.SYMTYPE,tarfile.LNKTYPE),n
            end=seq[i+1].offset if i+1<len(seq) else m.offset_data+((m.size+511)//512)*512
            raw.seek(m.offset)
            row=dict(type=m.type.hex(),mode=m.mode,uid=m.uid,gid=m.gid,uname=m.uname,
                     gname=m.gname,mtime=m.mtime,size=m.size,link=m.linkname,pax=m.pax_headers,
                     raw_sha=memsha(raw.read(end-m.offset)))
            if m.isfile():row["content_sha"]=memsha(t.extractfile(m).read())
            result[n]=row
    return result
def rewrite(old,new,target,replace):
    before=members(old)
    assert target in before and before[target]["type"]=="30"
    with tarfile.open(old) as t,old.open("rb") as raw,new.open("xb") as out:
        seq=t.getmembers()
        for i,m in enumerate(seq):
            n=canon(m.name)
            if n==target:
                assert not m.pax_headers
                b=replace(t.extractfile(m).read())
                m.size=len(b)
                out.write(m.tobuf(format=tarfile.GNU_FORMAT)+b+b"\0"*((-len(b))%512))
            else:
                end=seq[i+1].offset if i+1<len(seq) else m.offset_data+((m.size+511)//512)*512
                raw.seek(m.offset);out.write(raw.read(end-m.offset))
        out.write(b"\0"*1024)
        out.write(b"\0"*((-out.tell())%10240))
    after=members(new)
    assert set(before)==set(after)
    for n in before:
        if n==target:
            oldrow,newrow=dict(before[n]),dict(after[n])
            for key in ("size","raw_sha","content_sha"):
                oldrow.pop(key);newrow.pop(key)
            assert oldrow==newrow,(n,oldrow,newrow)
        else:
            assert before[n]==after[n],f"Unexpected payload change: {n}"
    return dict(total_entries=len(before),unchanged_raw_entries=len(before)-1,changed=target,
                old_sha256=before[target]["content_sha"],new_sha256=after[target]["content_sha"])
def extract_tar(deb,cmd,output):
    with output.open("xb") as f:subprocess.run(["dpkg-deb",cmd,str(deb)],stdout=f,check=True)
def compress(file,output):
    subprocess.run(["zstd","-q","-19","-T1","-o",str(output),str(file)],check=True)
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("base",type=pathlib.Path)
    parser.add_argument("output",type=pathlib.Path)
    args=parser.parse_args()
    base=args.base.resolve();out=args.output.resolve()
    assert sha(base)==BASE_SHA,"unexpected base BSP"
    assert not out.exists()
    out.mkdir(parents=True)
    wrapper=(HERE/"switch-bsp-indicator").read_bytes()
    compile(wrapper,"switch-bsp-indicator","exec")
    with tempfile.TemporaryDirectory(dir=out) as tmp:
        work=pathlib.Path(tmp);control=work/"old-control.tar";data=work/"old-data.tar"
        extract_tar(base,"--ctrl-tarfile",control);extract_tar(base,"--fsys-tarfile",data)
        def update_control(b):
            assert b.count(BASE_VERSION)==1
            assert b.count(b"\nPre-Depends:")==1 and b"\nDepends:" not in b
            return b.replace(BASE_VERSION,NEXT_VERSION).replace(b"\nPre-Depends:",b"\nDepends: python3-pyqt5, python3-pyqt5.qtsvg\nPre-Depends:")
        def update_wrapper(b):
            assert memsha(b)==BASE_WRAPPER_SHA
            return wrapper
        ctrl_result=rewrite(control,work/"control.tar","control",update_control)
        data_result=rewrite(data,work/"data.tar",WRAPPER,update_wrapper)
        for n in ("control","data"):compress(work/(n+".tar"),work/(n+".tar.zst"))
        (work/"debian-binary").write_bytes(b"2.0\n")
        candidate=out/"switch-bsp_5.1.2-40+24.04_all.deb"
        subprocess.run(["ar","qcD",str(candidate),"debian-binary","control.tar.zst","data.tar.zst"],cwd=work,check=True)
        assert subprocess.check_output(["ar","t",str(candidate)],text=True).splitlines()==["debian-binary","control.tar.zst","data.tar.zst"]
        for n,cmd in (("control","--ctrl-tarfile"),("data","--fsys-tarfile")):
            unpack=work/(n+".check.tar")
            extract_tar(candidate,cmd,unpack)
            assert sha(unpack)==sha(work/(n+".tar")),n
        # Only the tested target wrapper is extracted for safe user-level
        # trial, with no Debian maintainer scripts invoked.
        shutil.copyfile(HERE/"switch-bsp-indicator",out/"switch-bsp-indicator")
        receipt=dict(status="CANDIDATE; not installed or published to main",
                     base_sha256=BASE_SHA,base_version="5.1.2-39+24.04",
                     candidate_sha256=sha(candidate),candidate_size=candidate.stat().st_size,
                     candidate_version="5.1.2-40+24.04",control=ctrl_result,data=data_result,
                     wrapper_sha256=memsha(wrapper),
                     zstd=subprocess.check_output(["zstd","--version"],text=True).strip(),
                     data_tar_sha256=sha(work/"data.tar"),
                     control_tar_sha256=sha(work/"control.tar"))
        (out/"BUILD-RECEIPT.json").write_text(json.dumps(receipt,ensure_ascii=False,indent=2)+"\n")
        print(json.dumps(receipt,ensure_ascii=False,indent=2))
if __name__=="__main__":main()
