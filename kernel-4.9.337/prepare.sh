#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(realpath -m "$1")
[[ ! -e "$root" ]]
mkdir -p "$root/kernel-4.9"
git -C "$root/kernel-4.9" init -q
git -C "$root/kernel-4.9" fetch --depth=1 https://github.com/theofficialgman/switch-l4t-kernel-4.9.git b325e381f9e29b41e80256b5a3e45773ddd6fb77
git -C "$root/kernel-4.9" fetch --depth=1 https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git e186413178a3d6a4d5c92ef5bced2e0b589a4649
git -C "$root/kernel-4.9" fetch --depth=1 https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git 87a72e81764d2fc5411706c551462d61cdb97660
python3 "$here/replay.py" "$root/kernel-4.9"
while read -r path url sha; do
  mkdir -p "$root/$path"
  git -C "$root/$path" init -q
  git -C "$root/$path" fetch --depth=1 "$url" "$sha"
  git -C "$root/$path" checkout --detach "$sha"
  test "$(git -C "$root/$path" rev-parse HEAD)" = "$sha"
done < "$here/sources.tsv"

python3 "$here/apply-ci-fixes.py" "$root"
