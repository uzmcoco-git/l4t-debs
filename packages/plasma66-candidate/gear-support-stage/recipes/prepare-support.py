#!/usr/bin/env python3
import pathlib,hashlib,subprocess,json,sys
root=pathlib.Path(__file__).resolve().parent.parent
lock=json.loads((root/'reference/gear-support-source-lock.json').read_text())
out=pathlib.Path(sys.argv[1]).resolve();out.mkdir();corr=out/'corresponding-source';corr.mkdir()
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
for row in lock['sources']:
 name=row['name'];d=corr/name;d.mkdir()
 for f in row['files']:
  url=f['url'];assert url.startswith(('https://ports.ubuntu.com/ubuntu-ports/pool/','https://deb.debian.org/debian/pool/'))
  n=f['filename'];assert pathlib.PurePosixPath(n).name==n
  p=d/n;subprocess.run(['curl','--fail','--location','--silent','--show-error','--retry','3','--max-time','180','--proto','=https','--proto-redir','=https',url,'-o',str(p)],check=True)
  assert sha(p)==f['sha256'] and p.stat().st_size==f['size'],n
 dsc=next(d.glob('*.dsc'));args=['dpkg-source','--no-check']
 if row['skip_debian_patches']:args.append('--skip-patches')
 args+=['-x',str(dsc),str(out/name)]
 r=subprocess.run(args,check=True,text=True,capture_output=True)
 (out/(name+'-source-extract.log')).write_text(r.stdout+r.stderr)
 print('Exact previously authenticated source package:',name,row['version'],flush=True)
(out/'VERIFIED-GEAR-SUPPORT-SOURCES.json').write_text(json.dumps(dict(lock,ci_verification='Exact SHA256/byte length of all files listed by previously authenticated signed archive source indexes; native compile only'),indent=2)+'\n')
