import pathlib,subprocess,hashlib,json,re,sys
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/noble-extra-source-lock.json').read_text())
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir();src=out/'corresponding-source';src.mkdir()
def digest(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
receipt={}
for name,r in lock.items():
 text=subprocess.check_output(['apt-cache','showsrc',name],text=True)
 candidates=[]
 for para in text.split('\n\n'):
  if re.search(r'^Package: '+re.escape(name)+r'$',para,re.M) and re.search(r'^Version: '+re.escape(r['version'])+r'$',para,re.M):
   candidates.append(para)
 assert candidates,name
 def fields(para):
  lines=para.splitlines();i=lines.index('Checksums-Sha256:')
  a={}
  for line in lines[i+1:]:
   if not line.startswith(' '):break
   h,size,n=line.split();assert re.fullmatch('[a-f0-9]{64}',h) and pathlib.Path(n).name==n and n not in a
   a[n]={'sha256':h,'size':int(size)}
  return a
 expected=fields(candidates[0]);assert all(fields(c)==expected for c in candidates)
 assert expected[r['original']]['sha256']==r['sha256']
 (src/(name+'-signed-source-index.txt')).write_text(candidates[0]+'\n')
 dest=src/name;dest.mkdir()
 subprocess.run(['apt-get','source','--download-only',name+'='+r['version']],cwd=dest,check=True)
 assert {p.name for p in dest.iterdir() if p.is_file()}==set(expected)
 for n,entry in expected.items():
  p=dest/n;assert p.stat().st_size==entry['size'] and digest(p)==entry['sha256'],n
 dsc=[n for n in expected if n.endswith('.dsc')];assert len(dsc)==1
 subprocess.run(['dpkg-source','-x',str(dest/dsc[0]),str(out/name)],check=True)
 receipt[name]={'version':r['version'],'original':r['original'],'files':expected,'authentication':'Ubuntu ports signed apt source metadata and every source hash/size; Debian/Ubuntu patch series applied via dpkg-source'}
(out/'VERIFIED-NOBLE-EXTRAS.json').write_text(json.dumps(receipt,indent=2)+'\n')
