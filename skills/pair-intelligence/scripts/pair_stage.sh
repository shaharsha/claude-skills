#!/usr/bin/env bash
# Stage read-only snapshots of one or more repositories, each at a chosen ref,
# and any loose files, into one folder, with SHAS.md recording exactly what was
# staged. Point pair.sh --cwd at that folder: Gemini reads only under --cwd, and
# a review that spans several repositories, or a ref other than the checked-out
# one, otherwise means hand-building the folder (two sessions did, 2026-11-03/04).
#
#   bash scripts/pair_stage.sh [--exclude GLOB]... <dest> <spec>...
#
#   <spec>   <repo>[@<ref>][:<path>,<path>...]   a snapshot of a local clone
#            file:<path>                          a loose file or folder, copied
#            delta:<old>,<new>                    a revised file, copied, beside its
#                                                 diff from <old> (<copy>.diff)
#   <ref>    any git ref or sha; default: the remote's default branch as last
#            fetched (origin/HEAD), else HEAD. Nothing is fetched: run
#            `git -C <repo> fetch` first if it should be current. A remote ref
#            that is behind the remote gets a warning (one `git ls-remote`).
#            The same repository can be listed twice, at two refs.
#   <path>   limit the snapshot to these paths (default: the whole tree)
#   --exclude GLOB   leave out matching files (repeatable): '*.mp4', '*.pdf'
#   --allow-missing  stage the paths that exist at the ref and warn about the
#                    rest (default: name every missing path and stop, exit 66)
#
# In zsh, brace the variables of a spec: "${REPO}@${SHA}:${PATHS}". Unbraced,
# "$SHA:api" reads as a zsh modifier (:a) and mangles the spec.
#
# Each repository lands in <dest>/<repo folder name>/, from `git archive`: the
# tracked files at that commit, with no .git, no uncommitted changes and nothing
# git-ignored. Loose files land in <dest>/files/ under their full path, and
# SHAS.md maps each copy to its original, so a reader knows which path is real.
# delta: is for re-reviewing a plan after fixes: <old> is the revision the last
# round read, and the last round's stage still holds it as its files/ copy.
# <dest> must be new or empty.
set -euo pipefail
# One brace group, so bash reads the whole script before running it (a skills
# pull during a long archive would otherwise shift what it reads next).
{
usage() { sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 64; }
EXCLUDES=()
ALLOW_MISSING=0
while [[ "${1:-}" == --exclude || "${1:-}" == --allow-missing ]]; do
  if [[ "$1" == --allow-missing ]]; then ALLOW_MISSING=1; shift; continue; fi
  [[ -n "${2:-}" ]] || usage
  EXCLUDES+=("--exclude=$2"); shift 2
done
[[ $# -ge 2 ]] || usage
DEST="$1"; shift
if [[ -e "$DEST" && -n "$(ls -A "$DEST" 2>/dev/null)" ]]; then
  echo "$DEST is not empty; stage into a new folder" >&2; exit 64
fi
mkdir -p "$DEST"
DEST="$(cd "$DEST" && pwd)"
STAMP="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
# Every repository spec's paths are checked before anything is staged, so one
# run names every wrong path (2026-12-01: three sessions fixed them one by one).
MISSING_ALL=()
for spec in "$@"; do
  [[ "$spec" == delta:* || "$spec" == file:* ]] && continue
  repo="${spec%%[@:]*}"; rest="${spec#"$repo"}"; ref=""; paths=""
  if [[ "$rest" == @* ]]; then ref="${rest#@}"; ref="${ref%%:*}"; fi
  [[ "$rest" == *:* ]] && paths="${rest#*:}"
  [[ -n "$paths" && -d "$repo" ]] || continue
  [[ -n "$ref" ]] || ref="$(git -C "$repo" rev-parse --abbrev-ref origin/HEAD 2>/dev/null)" || ref="HEAD"
  sha="$(git -C "$repo" rev-parse --verify -q "$ref^{commit}")" || continue
  IFS=',' read -r -a pre_paths <<< "$paths"
  for pa in "${pre_paths[@]}"; do
    git -C "$repo" cat-file -e "${sha}:${pa}" 2>/dev/null || MISSING_ALL+=("$repo@$ref: $pa")
  done
done
if [[ ${#MISSING_ALL[@]} -gt 0 && $ALLOW_MISSING -eq 0 ]]; then
  echo "these paths do not exist at the ref named:" >&2
  printf '  %s\n' "${MISSING_ALL[@]}" >&2
  echo "fix them, or pass --allow-missing to stage the rest" >&2
  exit 66
fi
ROWS=(); FILES=(); WARNED=0; COPIES=()
for spec in "$@"; do
  if [[ "$spec" == delta:* ]]; then
    # Split at the one comma that leaves an existing file on each side: a path
    # may itself hold a comma.
    old=""; src=""
    { IFS= read -r -d '' old && IFS= read -r -d '' src; } < <(python3 -c '
import os, sys
s = sys.argv[1]
hits = [i for i, c in enumerate(s) if c == "," and os.path.isfile(s[:i]) and os.path.isfile(s[i + 1:])]
if len(hits) == 1:
    sys.stdout.write(os.path.realpath(s[:hits[0]]) + "\0" + os.path.realpath(s[hits[0] + 1:]) + "\0")
' "${spec#delta:}") || true
    [[ -n "$old" && -n "$src" ]] || { echo "delta: takes <old file>,<new file>, both existing files: ${spec#delta:}" >&2; exit 66; }
    target="$DEST/files$src"
    # Two specs must not write one path: the diff beside a copy could replace a
    # loose file staged under that name, or be replaced by one.
    [[ -e "$target" || -e "$target.diff" ]] && { echo "files$src or files$src.diff is staged already; stage each file once" >&2; exit 64; }
    mkdir -p "$(dirname "$target")"
    cp -p "$src" "$target"
    drc=0; diff -u --label "$old" --label "$src" "$old" "$src" > "$target.diff" || drc=$?
    [[ $drc -le 1 ]] || { echo "diff failed on $old and $src" >&2; exit 70; }
    [[ $drc -eq 1 ]] || echo "pair_stage: WARNING $old and $src are the same; $target.diff is empty" >&2
    FILES+=("| \`files$src\` | \`$src\` | \`$(shasum -a 256 "$src" | cut -c1-16)\` |")
    COPIES+=("$target" "$target.diff")
    FILES+=("| \`files$src.diff\` | its changes since \`$old\` (\`$(shasum -a 256 "$old" | cut -c1-16)\`) | \`$(shasum -a 256 "$target.diff" | cut -c1-16)\` |")
    continue
  fi
  if [[ "$spec" == file:* ]]; then
    src="${spec#file:}"
    [[ -e "$src" ]] || { echo "no such file or folder: $src" >&2; exit 66; }
    src="$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$src")"
    if [[ -d "$src" ]] && python3 -c 'import os,sys; d,s=os.path.realpath(sys.argv[1]),sys.argv[2]; sys.exit(0 if os.path.commonpath((d,s))==s else 1)' "$DEST" "$src"; then
      echo "$DEST is inside $src, so the copy would include itself; stage into a folder outside it" >&2; exit 64
    fi
    target="$DEST/files$src"
    mkdir -p "$(dirname "$target")"
    if [[ -d "$src" ]]; then
      (cd "$src" && tar -c ${EXCLUDES[@]+"${EXCLUDES[@]}"} -f - .) | (mkdir -p "$target" && tar -x -C "$target")
      FILES+=("| \`files$src/\` | \`$src/\` | folder |")
    else
      [[ -e "$target" ]] && { echo "files$src is staged already; stage each file once" >&2; exit 64; }
      cp -p "$src" "$target"
      FILES+=("| \`files$src\` | \`$src\` | \`$(shasum -a 256 "$src" | cut -c1-16)\` |")
    fi
    COPIES+=("$target")
    continue
  fi
  repo="${spec%%[@:]*}"; rest="${spec#"$repo"}"
  ref=""; paths=""
  if [[ "$rest" == @* ]]; then ref="${rest#@}"; ref="${ref%%:*}"; fi
  [[ "$rest" == *:* ]] && paths="${rest#*:}"
  [[ -d "$repo" ]] || { echo "not a folder: $repo" >&2; exit 66; }
  git -C "$repo" rev-parse --git-dir >/dev/null 2>&1 || { echo "not a git repository: $repo" >&2; exit 66; }
  if [[ -z "$ref" ]]; then
    ref="$(git -C "$repo" rev-parse --abbrev-ref origin/HEAD 2>/dev/null)" || ref="HEAD"
  fi
  sha="$(git -C "$repo" rev-parse --verify -q "$ref^{commit}")" || { echo "$repo has no commit $ref" >&2; exit 66; }
  # A remote-tracking ref is only as fresh as the last fetch, and `git fetch
  # origin main` does not always move it (seen 2026-11-06): ask the remote.
  note=""; remote=""
  full="$(git -C "$repo" rev-parse --symbolic-full-name "$ref" 2>/dev/null || true)"
  if [[ "$full" == refs/remotes/*/* ]]; then
    # A remote's name may hold a slash (team/upstream): take the longest
    # configured remote the ref starts with.
    tracking="${full#refs/remotes/}"; remote=""
    while IFS= read -r r; do
      [[ -n "$r" && "$tracking" == "$r"/* && ${#r} -gt ${#remote} ]] && remote="$r"
    done < <(git -C "$repo" remote)
    branch="${tracking#"$remote"/}"
  fi
  if [[ -n "${remote:-}" && "$full" == refs/remotes/*/* ]]; then
    there="$(GIT_TERMINAL_PROMPT=0 perl -e 'alarm 15; exec @ARGV' git -C "$repo" ls-remote "$remote" "refs/heads/$branch" 2>/dev/null | cut -f1 || true)"
    if [[ -n "$there" && "$there" != "$sha" ]]; then
      note=" (behind $remote, now at \`${there:0:12}\`)"
      echo "pair_stage: WARNING $repo $ref is $sha, but $remote has $there: run git -C $repo fetch $remote, then stage again" >&2
      WARNED=1
    fi
  fi
  name="$(basename "$(cd "$repo" && pwd)")"
  folder="$name"; n=2
  # files/ is reserved for loose files, whichever comes first.
  while [[ -e "$DEST/$folder" || "$folder" == files ]]; do folder="$name-$n"; n=$((n + 1)); done
  mkdir -p "$DEST/$folder"
  path_args=()
  if [[ -n "$paths" ]]; then IFS=',' read -r -a path_args <<< "$paths"; fi
  # Every path checked first, so one wrong name does not stop the stage at the
  # first and hide the rest (2026-12-01: three sessions fixed them one by one).
  missing=(); present=()
  for pa in ${path_args[@]+"${path_args[@]}"}; do
    if git -C "$repo" cat-file -e "${sha}:${pa}" 2>/dev/null; then present+=("$pa"); else missing+=("$pa"); fi
  done
  if [[ ${#missing[@]} -gt 0 ]]; then
    # The ref may have moved since the check above: still strict without the flag.
    if [[ $ALLOW_MISSING -eq 0 ]]; then
      echo "$repo at $ref (${sha:0:12}) has no: ${missing[*]}" >&2; exit 66
    fi
    if [[ ${#present[@]} -eq 0 ]]; then
      echo "pair_stage: WARNING $repo at $ref has none of ${missing[*]}; nothing staged from it" >&2
      rmdir "$DEST/$folder" 2>/dev/null || true
      continue
    fi
    echo "pair_stage: WARNING $repo at $ref has no ${missing[*]}; staging the rest" >&2
    path_args=("${present[@]}"); paths="$(IFS=,; echo "${present[*]}") (left out: ${missing[*]})"
  fi
  git -C "$repo" archive --format=tar "$sha" -- ${path_args[@]+"${path_args[@]}"} | tar -x ${EXCLUDES[@]+"${EXCLUDES[@]}"} -C "$DEST/$folder"
  when="$(git -C "$repo" show -s --format=%cI "$sha")"
  ROWS+=("| \`$folder/\` | \`$(cd "$repo" && pwd)\` | \`$ref\`$note | \`$sha\` | $when | ${paths:-all} |")
done
{
  printf '# What is staged here\n\nStaged %s by pair_stage.sh. Each repository folder is `git archive` of one repository at the commit below (tracked files only, no uncommitted changes). Cite these shas, not a branch name: the branch may have moved since.\n' "$STAMP"
  [[ ${#EXCLUDES[@]} -gt 0 ]] && printf '\nLeft out: %s\n' "$(printf '%s ' "${EXCLUDES[@]#--exclude=}")"
  if [[ ${#ROWS[@]} -gt 0 ]]; then
    printf '\n| Folder | Repository | Ref | Commit | Committed | Paths |\n|---|---|---|---|---|---|\n'
    printf '%s\n' "${ROWS[@]}"
  fi
  if [[ ${#FILES[@]} -gt 0 ]]; then
    printf '\nLoose files are copies. The program reads the original path, not the copy here; reason about the original.\n\n| Copy | Original | sha256 |\n|---|---|---|\n'
    printf '%s\n' "${FILES[@]}"
  fi
} > "$DEST/SHAS.md"
echo "STAGED=$DEST"
# Each loose file's path in the stage, ready to paste into a prompt.
for c in ${COPIES[@]+"${COPIES[@]}"}; do echo "FILE=$c"; done
cat "$DEST/SHAS.md"
[[ $WARNED -eq 0 ]] || echo "pair_stage: a ref above is behind its remote; SHAS.md says which" >&2
exit
}
