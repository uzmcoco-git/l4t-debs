#!/usr/bin/env python3
"""Replay a pinned stable snapshot onto a vendor snapshot with an explicit common base."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

PINNED = {
    "base": "e186413178a3d6a4d5c92ef5bced2e0b589a4649",
    "target": "87a72e81764d2fc5411706c551462d61cdb97660",
    "vendor": "b325e381f9e29b41e80256b5a3e45773ddd6fb77",
}
ENV = dict(os.environ, LC_ALL="C", GIT_AUTHOR_NAME="Snapshot audit",
           GIT_AUTHOR_EMAIL="audit@example.invalid",
           GIT_COMMITTER_NAME="Snapshot audit",
           GIT_COMMITTER_EMAIL="audit@example.invalid",
           GIT_AUTHOR_DATE="2000-01-01T00:00:00+00:00",
           GIT_COMMITTER_DATE="2000-01-01T00:00:00+00:00")


def run(repo, *args, input_text=None, allowed=(0,)):
    proc = subprocess.run(["git", "-C", str(repo), *args], env=ENV,
                          input=input_text, text=True, capture_output=True)
    if proc.returncode not in allowed:
        raise RuntimeError(f"git {args[0]} failed ({proc.returncode}): {proc.stderr}")
    return proc.stdout, proc.returncode


def audit(repo, pins):
    # Require a fresh source repository with no checked-out branch.
    if run(repo, "status", "--porcelain")[0].strip():
        raise RuntimeError("source worktree/index is not empty")
    if run(repo, "rev-parse", "--verify", "HEAD", allowed=(0, 128))[1] == 0:
        raise RuntimeError("use a fresh, unchecked-out repository")
    trees = {}
    for name, sha in pins.items():
        if run(repo, "rev-parse", f"{sha}^{{commit}}")[0].strip() != sha:
            raise RuntimeError(f"{name} ref does not match lock")
        trees[name] = run(repo, "rev-parse", f"{sha}^{{tree}}")[0].strip()
    base = run(repo, "commit-tree", trees["base"], input_text="audit base\n")[0].strip()
    vendor = run(repo, "commit-tree", trees["vendor"], "-p", base,
                 input_text="audit vendor\n")[0].strip()
    target = run(repo, "commit-tree", trees["target"], "-p", base,
                 input_text="audit target\n")[0].strip()
    run(repo, "checkout", "--detach", vendor)
    output, rc = run(repo, "-c", "merge.conflictStyle=diff3",
                     "-c", "merge.renames=true", "-c", "merge.renameLimit=10000",
                     "merge", "--no-commit", "--no-ff", "-s", "ort", target,
                     allowed=(0, 1))
    conflicts = {}
    for entry in run(repo, "ls-files", "-u", "-z")[0].split("\0"):
        if not entry:
            continue
        metadata, path = entry.split("\t", 1)
        mode, sha, stage = metadata.split(" ")
        conflicts.setdefault(path, {})[stage] = {"mode": mode, "blob": sha}
    if rc and not conflicts:
        raise RuntimeError("merge returned failure without index conflicts")
    changed = run(repo, "diff", "--name-only", "-z", "--no-renames", base, target)[0]
    staged = run(repo, "diff", "--cached", "--name-only", "-z", "--no-renames", "--diff-filter=ACDMRT", vendor)[0]
    report = {
        "schema": 1, "source_commits": pins, "source_trees": trees,
        "git_version": run(repo, "--version")[0].strip(),
        "upstream_changed_paths": sum(bool(x) for x in changed.split("\0")),
        "staged_nonconflict_paths": sum(bool(x) for x in staged.split("\0") if x not in conflicts),
        "conflict_path_count": len(conflicts), "conflicts": conflicts,
        "status": "BLOCKED_UNREVIEWED" if conflicts else "MERGE_CLEAN_REVIEW_REQUIRED",
        "compilation_authorized": False,
    }
    if not conflicts:
        report["candidate_tree"] = run(repo, "write-tree")[0].strip()
    return report


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("repo", type=Path)
    args.add_argument("report", type=Path)
    options = args.parse_args()
    try:
        result = audit(options.repo, PINNED)
    except (RuntimeError, OSError, ValueError) as exc:
        print(f"Audit failed: {exc}", file=sys.stderr)
        return 3
    options.report.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print(f"{result['status']}: {result['conflict_path_count']} unresolved paths")
    # Even a clean merge is not a tested or reviewed kernel.
    return 2 if result["conflict_path_count"] else 0


if __name__ == "__main__":
    sys.exit(main())
