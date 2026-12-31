import hashlib,json,pathlib,tarfile,subprocess,sys
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/qt-hardware-source-lock.json').read_text())
assert lock['version']=='6.10.3'
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir();d=out/'corresponding-source';d.mkdir()
for r in lock['sources']:
 p=d/r['filename'];assert r['url']=='https://download.qt.io/archive/qt/6.10/6.10.3/submodules/'+p.name
 subprocess.run(['curl','-fLsS','--retry','3','--max-time','180','--proto','=https','--proto-redir','=https',r['url'],'-o',str(p)],check=True)
 with p.open('rb') as f:assert hashlib.file_digest(f,'sha256').hexdigest()==r['sha256']
 assert p.stat().st_size==r['size']
 with tarfile.open(p) as t:
  assert all(pathlib.PurePosixPath(x.name).parts[0]==p.name.removesuffix('.tar.xz') for x in t.getmembers())
  t.extractall(out,filter='data')
 print('Verified official Qt source',p.name,flush=True)
(out/'VERIFIED-QT-HARDWARE-SOURCES.json').write_text(json.dumps(lock,indent=2)+'\n')
