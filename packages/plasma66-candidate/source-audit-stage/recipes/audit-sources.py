#!/usr/bin/env python3
# Internal source-completeness inventory. Never publishes or signs a repository.
import pathlib,hashlib,zipfile,tarfile,subprocess,sys,json,re,collections,shutil,os
lock,checkout,out=map(lambda x:pathlib.Path(x).resolve(),sys.argv[1:]);out.mkdir()
sources=out/'sources';sources.mkdir();metadata=out/'metadata';metadata.mkdir();notices=out/'notices';notices.mkdir()
scratch=out.parent/'current-audit-artifact.zip';assert not scratch.exists()
stages=json.loads(lock.read_text());assert len(stages)==31 and len(set(x['id'] for x in stages))==31 and len(set(x['stage'] for x in stages))==31
catalog=[];source_by_sha={};summary=[]
def sha(p):
 with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def safe_part(s):return re.sub(r'[^A-Za-z0-9._+~-]','_',s)
def save(z,name,dest):
 dest.parent.mkdir(parents=True,exist_ok=True)
 with z.open(name) as f,dest.open('wb') as o:shutil.copyfileobj(f,o)
 return sha(dest)
archive_suffix=('.tar.xz','.tar.gz','.tar.bz2','.tgz','.tar.zst','.tar.lz')
def license_member(name):
 q=pathlib.PurePosixPath(name)
 if q.name.lower() in ('copyright','notice','license','licence','copying','copying.lib','copying.lesser','license.txt','license.md','copyright.txt','notice.txt','copying.txt','third-party-notices.txt','third_party_notices.txt'):return True
 if re.match(r'^(license|licence|copying|copyright|notice)([-_.]|$)',q.name,re.I):return True
 return any(x.lower() in ('licenses','licences','license','licence') for x in q.parts[:-1])
def read_notices(archive,digest):
 rows=[];problem=None
 try:
  with tarfile.open(archive,mode='r|*') as t:
   for m in t:
    if not m.isfile() or m.size>2*1024*1024 or not license_member(m.name):continue
    p=pathlib.PurePosixPath(m.name)
    if p.is_absolute() or '..' in p.parts:continue
    b=t.extractfile(m).read();h=hashlib.sha256(b).hexdigest()
    dest=notices/h/safe_part(p.name);dest.parent.mkdir(parents=True,exist_ok=True)
    if not dest.exists():dest.write_bytes(b)
    rows.append({'member':m.name,'sha256':h,'file':dest.relative_to(out).as_posix(),'size':len(b)})
 except (tarfile.TarError,OSError) as e:problem=type(e).__name__+': '+str(e)
 return rows,problem
def structured_expected(obj,where,expected):
 if isinstance(obj,list):
  for x in obj:structured_expected(x,where,expected)
 elif isinstance(obj,dict):
  url=obj.get('url') or obj.get('source_url') or obj.get('download_url')
  digest=obj.get('sha256') or obj.get('source_sha256') or obj.get('archive_sha256')
  n=obj.get('filename') or obj.get('archive') or obj.get('file')
  if isinstance(url,str) and url.startswith('https://') and isinstance(digest,str) and re.fullmatch('[0-9a-f]{64}',digest):
   if not isinstance(n,str):n=url.split('/')[-1].split('?')[0]
   if n.endswith(archive_suffix) or n.endswith(('.dsc','.diff.gz')):
    expected.setdefault(digest,{'filename':n,'url':url,'sha256':digest,'referred_by':where})
  for x in obj.values():structured_expected(x,where,expected)
for st in stages:
 stage=str(st['stage']);id=st['id'];h=st['sha256']
 data=subprocess.check_output(['gh','api',f'repos/{os.environ["GITHUB_REPOSITORY"]}/actions/artifacts/{id}'],text=True)
 meta=json.loads(data);assert meta['id']==id and meta['digest']=='sha256:'+h and not meta['expired']
 stage_dir=metadata/stage;stage_dir.mkdir()
 (stage_dir/'artifact.json').write_text(json.dumps({'id':id,'digest':meta['digest'],'size':meta['size_in_bytes'],'workflow_run':meta.get('workflow_run')},indent=2)+'\n')
 with scratch.open('wb') as f:subprocess.run(['gh','api',f'repos/{os.environ["GITHUB_REPOSITORY"]}/actions/artifacts/{id}/zip'],stdout=f,check=True)
 assert sha(scratch)==h
 expected={};found=[];missing_manifest=[]
 with zipfile.ZipFile(scratch) as z:
  assert len(z.namelist())==len(set(z.namelist()))
  manifest={}
  if 'SHA256SUMS' in z.namelist():
   for l in z.read('SHA256SUMS').decode().splitlines():
    a,n=l.split(maxsplit=1);n=pathlib.PurePosixPath(n).as_posix();manifest[n]=a
   missing_manifest=sorted(set(manifest)-set(z.namelist()))
  # Include all actual source/recipe metadata, and never mistake an SDK payload
  # or compiled fixture for corresponding source. Exact ZIP digest is primary.
  for n in z.namelist():
   q=pathlib.PurePosixPath(n)
   if q.is_absolute() or '..' in q.parts or n.endswith('/'):continue
   name=q.name.lower()
   if (name.endswith(('.json','.sha256','.py','.sh','.patch','.diff','.asc','.sig','.cmake','.yml','.yaml','.txt')) or 'signature' in name or 'source-extract' in name) and not name.startswith(('payload','new-elf','runtime-','ownership-')) and not name.endswith('-ownership.json'):
    if z.getinfo(n).file_size>16*1024*1024:continue
    dest=stage_dir/'metadata'/q
    dig=save(z,n,dest)
    if n in manifest:assert manifest[n]==dig
    if n.endswith('.json'):
     try:structured_expected(json.loads(dest.read_text()),n,expected)
     except (ValueError,UnicodeDecodeError):pass
  for n in z.namelist():
   q=pathlib.PurePosixPath(n);name=q.name.lower()
   if q.is_absolute() or '..' in q.parts or n.endswith('/'):continue
   is_src=any(x.lower() in ('corresponding-source','corresponding-sources','source-archives','sources') for x in q.parts[:-1])
   archive=name.endswith(archive_suffix)
   if not (is_src or archive):continue
   if archive and any(x in name for x in ('payload','combined-sdk','sdk.tar','fixture','smoke','review')):continue
   if not archive and not name.endswith(('.dsc','.sig','.asc','.patch','.diff','.diff.gz')):continue
   if not is_src and not archive:continue
   tmp=out.parent/'current-source-file';assert not tmp.exists()
   dig=save(z,n,tmp)
   if n in manifest:assert manifest[n]==dig
   dest=sources/dig/safe_part(q.name);dest.parent.mkdir(parents=True,exist_ok=True)
   if dest.exists():assert sha(dest)==dig;tmp.unlink()
   else:tmp.rename(dest)
   found.append(dig)
   if dig not in source_by_sha:
    rows,problem=(read_notices(dest,dig) if archive else ([],None))
    source_by_sha[dig]={'sha256':dig,'size':dest.stat().st_size,'file':dest.relative_to(out).as_posix(),'archive':archive,'notices':rows,'notice_error':problem,'references':[]}
   source_by_sha[dig]['references'].append({'stage':stage,'artifact':id,'entry':n})
  missing=[v for dig,v in expected.items() if dig not in found]
  summary.append({'stage':stage,'artifact':id,'artifact_sha256':h,'found_source_files':len(found),'structured_expected_sources':len(expected),'not_in_this_artifact':missing,'omitted_manifest_entries':missing_manifest})
 scratch.unlink()
 print(stage,'source files',len(found),'structured expected',len(expected),'unresolved',len(missing),flush=True)
# Copy only tracked build recipes/reference material, not production package pool.
recipe_dir=out/'build-recipes';recipe_dir.mkdir()
for p in (checkout/'packages/plasma66-candidate').rglob('*'):
 if p.is_file() and not p.is_symlink() and p.stat().st_size<=16*1024*1024:
  q=recipe_dir/p.relative_to(checkout);q.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,q)
for p in (checkout/'.github/workflows').glob('plasma66-*.yml'):
 q=recipe_dir/p.relative_to(checkout);q.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,q)
all_missing={}
for st in summary:
 for x in st['not_in_this_artifact']:
  if x['sha256'] not in source_by_sha:all_missing[x['sha256']]=x
(out/'source-catalog.json').write_text(json.dumps({'stages':summary,'sources':list(source_by_sha.values()),'unresolved_structured_sources':list(all_missing.values()),'notice_review_required':[v['file'] for v in source_by_sha.values() if v['archive'] and (not v['notices'] or v['notice_error'])]},indent=2)+'\n')
(out/'README.audit').write_text('Internal corresponding-source inventory from exact accepted build artifacts. This is NOT a legal compliance certification or public release. Raw source archives and upstream license/copyright/notice texts are copied byte-for-byte when present. Missing lock-referenced originals and any unstructured source receipts require separate review/download and exact source-to-DEB copyright mapping before release. Build recipes are from the immutable candidate commit used here; artifact metadata records original build commit.\n')
print('Sources found:',len(source_by_sha),'unique; structured source digests unresolved:',len(all_missing),flush=True)

