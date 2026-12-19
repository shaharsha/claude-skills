#!/usr/bin/env bash
# A copy of a repository without the paths no reviewer may read, with a small git
# history of its own, for a run in a repository that holds such a path.
#
#   pair_mirror.sh <repo> <dest> [--base <rev>] [--base-name <ref>] [--head <rev>]
#                  [--without <rel path>]...
#
# Why: a denied path inside a repository is in its git objects too, so the whole
# git directory is denied with it (codex_lockdown.sh), and a reviewer there can
# read no history. On 2026-12-03 a Codex review in the live torque checkout, with
# nothing denied, ran an `rg` whose file list came back empty; it searched the
# whole repository and printed 147 lines of agent/bench, the benchmark answers.
#
# The copy: <dest> becomes a git repository whose commits hold the trees of
# <repo> at --base (when given) and at --head (default HEAD), minus every
# --without path (matched in any letter case: macOS folders ignore case), with the
# original author, dates and subject, so the same commits give the same shas on
# every run. Submodule pointers are kept, their contents are not. --base-name
# (origin/main, say) gets a ref of that name at the copy's base. When --head is
# HEAD, the uncommitted changes of <repo> (tracked edits and untracked, not
# ignored files; minus the --without paths) are copied in uncommitted too, so
# `git status` and `git diff` in the copy show what they show in <repo>.
#
# Prints MIRROR_BASE=<sha> (with --base), MIRROR_HEAD=<sha> and MIRROR_DIRTY=0|1.
# <dest> must not exist or be an earlier copy made by this script (it is rebuilt).
set -euo pipefail
{
usage() { sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
# The caller's git environment must reach neither repository: GIT_INDEX_FILE
# would have the copy's `git add` rewrite the caller's index, GIT_DIR would point
# the archive at another repository.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
      GIT_COMMON_DIR GIT_NAMESPACE GIT_CEILING_DIRECTORIES GIT_DISCOVERY_ACROSS_FILESYSTEM \
      GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS
[[ $# -ge 2 ]] || usage
REPO="$1"; DEST="$2"; shift 2
BASE_REV=""; BASE_NAME=""; HEAD_REV=""; WITHOUT=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --base)      [[ -n "${2:-}" ]] || usage; BASE_REV="$2"; shift 2 ;;
    --base-name) [[ -n "${2:-}" ]] || usage; BASE_NAME="$2"; shift 2 ;;
    --head)      [[ -n "${2:-}" ]] || usage; HEAD_REV="$2"; shift 2 ;;
    --without)   [[ -n "${2:-}" ]] || usage; WITHOUT+=("$2"); shift 2 ;;
    *) usage ;;
  esac
done
TOP="$(git -C "$REPO" rev-parse --show-toplevel 2>/dev/null)" || { echo "pair_mirror: not a git repository: $REPO" >&2; exit 66; }
for w in ${WITHOUT[@]+"${WITHOUT[@]}"}; do
  [[ "$w" != /* && "$w" != ..* && "$w" != . && "$w" != */../* ]] || { echo "pair_mirror: --without takes a path inside the repository: $w" >&2; exit 64; }
done
H="$(git -C "$TOP" rev-parse --verify -q "${HEAD_REV:-HEAD}^{commit}")" || { echo "pair_mirror: $TOP has no commit ${HEAD_REV:-HEAD}" >&2; exit 66; }
B=""
if [[ -n "$BASE_REV" ]]; then
  B="$(git -C "$TOP" rev-parse --verify -q "${BASE_REV}^{commit}")" || { echo "pair_mirror: $TOP has no commit $BASE_REV" >&2; exit 66; }
fi
CUR="$(git -C "$TOP" rev-parse HEAD)"

# Only a folder this script made may be rebuilt: never remove anything else, an
# empty folder included.
if [[ -e "$DEST" || -L "$DEST" ]]; then
  if [[ -L "$DEST" || ! -f "$DEST/.git/pair-mirror" ]]; then
    echo "pair_mirror: $DEST exists and is not a copy made by pair_mirror.sh" >&2; exit 64
  fi
  rm -rf "$DEST"
fi
mkdir "$DEST"
DEST="$(cd "$DEST" && pwd)"
git init -q "$DEST"
printf 'made by pair_mirror.sh from %s\n' "$TOP" > "$DEST/.git/pair-mirror"
# The copy's own git must run nothing configured in it: no hooks, no signing.
MG=(git -C "$DEST" -c core.hooksPath=/dev/null -c commit.gpgsign=false -c core.autocrlf=false -c core.fsmonitor=false)
# icase: on a case-insensitive disk, Agent/Bench and agent/bench are one folder.
EXCL=()
for w in ${WITHOUT[@]+"${WITHOUT[@]}"}; do EXCL+=(":(exclude,top,icase)$w"); done

fail() { echo "pair_mirror: $*" >&2; exit 71; }
clear_tree() { find "$DEST" -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} + || fail "could not clear $DEST"; }
# Writes the tree of one original commit (minus the excluded paths) and commits it;
# every step is checked, so a failure cannot leave the previous commit standing in.
commit_tree() {  # $1: the original commit; sets COMMITTED
  local c="$1" meta an ae ad cn ce cd subj
  clear_tree
  git -C "$TOP" archive --format=tar "$c" -- . ${EXCL[@]+"${EXCL[@]}"} | tar -x -C "$DEST" \
    || fail "could not write the tree of $c"
  "${MG[@]}" add -A -f . || fail "could not add the tree of $c"
  # Submodule pointers: git archive leaves them out; keep the pointer, not the contents.
  git -C "$TOP" ls-tree -r -z "$c" | python3 -c '
import sys
low = [w.rstrip("/").lower() for w in sys.argv[1:]]
for rec in sys.stdin.buffer.read().split(b"\0"):
    if not rec.startswith(b"160000 commit "):
        continue
    meta, path = rec.decode("utf-8", "surrogateescape").split("\t", 1)
    q = path.lower()
    if not any(q == w or q.startswith(w + "/") for w in low):
        # update-index --index-info -z: "mode sha<TAB>path" NUL-ended, bytes unchanged.
        sys.stdout.buffer.write(("160000 %s\t" % meta.split()[2]).encode() + path.encode("utf-8", "surrogateescape") + b"\0")
' ${WITHOUT[@]+"${WITHOUT[@]}"} | "${MG[@]}" update-index -z --index-info || fail "could not add the submodules of $c"
  meta="$(git -C "$TOP" show -s --format='%an%x09%ae%x09%aI%x09%cn%x09%ce%x09%cI' "$c")" || fail "could not read $c"
  IFS=$'\t' read -r an ae ad cn ce cd <<< "$meta"
  subj="$(git -C "$TOP" show -s --format=%s "$c")" || fail "could not read $c"
  GIT_AUTHOR_NAME="$an" GIT_AUTHOR_EMAIL="$ae" GIT_AUTHOR_DATE="$ad" \
  GIT_COMMITTER_NAME="$cn" GIT_COMMITTER_EMAIL="$ce" GIT_COMMITTER_DATE="$cd" \
    "${MG[@]}" commit -q --allow-empty -m "$subj" -m "Copy of $c from $TOP${WITHOUT[*]:+, without ${WITHOUT[*]}}." \
    || fail "could not commit the tree of $c"
  COMMITTED="$("${MG[@]}" rev-parse HEAD)" || fail "could not read the copy's HEAD"
}

MB=""
if [[ -n "$B" ]]; then
  commit_tree "$B"; MB="$COMMITTED"
  "${MG[@]}" branch -q base || fail "could not name the base"
fi
commit_tree "$H"; MH="$COMMITTED"
[[ -n "$MB" && "$MH" == "$MB" ]] && fail "the head commit did not land"
# HEAD stands on the head commit by itself, so naming the base after the branch
# git init made (main, say) cannot move HEAD back to the base.
"${MG[@]}" update-ref --no-deref HEAD "$MH" || fail "could not detach HEAD"
# A symbolic base (origin/main) gets the same name here, so a prompt that says
# `git diff origin/main...HEAD` works in the copy as well.
if [[ -n "$MB" ]]; then
  for name in "$BASE_NAME" "$BASE_REV"; do
    [[ -n "$name" ]] || continue
    full="$(git -C "$TOP" rev-parse --symbolic-full-name "$name" 2>/dev/null || true)"
    if [[ "$full" == refs/* ]]; then "${MG[@]}" update-ref "$full" "$MB" || fail "could not name $full"; break; fi
  done
fi

# The uncommitted changes, when the head is what is checked out.
DIRTY=0
if [[ "$H" == "$CUR" ]]; then
  LIST="$(mktemp "${TMPDIR:-/tmp}/pair-mirror.XXXXXX")"
  python3 - "$TOP" "$DEST" "$LIST" ${WITHOUT[@]+"${WITHOUT[@]}"} <<'PY' || { rm -f "$LIST"; fail "could not list the uncommitted changes"; }
import os, subprocess, sys
top, dest, out, without = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4:]
low = [w.rstrip("/").lower() for w in without]
def kept(p):
    q = p.lower()
    return not any(q == w or q.startswith(w + "/") for w in low)
def git(*a):
    r = subprocess.run(["git", "-C", top, "-c", "core.fsmonitor=false", *a], capture_output=True, check=True)
    return [p for p in r.stdout.decode("utf-8", "surrogateescape").split("\0") if p]
# Against HEAD, so a change already staged counts too (ls-files --modified
# compares with the index and misses it); then the untracked, not ignored files.
changed = sorted(set(git("diff", "--no-renames", "--no-ext-diff", "--name-only", "-z", "HEAD", "--")
                     + git("ls-files", "-z", "--others", "--exclude-standard")))
copy = []
for p in changed:
    if not kept(p):
        continue
    src = os.path.join(top, p)
    if os.path.isdir(src) and not os.path.islink(src):
        continue  # a submodule: its .git points into the denied git directory
    if os.path.lexists(src):
        copy.append(p)
    else:
        t = os.path.join(dest, p)
        # lexists and islink first: a symlink to a folder is removed like a file.
        if os.path.islink(t) or (os.path.lexists(t) and not os.path.isdir(t)):
            os.remove(t)
open(out, "wb").write(b"".join(p.encode("utf-8", "surrogateescape") + b"\0" for p in copy))
PY
  if [[ -s "$LIST" ]]; then
    (cd "$TOP" && tar -c --null -T "$LIST" -f -) | tar -x -C "$DEST" || { rm -f "$LIST"; fail "could not copy the uncommitted changes"; }
  fi
  rm -f "$LIST"
  [[ -n "$("${MG[@]}" status --porcelain)" ]] && DIRTY=1
fi
[[ "$("${MG[@]}" rev-parse HEAD)" == "$MH" ]] || fail "HEAD moved off the head commit"
[[ -n "$MB" ]] && echo "MIRROR_BASE=$MB"
echo "MIRROR_HEAD=$MH"
echo "MIRROR_SOURCE_HEAD=$H"
echo "MIRROR_DIRTY=$DIRTY"
exit 0
}
