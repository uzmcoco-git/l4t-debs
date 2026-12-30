#!/usr/bin/env python3
"""Prepare exact Qtbase 6.10.3 source + verified published Qtbase CVE patch set."""
import argparse, hashlib, json, pathlib, re, shutil, subprocess, tarfile
from pathlib import Path
HERE=Path(__file__).resolve().parents[1]
ORDER=["CVE-2026-19248-qtbase-6.10.diff","CVE-2026-76151-qtbase-6.10.diff",
       "CVE-2026-78253-qtbase-6.10.diff","CVE-2026-82292-qtbase-6.10.diff",
       "CVE-2026-16762-qtbase-6.10-0001.diff","CVE-2026-16762-qtbase-6.10-0002.diff"]
TARBALL="qtbase-everywhere-src-6.10.3.tar.xz"
def verify(path,row):
    if path.is_symlink() or not path.is_file() or path.stat().st_size!=row["size"]:
        raise ValueError("Missing/incorrect size: "+path.name)
    with path.open("rb") as f:
        if hashlib.file_digest(f,"sha256").hexdigest()!=row["sha256"]:
            raise ValueError("SHA256 mismatch "+path.name)
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("downloads",type=Path)
    p.add_argument("output",type=Path)
    p.add_argument("--fetch",action="store_true",help="download only exact pinned URLs")
    a=p.parse_args()
    downloads=a.downloads.resolve();out=a.output.absolute()
    if out.exists() or out.is_symlink() or out.parent.resolve()!=out.parent:
        p.error("output must be new and canonical")
    rows=json.loads((HERE/"reference/qtbase-source-lock.json").read_text())
    assert [x["filename"] for x in rows]==[TARBALL]+ORDER
    downloads.mkdir(parents=True,exist_ok=True)
    for row in rows:
        name=row["filename"];url=row["url"]
        assert re.fullmatch(r"[A-Za-z0-9.+-]+",name) and re.fullmatch(r"[a-f0-9]{64}",row["sha256"])
        assert url.startswith("https://download.qt.io/archive/qt/6.10/") and url.endswith("/"+name)
        path=downloads/name
        if a.fetch and not path.exists():
            tmp=downloads/(name+".part")
            if tmp.exists() or tmp.is_symlink():raise ValueError("Existing temporary file")
            try:
                subprocess.run(["curl","--proto","=https","--proto-redir","=https","--fail",
                                "--silent","--show-error","--location","--retry","2","--max-time","180",
                                url,"-o",str(tmp)],check=True)
                verify(tmp,row);tmp.rename(path)
            finally:
                if tmp.exists():tmp.unlink()
        verify(path,row)
    out.mkdir()
    try:
        with tarfile.open(downloads/TARBALL) as t:
            if not all(x.name.split("/")[0]=="qtbase-everywhere-src-6.10.3" for x in t):
                raise ValueError("Unexpected source tar layout")
            t.extractall(out,filter="data")
        src=out/"qtbase-everywhere-src-6.10.3"
        for name in ORDER:
            with (downloads/name).open("rb") as f:
                subprocess.run(["patch","--batch","--forward","--fuzz=0","-p1"],cwd=src,stdin=f,check=True)
        (out/"VERIFIED-SOURCE.json").write_text(json.dumps({"verified":True,"sources":rows,"patch_order":ORDER},indent=2)+"\n")
    except BaseException:
        shutil.rmtree(out)
        raise
    print("QTBASE SOURCE VERIFIED:",src)
if __name__=="__main__":main()

