#!/usr/bin/env python3
"""Reproduce reviewed three-way merge, then verify the exact staged tree."""
import base64,gzip,json,subprocess,sys
from pathlib import Path
from stable_audit import audit,PINNED,run
here=Path(__file__).resolve().parent
repo=Path(sys.argv[1]).resolve()
expected=json.loads((here/'ubuntu-audit.json').read_text())
actual=audit(repo,PINNED)
assert actual['conflicts']==expected['conflicts'], 'conflict-stage source differs'
assert actual['source_trees']==expected['source_trees'], 'source tree mismatch'
supp=json.loads((here/'supplemental-replay.json').read_text())
paths=sorted(set(actual['conflicts'])|set(supp))
for p in paths:
    # Reset only reviewed files to vendor starting point; all other auto-merged paths are preserved.
    is_vendor=run(repo,'cat-file','-e','HEAD:'+p,allowed=(0,128))[1]==0
    if is_vendor:
        run(repo,'checkout','HEAD','--',p)
    else:
        run(repo,'rm','-f','--ignore-unmatch','--',p)
encoded=b''.join(p.read_bytes().strip() for p in sorted(here.glob('resolve.patch.gz.b64.*')))
patch=repo.parent/'reviewed-resolution.patch'
patch.write_bytes(gzip.decompress(base64.b64decode(encoded)))
run(repo,'apply','--check','--index',str(patch))
run(repo,'apply','--index',str(patch))
assert not run(repo,'ls-files','-u')[0].strip()
tree=run(repo,'write-tree')[0].strip()
assert tree=='82d7f6acf642e5a187e10285b893fb0cecc6c9dc',tree
print('Verified reviewed kernel source tree',tree)
run(repo,'commit','-m','Linux 4.9.337 candidate on current Switchroot L4T source')
