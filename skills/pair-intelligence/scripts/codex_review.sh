#!/usr/bin/env bash
# Run one read-only Codex review and write both a JSON result and a rendered
# Markdown review into <repo>/.codex-review/.
#
# The read-only sandbox is forced here rather than left to the user's
# ~/.codex/config.toml, which commonly sets danger-full-access globally. A
# review has no reason to write, and a reviewer that cannot write also cannot
# be talked into writing by anything it reads in the repo.
#
# Sessions are persisted and given a label, so a later run can either continue
# the same reviewer (--resume, keeps its context) or start a clean one. Codex
# has an internal thread_name, but nothing sets it from `codex exec`, so this
# keeps its own label -> session-id map in .codex-review/sessions.json.

set -euo pipefail

# One brace group, so bash reads the whole script before running it: an edit to
# this file during a long round (a skills-repo pull) otherwise makes bash resume at
# a shifted offset and fail after the review has already been paid for.
{
SKILL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Every exit prints a STATUS= line on stdout, so a caller reading stdout learns
# why a run stopped without opening the log (2026-12-02: a refusal went to stderr
# only, and a caller grepping for STATUS and FINDING found nothing).
FAIL_STATUS=""
STATUS_DONE=0
CLEANUP_READY=0
on_exit() {
  local rc=$? s
  set +e   # a failing cleanup step must not cost the STATUS line
  [[ $CLEANUP_READY -eq 1 ]] && review_cleanup
  [[ $STATUS_DONE -eq 1 ]] && return 0
  case $rc in
    0) s=ok ;; 64) s=refused ;; 66) s=missing_input ;; 69) s=missing_cli ;; 70) s=no_output ;;
    71) s=failed ;; 72) s=unread ;; 73) s=not_writable ;; *) s="codex_exit_$rc" ;;
  esac
  echo "STATUS=${FAIL_STATUS:-$s}"
  return 0
}
trap on_exit EXIT

MODEL="${CODEX_REVIEW_MODEL:-gpt-6.2-sol}"
EFFORT="${CODEX_REVIEW_EFFORT:-high}"
REPO=""
PROMPT_FILE=""
LABEL="review"
NAME=""
RESUME=""
SCHEMA="$SKILL_DIR/assets/findings.schema.json"
EPHEMERAL=0
WEB="disabled"
OUT_OVERRIDE=""
DOMAINS=""
RUNNABLE=0
RANGE_BASE=""
RANGE_HEAD=""
DENY_ARGS=()

usage() {
  cat >&2 <<'USAGE'
usage: codex_review.sh --repo <dir> --prompt-file <file> [options]

  --repo <dir>          Repository root the reviewer works in (required)
  --prompt-file <file>  File containing the review prompt (required)
  --name <label>        Remember this session under <label> so it can be resumed
  --resume <label|uuid> Continue an existing reviewer instead of starting fresh.
                        Keeps its context; inherits its read-only sandbox.
  --label <name>        Slug for the output filenames (default: review)
  --model <id>          Codex model (default: gpt-6.2-sol)
  --effort <level>      low|medium|high|xhigh|max (default: high)
  --schema <file>       JSON Schema for the result (default: bundled findings schema)
  --no-schema           Ask for prose instead of structured findings
  --web off|cached|live Web search for the reviewer (default off), as in pair.sh.
                        Runs server-side, so it works under the read-only sandbox.
  --search              Same as --web cached
  --ephemeral           Don't persist the session (cannot be resumed later)
  --out-dir <dir>       Write artifacts here instead of <repo>/.codex-review/.
                        Use a durable directory when the repo is a worktree that
                        will be removed: the evidence goes with it otherwise.
  --domains <a.com,...>  Give the reviewer a live, isolated browser limited to
                        these domains (a local dev server needs its port:
                        localhost:5173). It stays read-only: the browser is
                        reached through a broker socket, checked by a preflight.
                        Screenshots are kept beside the review as <base>.shots/.
  --base <rev>          The range under review starts here (with --head, default
  --head <rev>          HEAD). Both resolve to full shas, fill the prompt's
                        {{BASE}}/{{HEAD}} (or {{BEFORE_FIX_SHA}}/{{AFTER_FIX_SHA}})
                        slots, or add a scope line, and go in the provenance.
  --deny-read <path>    A folder or file the reviewer may never read (repeatable;
                        absolute or ~/). Added to the list in
                        ~/.config/pair-intelligence/deny-read and PAIR_DENY_READ;
                        enforced by Codex's sandbox and checked before the run.
  --runnable            Review in a disposable copy of the repo where Codex may
                        run tests and write files, network off. Not resumable.
  --list                Print known session labels for --repo and exit

Prints the paths it wrote, then VERDICT, FINDINGS, one FINDING= line per finding
(severity, title, file:line), CONFIDENCE, RANGE (with --base), READS (commands the
reviewer ran; 0 means it read no file) and SECONDS, with REVIEW_MD=<path> last.
Every exit prints STATUS= (ok, unread, usage, refused, missing_input, ...).
Exit: 0 reviewed, 64 usage, 66 missing input, 69 missing CLI, 70 no output,
      72 the reviewer read no file (the .md is written, with a warning on top).

A repository that holds a path no reviewer may read (the deny-read list) is
reviewed in a copy without it, with a git history of its own (pair_mirror.sh):
MIRROR= names what was left out, and the prompt gets the copy's shas.
USAGE
  FAIL_STATUS=usage
  exit 64
}

LIST_ONLY=0
while [[ $# -gt 0 ]]; do
  # A flag that takes a value must get one: given none, it took the next flag as
  # its value, and `--web --name x` then failed on "unknown argument: x".
  case "$1" in
    --repo|--prompt-file|--name|--resume|--label|--model|--effort|--schema|--web|--out-dir|--domains|--base|--head|--deny-read)
      if [[ -z "${2:-}" || "$2" == --* ]]; then
        [[ "$1" == --web ]] && echo "--web needs a value: off, cached or live" >&2 || echo "$1 needs a value" >&2
        exit 64
      fi ;;
  esac
  case "$1" in
    --repo)        REPO="${2:-}"; shift 2 ;;
    --prompt-file) PROMPT_FILE="${2:-}"; shift 2 ;;
    --name)        NAME="${2:-}"; shift 2 ;;
    --resume)      RESUME="${2:-}"; shift 2 ;;
    --label)       LABEL="${2:-}"; shift 2 ;;
    --model)       MODEL="${2:-}"; shift 2 ;;
    --effort)      EFFORT="${2:-}"; shift 2 ;;
    --schema)      SCHEMA="${2:-}"; shift 2 ;;
    --no-schema)   SCHEMA=""; shift ;;
    --search)      WEB="cached"; shift ;;
    --web)         case "${2:-}" in off) WEB="disabled" ;; cached|live) WEB="$2" ;;
                     *) echo "--web must be off, cached or live" >&2; exit 64 ;; esac; shift 2 ;;
    --ephemeral)   EPHEMERAL=1; shift ;;
    --out-dir)     OUT_OVERRIDE="${2:-}"; shift 2 ;;
    --base)        RANGE_BASE="${2:-}"; shift 2 ;;
    --deny-read)   DENY_ARGS+=("${2:-}"); shift 2 ;;
    --head)        RANGE_HEAD="${2:-}"; shift 2 ;;
    --domains)     DOMAINS="${2:-}"; shift 2 ;;
    --runnable)    RUNNABLE=1; shift ;;
    --list)        LIST_ONLY=1; shift ;;
    -h|--help)     usage ;;
    *) echo "unknown argument: $1" >&2; usage ;;
  esac
done

[[ -n "$REPO" ]] || usage
[[ -d "$REPO" ]] || { echo "not a directory: $REPO" >&2; exit 66; }
REPO="$(cd "$REPO" && pwd)"
OUT_DIR="${OUT_OVERRIDE:-$REPO/.codex-review}"
[[ -d "$OUT_DIR" ]] && OUT_DIR="$(cd "$OUT_DIR" && pwd)"
# A non-git directory is allowed (a staged legal or creative review, say): codex
# refuses it unless told, and provenance then records "unknown" for the sha.
IS_GIT=1
git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || IS_GIT=0
SESSIONS="$OUT_DIR/sessions.json"

# shellcheck source=codex_lockdown.sh
source "$SKILL_DIR/scripts/codex_lockdown.sh"
PAIR_DENY_RUN_REPO="$REPO" pair_deny_load ${DENY_ARGS[@]+"${DENY_ARGS[@]}"} || { FAIL_STATUS=bad_deny_list; exit 64; }
# A resumed session runs with every deny entry it began with, or not at all.
if [[ -n "$RESUME" ]]; then
  pair_session_deny_check "$SESSIONS" "$RESUME" || { FAIL_STATUS=deny_missing; exit 64; }
fi
# A repository holding a denied path has its whole git directory denied: the run
# then reads a copy without those paths, with a history of its own (pair_mirror.sh).
MIRROR=0
MIRROR_WITHOUT=()
if [[ -n "$PAIR_DENY_TABLE" ]] && pair_deny_repo_denied "$REPO"; then
  _rels="$(pair_deny_inside "$REPO")" || { FAIL_STATUS=denied_repo; exit 64; }
  while IFS= read -r _r; do [[ -n "$_r" ]] && MIRROR_WITHOUT+=("$_r"); done <<< "$_rels"
  MIRROR=1
fi


# --- attribution ---------------------------------------------------------------
# Artifacts land in ONE directory per repo, so when several agents review in the
# same clone the filenames are all "<stamp>-review.md" and nothing distinguishes
# them. Measured 2026-08-05: three lanes' artifacts sat side by side in one
# .codex-review/, separable only by timestamp -- and the rendered .md names no
# branch, so a misread makes one lane cite another lane's verdict.
#
# --label already existed and was simply not used. Defaulting it from the branch
# makes the common case attributable without anyone remembering a flag, which is
# the difference between a guard and a request for vigilance.
if [[ "$LABEL" == "review" ]]; then
  _branch="$(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
  if [[ -n "$_branch" && "$_branch" != "HEAD" ]]; then
    # me/tor-222-gained-cases -> tor-222-gained-cases, then trimmed for filename sanity
    LABEL="$(printf '%s' "${_branch##*/}" | tr -c 'A-Za-z0-9._-' '-' | cut -c1-48)"
    LABEL="${LABEL%-}"
    [[ -n "$LABEL" ]] || LABEL="review"
  fi
fi

if [[ $LIST_ONLY -eq 1 ]]; then
  python3 - "$SESSIONS" <<'PY'
import json, sys, pathlib
p = pathlib.Path(sys.argv[1])
if not p.exists():
    print("no sessions recorded"); raise SystemExit(0)
d = json.loads(p.read_text() or "{}")
if not d:
    print("no sessions recorded"); raise SystemExit(0)
w = max(len(k) for k in d)
for k, v in sorted(d.items(), key=lambda kv: kv[1].get("updated_at", ""), reverse=True):
    print(f"{k:<{w}}  {v['session_id']}  {v.get('updated_at','')}  {v.get('label','')}")
PY
  exit 0
fi

[[ -n "$PROMPT_FILE" ]] || usage
[[ -f "$PROMPT_FILE" ]] || { echo "no such prompt file: $PROMPT_FILE" >&2; exit 66; }
[[ -n "$(tr -d '[:space:]' < "$PROMPT_FILE")" ]] || { echo "the prompt file is empty: $PROMPT_FILE" >&2; exit 66; }
PROMPT_GIVEN="$PROMPT_FILE"
# The prompt's bytes go to the reviewer: one kept in a denied folder is refused.
if [[ -n "$PAIR_DENY_TABLE" ]]; then
  pair_deny_overlap "--prompt-file" "$PROMPT_FILE" || { FAIL_STATUS=denied_prompt; exit 64; }
fi

# --- the range under review -------------------------------------------------------
# Four sessions (2026-11-11/12) wrote each fix-delta scope by hand, one after a
# rebase had changed the shas: the script resolves the range, fills the prompt's
# slots and records it, so the provenance names what was reviewed.
RANGE=""
if [[ -n "$RANGE_BASE" || -n "$RANGE_HEAD" ]]; then
  [[ $IS_GIT -eq 1 ]] || { echo "--base/--head need a git repository; $REPO is not one" >&2; exit 64; }
  [[ -n "$RANGE_BASE" ]] || { echo "--head needs --base too" >&2; exit 64; }
  B="$(git -C "$REPO" rev-parse --verify -q "${RANGE_BASE}^{commit}")" || { echo "$REPO has no commit $RANGE_BASE" >&2; exit 66; }
  H="$(git -C "$REPO" rev-parse --verify -q "${RANGE_HEAD:-HEAD}^{commit}")" || { echo "$REPO has no commit ${RANGE_HEAD:-HEAD}" >&2; exit 66; }
  # A base that is not an ancestor (a branch behind main, say) would put main's
  # newer commits in the range backwards: 2026-12-02, that gave a false high.
  # Review from where the two meet, as `git diff base...head` does.
  if ! git -C "$REPO" merge-base --is-ancestor "$B" "$H"; then
    MB_SHA="$(git -C "$REPO" merge-base "$B" "$H")" || { echo "$RANGE_BASE and ${RANGE_HEAD:-HEAD} share no history" >&2; exit 66; }
    echo "codex_review: WARNING $RANGE_BASE is not an ancestor of ${RANGE_HEAD:-HEAD}; reviewing from their merge base ${MB_SHA:0:12} instead (after a rebase, name the rebased commit; git range-diff shows which)" >&2
    B="$MB_SHA"
  fi
  RANGE="$B..$H"
fi
# Fills the prompt's range slots (with the copy's shas when the run reads a copy).
fill_range_slots() {  # $1 base, $2 head
  FILLED="$(mktemp "${TMPDIR:-/tmp}/codex-review-prompt.XXXXXX")"
  python3 - "$PROMPT_FILE" "$FILLED" "$1" "$2" <<'PY'
import sys
src, dst, b, h = sys.argv[1:5]
t = open(src, encoding="utf-8", errors="replace").read()
slots = {"{{BASE}}": b, "{{BEFORE_FIX_SHA}}": b, "{{HEAD}}": h, "{{AFTER_FIX_SHA}}": h}
if any(s in t for s in slots):
    for s, v in slots.items():
        t = t.replace(s, v)
else:
    t = t.rstrip("\n") + "\n\nThe change under review is `git diff %s..%s`.\n" % (b, h)
open(dst, "w", encoding="utf-8").write(t)
PY
  PROMPT_FILE="$FILLED"
}
# What the reviewer is told about a copy: where it came from, what it leaves out,
# and which of its commits stand for which original ones.
mirror_harness() {
  printf '<harness>\nYou are working in a copy of the repository at %s, made for this review. It leaves out %s: paths no reviewer may read. Do not look for them in the original either; the sandbox refuses them.\n' "$REPO" "${MIRROR_WITHOUT[*]:-nothing}"
  if [[ -n "$MB" ]]; then
    printf 'The copy has its own git history: commit %s here is %s in the original, and %s here is %s, with the same trees minus those paths. So `git diff %s..%s` here is the change under review.' "$MB" "$B" "$MH" "$H" "$MB" "$MH"
  else
    printf 'The copy has its own git history: commit %s here is %s in the original, with the same tree minus those paths.' "$MH" "$(git -C "$REPO" rev-parse HEAD)"
  fi
  if [[ -z "${H:-}" || "${H:-}" == "$(git -C "$REPO" rev-parse HEAD)" ]]; then
    printf ' Uncommitted changes in the original are uncommitted here too.'
  fi
  printf ' Cite paths relative to the repository root.\n</harness>\n\n'
}
command -v codex >/dev/null || { echo "codex CLI not found on PATH" >&2; exit 69; }
[[ -n "$RESUME" && "$EPHEMERAL" -eq 1 ]] && { echo "--resume and --ephemeral are incompatible" >&2; exit 64; }
if [[ $RUNNABLE -eq 1 ]]; then
  [[ -z "$RESUME" ]] || { echo "--runnable rounds are not resumable: the copy is removed after the run" >&2; exit 64; }
  [[ $IS_GIT -eq 1 ]] || { echo "--runnable needs a git repository" >&2; exit 64; }
  EPHEMERAL=1
fi
if [[ -n "$DOMAINS" ]]; then
  command -v agent-browser >/dev/null || { echo "agent-browser not found on PATH" >&2; exit 69; }
fi

mkdir -p "$OUT_DIR"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

# Keep review artifacts out of git without touching the tracked .gitignore.
# info/exclude is local to the clone, so it never shows up as a change. Git reads
# it from the COMMON dir: a worktree's own git dir has one it never reads, so an
# exclude written there left .codex-review/ showing as untracked. An --out-dir
# inside some repository (a lane's .codex-review-<ticket>/ in the main checkout)
# is excluded in that repository too.
exclude_in() {  # $1: a folder inside a git work tree; excludes that folder there
  local top common rel
  top="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null)" || return 0
  common="$(cd "$1" && git rev-parse --git-common-dir 2>/dev/null)" || return 0
  [[ "$common" = /* ]] || common="$(cd "$1" && cd "$common" && pwd)"
  rel="$(python3 -c 'import os,sys; print(os.path.relpath(os.path.realpath(sys.argv[1]), os.path.realpath(sys.argv[2])))' "$1" "$top")"
  [[ "$rel" != "." && "$rel" != ..* ]] || return 0
  mkdir -p "$common/info"
  grep -qxF "/$rel/" "$common/info/exclude" 2>/dev/null || echo "/$rel/" >> "$common/info/exclude"
}
if git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1; then
  COMMON_DIR="$(cd "$REPO" && git rev-parse --git-common-dir)"
  [[ "$COMMON_DIR" = /* ]] || COMMON_DIR="$(cd "$REPO" && cd "$COMMON_DIR" && pwd)"
  mkdir -p "$COMMON_DIR/info"
  grep -qxF '.codex-review/' "$COMMON_DIR/info/exclude" 2>/dev/null || echo '.codex-review/' >> "$COMMON_DIR/info/exclude"
fi
exclude_in "$OUT_DIR"

# Resolve --resume through the label map; fall through if it's already a UUID.
RESUME_ID=""
RESUME_MIRROR=""
if [[ -n "$RESUME" ]]; then
  # The session id, then the copy it ran in, if any: a resumed Codex keeps its
  # first working root, so the copy is rebuilt at the same path.
  IFS=$'\t' read -r RESUME_ID RESUME_MIRROR < <(python3 - "$SESSIONS" "$RESUME" <<'PY'
import json, sys, pathlib, re
p, key = pathlib.Path(sys.argv[1]), sys.argv[2]
d = json.loads(p.read_text() or "{}") if p.exists() else {}
if key in d:
    print("%s\t%s" % (d[key]["session_id"], d[key].get("mirror") or ""))
elif re.fullmatch(r"[0-9a-fA-F-]{36}", key):
    hit = [v for v in d.values() if v.get("session_id") == key]
    print("%s\t%s" % (key, (hit[0].get("mirror") or "") if hit else ""))
else:
    print("")
PY
) || true
  if [[ -z "$RESUME_ID" ]]; then
    echo "unknown session label: $RESUME" >&2
    echo "known labels:" >&2
    "$0" --repo "$REPO" ${OUT_OVERRIDE:+--out-dir "$OUT_OVERRIDE"} --list >&2
    exit 66
  fi
fi

STAMP="$(date +%Y%m%d-%H%M%S)"

# --- reserve a unique $BASE ----------------------------------------------------
# $STAMP is second-resolution, so two runs started in the same second with the same
# label would otherwise share every output path. That is not merely untidy. Run A
# renders its .md; run B overwrites it, hashes it and writes B's sidecar; A then
# hashes the file B left behind and writes A's sidecar last. The recorded hash
# MATCHES the bytes on disk, so a verifier reports UNCHANGED for a pair whose sha,
# prompt hash and session belong to a different round -- a confident wrong answer,
# and one that is undetectable from the two files alone.
#
# `set -o noclobber` with `: >` is an O_EXCL create: the create IS the mutual
# exclusion, so there is no window between testing and taking, which a
# `[[ -e ]]` check followed by a write would have.
_reserve_base() {
  local n=1 candidate="$OUT_DIR/$STAMP-$LABEL"
  # Probe once. Without this an unwritable directory looks like 99 collisions and
  # reports the wrong cause.
  [[ -w "$OUT_DIR" ]] || { echo "artifact directory is not writable: $OUT_DIR" >&2; exit 73; }
  while :; do
    # Two different collisions, and the lock only covers one of them. The O_EXCL
    # create excludes a CONCURRENT peer; it says nothing about a run that already
    # finished this second and released its lock at exit. Without the second test a
    # later same-second, same-label run silently overwrites a completed round's
    # artifacts. So: probe for any output already at this base, then take the lock.
    # The probe is check-then-act and cannot stand alone -- the lock is what closes
    # the race -- but the completed-run case has no race to lose.
    # `.prompt.md` is in this list because the durable-prompt copy below writes it. A base
    # whose ONLY surviving output is a prompt copy is still a taken base, and omitting it
    # would let a later run overwrite the one artifact that proves what was reviewed.
    if [[ -e "$candidate.md" || -e "$candidate.json" || -e "$candidate.log" \
       || -e "$candidate.provenance" || -e "$candidate.prompt.md" ]]; then
      :
    elif (set -o noclobber; : > "$candidate.lock") 2>/dev/null; then
      BASE="$candidate"
      return 0
    fi
    n=$((n + 1))
    if (( n > 99 )); then
      echo "could not reserve a unique artifact base: $OUT_DIR/$STAMP-$LABEL (99 taken)" >&2
      exit 70
    fi
    candidate="$OUT_DIR/$STAMP-$LABEL-$n"
  done
}
_reserve_base

# ⚠️ THE LOCK IS HELD FOR THE WHOLE RUN, AND ITS LIFETIME IS THE PROTECTION -- not
# the reservation above. Release it any earlier than process exit and a same-second
# peer acquires $BASE while this run is still writing, which reopens the collision
# the block above exists to close, with a lock in front of it. This line looks
# tidy-uppable and is not: do NOT move it earlier or scope it to the reservation.
RUN_REPO="$REPO"
SCRATCH_PARENT=""
PB_DIR=""
# Screenshots are evidence: kept beside the review as <base>.shots/.
keep_shots() {
  if [[ -n "$PB_DIR" && ! -e "$BASE.shots" && -n "$(ls -A "$PB_DIR/shots" 2>/dev/null)" ]]; then
    cp -R "$PB_DIR/shots" "$BASE.shots" 2>/dev/null || true
  fi
}
review_cleanup() {
  if [[ -n "$PB_DIR" ]]; then
    pb_cleanup
    # Screenshots are evidence: keep them beside the review, then drop the rest.
    keep_shots
    rm -rf "$PB_DIR"
  fi
  [[ -n "$SCRATCH_PARENT" ]] && bash "$SKILL_DIR/scripts/pair_scratch.sh" remove "$COPY_FROM" "$SCRATCH_PARENT" >/dev/null 2>&1
  # The copy is rebuilt by each run (a resumed one too), so none is kept.
  [[ -n "$MIRROR_DIR" && -f "$MIRROR_DIR/.git/pair-mirror" ]] && rm -rf "$MIRROR_DIR"
  rm -f "$BASE.lock"
  return 0
}
MIRROR_DIR=""
COPY_FROM="$REPO"
CLEANUP_READY=1

# --- a copy without the denied paths ---------------------------------------------
# One folder per session (its key, or this run's base), so a resumed reviewer
# finds its working root at the same path; rebuilt each run, removed after it.
MB=""; MH=""; MIRROR_DIRTY=""; MIRROR_SOURCE=""
if [[ -n "$RESUME_MIRROR" ]]; then
  MIRROR=1  # the session began in a copy: it can only continue in one
elif [[ $MIRROR -eq 1 && -n "$RESUME" ]]; then
  echo "session $RESUME began in $REPO itself, which now holds a path no reviewer may read; start a fresh reviewer (it will read a copy without it)" >&2
  FAIL_STATUS=denied_repo; exit 64
fi
if [[ $MIRROR -eq 1 ]]; then
  if [[ -n "$RESUME_MIRROR" ]]; then
    MIRROR_DIR="$RESUME_MIRROR"
    # What the session left out when it began stays out, whatever this run denies.
    _was="$(pair_session_without "$SESSIONS" "$RESUME")" || { FAIL_STATUS=denied_repo; exit 64; }
    pair_add_unique MIRROR_WITHOUT "$_was"
  else
    # This run's own base, never a label: two sessions given one name must not
    # share a copy (one would rebuild or remove it under the other).
    _key="$(printf '%s\n%s' "$(git -C "$REPO" rev-parse --show-toplevel)" "$BASE" | shasum -a 256 | cut -c1-16)"
    MIRROR_DIR="$HOME/.cache/pair-intelligence/mirrors/$(basename "$(git -C "$REPO" rev-parse --show-toplevel)")-$_key"
  fi
  mkdir -p "$(dirname "$MIRROR_DIR")"
  _wo=(); for _r in ${MIRROR_WITHOUT[@]+"${MIRROR_WITHOUT[@]}"}; do _wo+=(--without "$_r"); done
  MOUT="$(bash "$SKILL_DIR/scripts/pair_mirror.sh" "$REPO" "$MIRROR_DIR" ${B:+--base "$B"} ${RANGE_BASE:+--base-name "$RANGE_BASE"} ${H:+--head "$H"} ${_wo[@]+"${_wo[@]}"})" \
    || { echo "could not copy $REPO without the paths no reviewer may read" >&2; FAIL_STATUS=mirror_failed; exit 71; }
  MB="$(sed -n 's/^MIRROR_BASE=//p' <<< "$MOUT")"; MH="$(sed -n 's/^MIRROR_HEAD=//p' <<< "$MOUT")"
  MIRROR_DIRTY="$(sed -n 's/^MIRROR_DIRTY=//p' <<< "$MOUT")"
  MIRROR_SOURCE="$(sed -n 's/^MIRROR_SOURCE_HEAD=//p' <<< "$MOUT")"
  RUN_REPO="$MIRROR_DIR"
  COPY_FROM="$MIRROR_DIR"
  echo "codex_review: reading a copy of $REPO without ${MIRROR_WITHOUT[*]:-nothing} (paths no reviewer may read)" >&2
fi
[[ -n "$RANGE" ]] && fill_range_slots "${MB:-$B}" "${MH:-$H}"
# A slot left unfilled reads to the reviewer as an instruction it cannot follow.
SLOTS="$(grep -oE '\{\{[A-Z_]+\}\}' "$PROMPT_FILE" | sort -u | tr '\n' ' ' || true)"
[[ -n "$SLOTS" ]] && echo "codex_review: WARNING the prompt still holds template slots: $SLOTS" >&2

# The review is written only at the end; the log is the progress meanwhile.
echo "codex_review: started; follow $BASE.log" >&2
RAW="$BASE.json"
MD="$BASE.md"
LOG="$BASE.log"

# --- what the reviewer actually READ -------------------------------------------
# Captured BEFORE the run, because the tree can move under a long review.
#
# A verdict and the bytes it read are one unit. Without the sha, "three rounds,
# all clean" is a claim about a revision nobody can name -- measured 2026-08-05:
# a lane's round covered dbcaeaa while they were asking for approval on ae2495f,
# three commits later, and nothing in the .md could have revealed it. The sha
# appeared only in the .log, and only because the reviewer happened to run git
# while exploring: incidental, not recorded.
#
# DIRTY is not a footnote. codex reads the WORKING TREE, so with uncommitted
# changes the review covers no commit at all and the sha alone would overstate it.
# The PROMPT is the other half, and for a PLAN round it is the ONLY half that matters:
# a plan lives in ~/.claude/plans/, outside the repo and outside git, so the repo sha
# says nothing about the bytes reviewed. Measured 2026-08-05: a lane's plan changed three
# times while the repo sha it would have recorded stayed put, and "round 3 covers the
# previous revision" was recoverable only because codex volunteered a hash in its scan
# notes -- incidental on two rounds, absent on the third.
# `|| PROMPT_SHA=unknown` sits OUTSIDE the substitution, and the shape check is
# separate -- the same two-part guard ARTIFACT_SHA gets further down, and for the
# same two reasons. Written as a bare `VAR="$(pipeline)"` under `set -euo pipefail`
# the failing status is the assignment's status, so a missing hasher ABORTS the
# round for a provenance reason; and `${VAR:-unknown}` on the next line is then
# unreachable, so the sentinel this script believes it has could never be written.
# Success is also not the same as a digest: a hasher exiting 0 with junk would be
# recorded verbatim, putting a value in the sidecar that looks like data and is not.
PROMPT_SHA="$(shasum -a 256 "$PROMPT_FILE" 2>/dev/null | awk '{print $1}')" || PROMPT_SHA="unknown"
[[ "$PROMPT_SHA" =~ ^[0-9a-f]{64}$ ]] || PROMPT_SHA="unknown"

# OWN THE BYTES YOU CITE. Until 2026-08-07 the header pointed at the CALLER's path, whose
# lifetime this script does not control -- and lanes keep their prompts under /private/tmp
# scratchpads that clear, or inside worktrees that get removed. Measured that day, two lanes
# independently: 4 of one lane's 7 rounds already cited prompts destroyed by a /private/tmp
# clear (one round died mid-flight with CODEX_SCRIPT_EXIT=66 for exactly that reason), and
# another lost ALL artifacts of six rounds -- reviews included, not just prompts -- when its
# worktree was removed.
#
# A DANGLING citation is worse than an absent one: the sha256 makes it read as VERIFIABLE, so
# a reader believes they could check bytes that are gone, and nothing in the artifact says
# otherwise. The record looks complete. That is the same shape this header exists to prevent.
#
# Copied BEFORE the codex run, deliberately. A round that dies mid-flight is precisely the case
# where the prompt is most needed -- to relaunch it unchanged -- and most likely to be lost.
#
# ⚠️ THIS DEPENDS ON $BASE BEING RESERVED ALREADY (see _reserve_base above). Two same-second
# rounds sharing a base would otherwise have one overwrite the other's prompt copy, which is
# the collision that block exists to close -- and it would corrupt the record in the one
# direction this comment says is worst: a citation that still resolves, to the wrong bytes.
#
# ⚠️ `prompt=` IS ABSOLUTE AND THE FILE IT NAMES IS ALWAYS A SIBLING. Those two
# facts together are a citation that breaks on precisely the act this copy exists
# to survive: lifting the artifact set OUT of a worktree that is about to be
# removed. Measured 2026-09-19 over 498 sidecars — 242 record a `prompt=` that no
# longer resolves, and of the 55 of those claiming `prompt_durable=yes`, 52 have
# the bytes sitting right beside them, all 52 hashing to the recorded
# `prompt_sha256`. The retention worked; the path spelling threw it away. So
# `prompt_relative=` is emitted too, and a checker resolves THAT first.
PROMPT_COPY="$BASE.prompt.md"
PROMPT_ORIGIN="$PROMPT_GIVEN"
PROMPT_RELATIVE=""
if cp "$PROMPT_FILE" "$PROMPT_COPY" 2>/dev/null; then
  PROMPT_CITE="$PROMPT_COPY"
  # ── EARN `prompt_durable=yes`, DO NOT ASSERT IT ─────────────────────────────
  # It used to mean "cp exited 0", which is a claim about a command, not about the
  # bytes a later reader will find. The comment at the sidecar printf says the copy
  # is byte-identical "BY CONSTRUCTION ... If anything is ever interposed between
  # the read and the copy, this claim breaks silently." Re-hashing the copy is what
  # turns that construction argument into something checkable, here, at generation,
  # by the only process that can still see both files. A copy that does not match
  # is NOT durable, however successfully it was written.
  PROMPT_COPY_SHA="$(shasum -a 256 "$PROMPT_COPY" 2>/dev/null | awk '{print $1}')" || PROMPT_COPY_SHA=""
  if [[ "$PROMPT_SHA" =~ ^[0-9a-f]{64}$ && "$PROMPT_COPY_SHA" == "$PROMPT_SHA" ]]; then
    PROMPT_RELATIVE="${PROMPT_COPY##*/}"
  else
    # The copy exists but cannot be shown to hold the reviewed bytes -- either the
    # hasher failed, or the source moved under us between the two reads. Say `no`:
    # a dangling citation is recoverable, a citation that RESOLVES to the wrong
    # bytes is the one failure mode this whole block calls worse than absence.
    PROMPT_COPY=""
    echo "codex_review: WARNING the prompt copy does not hash to the reviewed prompt." >&2
    echo "codex_review: recording prompt_durable=no; the citation is NOT checkable." >&2
  fi
else
  # Never fail the round over provenance, but never silently downgrade the claim either:
  # cite the caller's path and say plainly that it may not outlive this round.
  PROMPT_COPY=""
  PROMPT_CITE="$PROMPT_FILE"
  echo "codex_review: WARNING could not copy the prompt next to the artifact." >&2
  echo "codex_review: citing $PROMPT_FILE, which this script does not control and may not outlive the round." >&2
fi
REVIEW_SHA="$(git -C "$REPO" rev-parse HEAD 2>/dev/null || echo unknown)"
START_HEAD="$REVIEW_SHA"
DIRTY_FILES=""
START_SECS="$(date +%s)"
REVIEW_BRANCH="$(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
if [[ $IS_GIT -eq 0 && -f "$REPO/SHAS.md" ]]; then
  # A pair_stage.sh folder: SHAS.md names the commits its copies came from.
  REVIEW_SHA="$(grep -oE '\b[0-9a-f]{40}\b' "$REPO/SHAS.md" | cut -c1-12 | awk '!s[$0]++' | paste -sd, - || true)"
  REVIEW_SHA="${REVIEW_SHA:-staged files}"
  REVIEW_BRANCH="a staged folder"
  REVIEW_DIRTY="staged copies (SHAS.md maps each to its original) — this verdict covers the files as they were read"
elif [[ $IS_GIT -eq 0 ]]; then
  REVIEW_DIRTY="not a git repository — this verdict covers the files as they were read"
elif [[ -n "$(git -C "$REPO" status --porcelain 2>/dev/null)" ]]; then
  REVIEW_DIRTY="DIRTY — uncommitted changes present; this verdict covers the WORKING TREE, not $REVIEW_SHA"
  # Which files, so a deliberate untracked facts file reads as that and not as an accident.
  DIRTY_FILES="$(git -C "$REPO" status --porcelain 2>/dev/null | python3 -c '
import sys
rows = [l.rstrip("\n") for l in sys.stdin if l.strip()]
print(", ".join("`%s`" % r for r in rows[:10]) + (" and %d more" % (len(rows) - 10) if len(rows) > 10 else ""))')"
else
  REVIEW_DIRTY="clean"
fi
[[ $RUNNABLE -eq 1 ]] && REVIEW_DIRTY="$REVIEW_DIRTY; read in a disposable copy where Codex could run code"
if [[ $MIRROR -eq 1 ]]; then
  # The copy is what was read: the selected head, with the original's
  # uncommitted changes only when that head is what is checked out.
  # The commit the copy was made from, as pair_mirror.sh resolved it: the
  # checkout may have moved since.
  REVIEW_SHA="${MIRROR_SOURCE:-$REVIEW_SHA}"
  # Clean or not as the copy is, whatever the checkout is now.
  # Without the caller's GIT_* settings (a GIT_INDEX_FILE would compare the copy
  # with another index), and a failed status is not "clean".
  if _ms="$(env -u GIT_INDEX_FILE -u GIT_DIR -u GIT_WORK_TREE -u GIT_OBJECT_DIRECTORY -u GIT_COMMON_DIR \
             git -C "$MIRROR_DIR" status --porcelain 2>/dev/null)"; then :; else _ms="(status unavailable)"; fi
  if [[ -z "$_ms" ]]; then
    REVIEW_DIRTY="clean"; DIRTY_FILES=""
  else
    REVIEW_DIRTY="DIRTY — uncommitted changes present; this verdict covers the copy's working tree, not $REVIEW_SHA"
    DIRTY_FILES="$(printf '%s\n' "$_ms" | python3 -c '
import sys
rows = [l.rstrip("\n") for l in sys.stdin if l.strip()]
print(", ".join("`%s`" % r for r in rows[:10]) + (" and %d more" % (len(rows) - 10) if len(rows) > 10 else ""))')"
  fi
  [[ -n "${H:-}" && "$H" != "$START_HEAD" ]] && REVIEW_DIRTY="$REVIEW_DIRTY (the copy holds $REVIEW_SHA, not the checkout)"
  REVIEW_DIRTY="$REVIEW_DIRTY; read in a copy without ${MIRROR_WITHOUT[*]:-nothing}"
fi

# --- runnable copy and live browser (both optional) --------------------------
if [[ $RUNNABLE -eq 1 ]]; then
  # A runnable Codex may write to temp folders: the real repo, this skill (the
  # host runs its scripts later) and the review's artifacts must not be in one.
  bash "$SKILL_DIR/scripts/pair_scratch.sh" check "$(git -C "$REPO" rev-parse --show-toplevel)" "$SKILL_DIR" "$OUT_DIR" || exit 64
  # The copy would carry a denied folder inside the repository out to an allowed
  # one; a repository that holds one is copied from its copy without it.
  if [[ -n "$PAIR_DENY_TABLE" && $MIRROR -eq 0 ]]; then
    pair_deny_overlap "--runnable copies the repository" "$(git -C "$REPO" rev-parse --show-toplevel)" || exit 64
  fi
  SCRATCH_PARENT="$(mktemp -d "${TMPDIR:-/tmp}/pair-run.XXXXXX")"
  RUN_REPO="$(bash "$SKILL_DIR/scripts/pair_scratch.sh" create "$COPY_FROM" "$SCRATCH_PARENT")" \
    || { echo "could not make a runnable copy of $REPO" >&2; exit 71; }
fi
# shellcheck source=pair_browser.sh
source "$SKILL_DIR/scripts/pair_browser.sh"
RUN_PROMPT="$PROMPT_FILE"
if [[ -n "$DOMAINS" || $RUNNABLE -eq 1 || $MIRROR -eq 1 ]]; then
  # Not a temp folder: a runnable copy may write there, and the browser host
  # runs what this folder holds.
  mkdir -p "$HOME/.cache/pair-intelligence"
  PB_DIR="$(mktemp -d "$HOME/.cache/pair-intelligence/review.XXXXXX")"
  if [[ -n "$DOMAINS" ]]; then
    ENGINE=codex
    SHOTS="$PB_DIR/shots"
    PB_CHECK_DIR="$REPO"
    PB_SANDBOX_CWD="$RUN_REPO"
    PB_BASE_PROFILE=":read-only"; [[ $RUNNABLE -eq 1 ]] && PB_BASE_PROFILE=":workspace"
    pb_setup
  fi
  # The reviewed prompt is the caller's file (hashed above); this copy only adds
  # how to use the browser and the copy, and the sidecar names what was added.
  RUN_PROMPT="$PB_DIR/prompt.md"
  {
    [[ -n "$DOMAINS" ]] && pb_harness
    if [[ $RUNNABLE -eq 1 ]]; then
      printf '<harness>\nYou are working in a disposable copy of the repository at %s: the same commit with the same uncommitted changes. You may run tests and scripts and write files there; nothing you change reaches the real repository, and the network is off (no package downloads). Dependency folders such as node_modules or .venv are links to the real ones and read-only.\n</harness>\n\n' "$RUN_REPO"
    fi
    if [[ $MIRROR -eq 1 ]]; then
      mirror_harness
      pair_mirror_rewrite "$PROMPT_FILE" "$(git -C "$REPO" rev-parse --show-toplevel)" "$MIRROR_DIR"
    else
      cat "$PROMPT_FILE"
    fi
  } > "$RUN_PROMPT"
fi

# shellcheck source=codex_lockdown.sh
source "$SKILL_DIR/scripts/codex_lockdown.sh"
# Web search is set explicitly every run. Left unset, Codex gives the reviewer
# its web tool by default (measured 2026-11-04, codex-cli 0.165), and a page or
# file can steer a model into sending what it read out in a query. `codex exec`
# rejects a --search flag; the config key is the only route, and the search runs
# server-side at OpenAI, so it needs no egress from the sandbox.
if [[ -n "$DOMAINS" ]]; then
  # Read-only (or the writable copy) with one unix socket open, the broker's.
  SANDBOX_TIER=("${CODEX_BROKER_TIER[@]}")
  SANDBOX_FLAG=()
elif [[ -n "$PAIR_DENY_TABLE" ]]; then
  # Folders no reviewer may read: a permission profile, and no -s, which would
  # turn the profile off (codex_lockdown.sh).
  pair_deny_tier "$([[ $RUNNABLE -eq 1 ]] && echo :workspace || echo :read-only)"
  SANDBOX_TIER=("${CODEX_DENY_TIER[@]}")
  SANDBOX_FLAG=()
elif [[ $RUNNABLE -eq 1 ]]; then
  # Writes only inside the disposable copy (and temp dirs), network off.
  SANDBOX_TIER=(-c 'sandbox_mode="workspace-write"' -c 'sandbox_workspace_write.network_access=false')
  SANDBOX_FLAG=(-s workspace-write)
else
  # Verified, and contrary to what the -s flag's absence on `resume` suggests:
  # a resumed session does NOT inherit its original sandbox. Without this line a
  # resume silently falls back to the user's global config, which is frequently
  # danger-full-access. This must stay in COMMON, not the fresh-session branch.
  SANDBOX_TIER=(-c 'sandbox_mode="read-only"')
  SANDBOX_FLAG=(-s read-only)
fi

if [[ -n "$PAIR_DENY_TABLE" ]]; then
  pair_deny_preflight "$RUN_REPO" "${SANDBOX_TIER[@]}" || exit 71
fi

COMMON=(
  -m "$MODEL"
  -c "model_reasoning_effort=\"$EFFORT\""
  -c 'approval_policy="never"'
  "${SANDBOX_TIER[@]}"
  # Codex reads AGENTS.md natively and ignores CLAUDE.md. This makes CLAUDE.md a
  # first-class instruction file for the run, so the reviewer is held to the same
  # project rules the author was, with no AGENTS.md needed anywhere.
  -c 'project_doc_fallback_filenames=["CLAUDE.md"]'
  # The user's config.toml loads MCP servers (Linear, with write tools) and the
  # ChatGPT app's browser and computer-use plugins, all outside the sandbox; a
  # reviewer of untrusted code gets none of them. Auth still comes from
  # CODEX_HOME. The project-doc limit that config raised is restated, or a long
  # CLAUDE.md (torque's is ~394 KB) is cut at 32 KiB.
  --ignore-user-config
  "${CODEX_LOCKDOWN[@]}"
  -c 'project_doc_max_bytes=400000'
  -c "web_search=\"$WEB\""
  -o "$RAW"
)
[[ -n "$SCHEMA" ]] && COMMON+=(--output-schema "$SCHEMA")
[[ $IS_GIT -eq 0 ]] && COMMON+=(--skip-git-repo-check)

if [[ -n "$RESUME_ID" ]]; then
  # resume accepts neither -s nor -C. The working root comes from the original
  # session; the sandbox does not, which is why COMMON sets it via -c.
  CODEX_ARGS=(exec resume "$RESUME_ID" "${COMMON[@]}")
else
  CODEX_ARGS=(exec -C "$RUN_REPO" ${SANDBOX_FLAG[@]+"${SANDBOX_FLAG[@]}"} "${COMMON[@]}")
  [[ "$EPHEMERAL" -eq 1 ]] && CODEX_ARGS+=(--ephemeral)
fi

# `-` makes stdin the whole prompt. Redirecting stdin from the file also stops
# codex from blocking on an inherited non-tty stdin.
set +e
(cd "$RUN_REPO" && PATH="${PB_DIR:+$PB_DIR/bin:}$PATH" codex "${CODEX_ARGS[@]}" - < "$RUN_PROMPT") > "$LOG" 2>&1
STATUS=$?
set -e

if [[ $STATUS -ne 0 ]]; then
  echo "codex exited $STATUS; last lines of $LOG:" >&2
  tail -20 "$LOG" >&2
  exit $STATUS
fi
[[ -s "$RAW" ]] || { echo "codex produced no output; see $LOG" >&2; exit 70; }

SECS=$(( $(date +%s) - START_SECS ))
# Codex reads files only through shell commands, each logged as a line "exec".
# None means the verdict rests on the prompt alone: measured 2026-11-02, a
# prompt saying the reviewer "cannot run anything" gave 0 findings at confidence
# 0.2, and every other check passed.
READS="$(grep -cx 'exec' "$LOG" 2>/dev/null)" || READS=0
HEAD_AFTER="$(git -C "$REPO" rev-parse HEAD 2>/dev/null || echo unknown)"
WARNINGS=()
# A line of the log that names a denied path: a command that tried one (the
# sandbox refused it) or text that quotes one. Either way the caller should know.
DENY_TOUCHED=0
if [[ -n "$PAIR_DENY_TABLE" ]]; then
  DENY_TOUCHED="$(pair_deny_touched "$LOG" "$RUN_PROMPT" "$RAW")"
  [[ "$DENY_TOUCHED" -gt 0 ]] && WARNINGS+=("**$DENY_TOUCHED lines of the log name a path no reviewer may read.** The sandbox refuses those reads; check $LOG to see what tried (a search that widened, a prompt that names the path).")
fi
[[ "$READS" -eq 0 ]] && WARNINGS+=("**The reviewer ran no command, so it read no file.** Its verdict rests on the prompt alone. Usual causes: the prompt said it may not run anything (it reads only through shell commands: say it may read and run read-only commands), or this ran inside another sandbox.")
if [[ $IS_GIT -eq 1 && $MIRROR -eq 0 && "$HEAD_AFTER" != "$START_HEAD" ]]; then
  WARNINGS+=("**HEAD moved during the review**, from \`$START_HEAD\` to \`$HEAD_AFTER\`: a prompt that names HEAD may have been read at either. Name the sha in the prompt.")
fi
SUMMARY=""
if [[ -n "$SCHEMA" ]]; then
  SUMMARY="$(python3 - "$RAW" "$RUN_REPO" "$SKILL_DIR/scripts" <<'PY'
import json, sys, collections
sys.path.insert(0, sys.argv[3])
from render_review import short_path
try:
    d = json.load(open(sys.argv[1]))
except (OSError, ValueError):
    raise SystemExit(0)
f = d.get("findings") or []
c = collections.Counter(x.get("severity", "?") for x in f)
sev = ", ".join("%d %s" % (c[s], s) for s in ("critical", "high", "medium", "low") if c[s])
print("%s\t%d%s\t%s" % (d.get("overall_verdict", "?"), len(f), " (%s)" % sev if sev else "", d.get("overall_confidence", "?")))
order = {"critical": 0, "high": 1, "medium": 2, "low": 3}
for x in sorted(f, key=lambda x: order.get(x.get("severity"), 9)):
    title = " ".join(str(x.get("title", "?")).split())[:140]
    print("%s %s (%s:%s)" % (x.get("severity", "?"), title, short_path(x.get("file", "?"), sys.argv[2]), x.get("line_start", "?")))
PY
)"
  IFS=$'\t' read -r V_VERDICT V_FINDINGS V_CONF <<< "$(head -1 <<< "$SUMMARY")" || true
  FINDING_LINES="$(tail -n +2 <<< "$SUMMARY")"
  if [[ "${V_FINDINGS%% *}" == 0 ]] && python3 -c 'import sys; sys.exit(0 if float(sys.argv[1]) < 0.5 else 1)' "${V_CONF:-1}" 2>/dev/null; then
    WARNINGS+=("**No findings, at confidence ${V_CONF}.** A clean verdict the reviewer itself doubts: check that it reached the source before counting this round.")
  fi
fi
SESSION_ID="$(grep -oE 'session id: [0-9a-f-]{36}' "$LOG" | head -1 | awk '{print $3}' || true)"
[[ -z "$SESSION_ID" && -n "$RESUME_ID" ]] && SESSION_ID="$RESUME_ID"

# Record the session so a later run can continue this exact reviewer.
if [[ -n "$SESSION_ID" && "$EPHEMERAL" -eq 0 ]]; then
  KEY="${NAME:-$RESUME}"
  [[ -z "$KEY" ]] && KEY="$STAMP-$LABEL"
  python3 - "$SESSIONS" "$KEY" "$SESSION_ID" "$LABEL" "$MIRROR_DIR" "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1:]))' ${PAIR_DENY_INPUTS[@]+"${PAIR_DENY_INPUTS[@]}"})" ${MIRROR_WITHOUT[@]+"${MIRROR_WITHOUT[@]}"} <<'PY'
import json, pathlib, sys, datetime
p, key, sid, label, mirror = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
deny_read = json.loads(sys.argv[6])
d = json.loads(p.read_text() or "{}") if p.exists() else {}
d[key] = {"session_id": sid, "label": label,
          "updated_at": datetime.datetime.now(datetime.timezone.utc)
                        .isoformat(timespec="seconds").replace("+00:00", "Z")}
d[key]["deny_read"] = deny_read
if mirror:
    d[key]["mirror"] = mirror
    d[key]["mirror_without"] = sys.argv[7:]
p.write_text(json.dumps(d, indent=2) + "\n")
PY
  SESSION_KEY="$KEY"
fi

if [[ -n "$SCHEMA" ]]; then
  python3 "$SKILL_DIR/scripts/render_review.py" \
    --input "$RAW" --output "$MD" --repo "$RUN_REPO" \
    --model "$MODEL" --effort "$EFFORT" \
    --session "${SESSION_ID:-unknown}" --session-key "${SESSION_KEY:-}"
else
  cp "$RAW" "$MD"
  # A prose review is not JSON, so the warnings can go on top of it too.
  if [[ ${#WARNINGS[@]} -gt 0 ]]; then
    { for w in "${WARNINGS[@]}"; do printf '> ⚠️ %s\n' "$w"; done; printf '\n'; cat "$RAW"; } > "$MD"
  fi
fi

# Stamp provenance into the artifact the gate rule actually points at. Only for
# the rendered-markdown path -- without --schema the .md is a copy of the raw
# JSON, and prepending prose would corrupt it, so that case gets the sidecar only.
if [[ -n "$SCHEMA" && -f "$MD" ]]; then
  WARN_LINES=""
  for w in ${WARNINGS[@]+"${WARNINGS[@]}"}; do WARN_LINES+="> ⚠️ $w"$'\n'; done
  [[ -n "$WARN_LINES" ]] && WARN_LINES+=">"$'\n'
  DIRTY_LINE=""
  [[ -n "$DIRTY_FILES" ]] && DIRTY_LINE="> **Uncommitted:** $DIRTY_FILES"$'\n'
  PROV="$WARN_LINES$(printf '> **Reviewed:** `%s` on `%s` — working tree %s\n> **Prompt artifact:** `%s`  sha256 `%s`\n> **Prompt origin:** `%s`\n> **Label:** `%s` · **Session:** `%s`\n>\n> *A verdict covers the bytes it read — the repo sha AND the prompt hash. For a PLAN\n> round the repo sha is nearly meaningless and the prompt hash is the whole claim.\n> Cite them, or the citation is about a revision nobody has.*\n\n' \
      "$REVIEW_SHA" "$REVIEW_BRANCH" "$REVIEW_DIRTY" "$PROMPT_CITE" "$PROMPT_SHA" "$PROMPT_ORIGIN" "$LABEL" "${SESSION_ID:-unknown}")"
  # The uncommitted list goes right under the Reviewed line.
  [[ -n "$DIRTY_LINE" ]] && PROV="$(python3 -c '
import sys
prov, line = sys.argv[1], sys.argv[2]
head, sep, rest = prov.partition("\n> **Prompt artifact:**")
print(head + "\n" + line.rstrip("\n") + sep + rest)' "$PROV" "$DIRTY_LINE")"
  printf '%s\n\n' "$PROV" | cat - "$MD" > "$MD.tmp" && mv "$MD.tmp" "$MD"
fi
# Hash of the artifact AS IT FINALLY STANDS. Two things about this are load-bearing.
#
# WHY HERE, after the banner rewrite above: that rewrite is part of PRODUCING the
# artifact -- the banner IS the artifact -- so the bytes a later reader must be able
# to check include it. Hashing before the prepend would record a digest that can
# never match its own file on any --schema round, and the defect would ship green
# and surface only the first time somebody tried to verify something.
#
# WHY GUARDED: `set -euo pipefail` is in force (top of file), and an unguarded
# VAR="$(cmd)" carries the command's status, so a failure here would abort the
# script AFTER a paid review has already run -- losing the sidecar entirely. A hash
# that cannot be computed must degrade to an honest `unavailable`, never to a lost
# artifact. `|| true` on the substitution and a `:-` default are both required: the
# first stops the abort, the second covers a success that produced no output.
# `|| ARTIFACT_SHA=unavailable` sits OUTSIDE the substitution, deliberately. Written
# as "$(pipeline || true)" the failure is swallowed INSIDE, so a hasher that exits
# non-zero while emitting a valid-looking digest passes the shape check below and
# gets recorded as fact -- and every later verification then reports CHANGED for an
# untouched artifact. The `||` form keeps the pipeline's status (pipefail is on) and
# still cannot abort under `set -e`, because a compound with `||` is tested.
ARTIFACT_SHA="$(shasum -a 256 "$MD" 2>/dev/null | awk '{print $1}')" || ARTIFACT_SHA="unavailable"
# Then shape-check, because SUCCESS is not the same as a digest: a hasher exiting 0
# with malformed output would otherwise be recorded verbatim, putting a value in the
# sidecar that looks like data and is not. `unavailable` is the single honest answer
# for every way of not having a digest, so a reader never interprets a novel one.
[[ "$ARTIFACT_SHA" =~ ^[0-9a-f]{64}$ ]] || ARTIFACT_SHA="unavailable"

# Machine-readable sidecar, written UNCONDITIONALLY -- this is what a checker must read.
# The markdown header above exists only on the --schema path (without it the .md IS the raw
# JSON and prepending prose would corrupt it), so a checker keyed on the header would
# silently pass every --no-schema round: a check that cannot fail, on the artifact that
# decides whether a merge was reviewed.
# `prompt=` deliberately names the DURABLE copy beside this artifact, not the caller's path --
# that is the whole point of the copy above. `prompt_origin=` keeps the caller's path so the
# trail back to the author's working copy is not lost, and `prompt_durable=` lets a checker
# tell the two apart without string-matching a directory.
#
# ⚠️ `prompt_sha256` HASHES THE ORIGINAL, AND THE COPY IS BYTE-IDENTICAL TO IT BY
# CONSTRUCTION (plain cp, no rewriting). Both facts are needed together: the hash is what
# makes the durable copy checkable rather than merely present. If anything is ever
# interposed between the read and the copy, this claim breaks silently -- the citation
# would still resolve, to bytes whose hash no longer matches, which is the one failure
# mode worse than a dangling path.
#
# `prompt_relative=` is the citation a checker must try FIRST: it is a bare
# basename resolved against the SIDECAR's own directory, so it survives the set
# being moved, which the absolute `prompt=` does not. It is written only when the
# copy was made AND re-hashed to `prompt_sha256`, so its presence is exactly the
# condition `prompt_durable=yes` now asserts -- one fact, not two that can drift.
# `prompt=` and `prompt_origin=` are unchanged, so every existing reader keeps
# working and no sidecar already on disk becomes harder to interpret.
printf 'sha=%s\nbranch=%s\ntree=%s\nprompt=%s\nprompt_relative=%s\nprompt_sha256=%s\nprompt_origin=%s\nprompt_durable=%s\nlabel=%s\nsession=%s\nstamp=%s\nartifact_sha256=%s\n' \
  "$REVIEW_SHA" "$REVIEW_BRANCH" "$REVIEW_DIRTY" "$PROMPT_CITE" "$PROMPT_RELATIVE" "$PROMPT_SHA" \
  "$PROMPT_ORIGIN" "$([[ -n "$PROMPT_COPY" ]] && echo yes || echo no)" \
  "$LABEL" "${SESSION_ID:-unknown}" "$STAMP" "$ARTIFACT_SHA" > "$BASE.provenance"
# What the run added to the reviewed prompt: a browser (its domains) and/or a
# runnable copy. New keys at the end, so existing readers are unaffected.
printf 'browser_domains=%s\nrunnable=%s\n' "${DOMAINS:-none}" "$([[ $RUNNABLE -eq 1 ]] && echo yes || echo no)" >> "$BASE.provenance"
printf 'reads=%s\nhead_after=%s\nseconds=%s\n' "$READS" "$HEAD_AFTER" "$SECS" >> "$BASE.provenance"
[[ -n "$RANGE" ]] && printf 'range=%s\n' "$RANGE" >> "$BASE.provenance"
[[ $MIRROR -eq 1 ]] && printf 'mirror=yes\nmirror_without=%s\nmirror_range=%s\n' "${MIRROR_WITHOUT[*]:-}" "${MB:+$MB..}$MH" >> "$BASE.provenance"
[[ "$DENY_TOUCHED" -gt 0 ]] && printf 'deny_touched=%s\n' "$DENY_TOUCHED" >> "$BASE.provenance"

echo "RAW_JSON=$RAW"
echo "CODEX_LOG=$LOG"
echo "REVIEWED_SHA=$REVIEW_SHA"
echo "REVIEWED_TREE=$REVIEW_DIRTY"
[[ -n "$SESSION_ID" ]] && echo "SESSION_ID=$SESSION_ID"
[[ -n "${SESSION_KEY:-}" ]] && echo "SESSION_NAME=$SESSION_KEY"
keep_shots
[[ -d "$BASE.shots" ]] && echo "SHOTS=$BASE.shots"
for w in ${WARNINGS[@]+"${WARNINGS[@]}"}; do echo "codex_review: WARNING ${w//\*\*/}" >&2; done
if [[ -n "$SUMMARY" ]]; then
  echo "VERDICT=$V_VERDICT"; echo "FINDINGS=$V_FINDINGS"
  [[ -n "${FINDING_LINES:-}" ]] && while IFS= read -r l; do echo "FINDING=$l"; done <<< "$FINDING_LINES"
  echo "CONFIDENCE=$V_CONF"
fi
[[ -n "$RANGE" ]] && echo "RANGE=$RANGE"
[[ $MIRROR -eq 1 ]] && echo "MIRROR=a copy without ${MIRROR_WITHOUT[*]:-nothing}"
[[ "$DENY_TOUCHED" -gt 0 ]] && echo "DENY_TOUCHED=$DENY_TOUCHED"
echo "READS=$READS"
echo "SECONDS=$SECS"
if [[ "$READS" -eq 0 ]]; then echo "STATUS=unread"; else echo "STATUS=ok"; fi
STATUS_DONE=1
echo "REVIEW_MD=$MD"
[[ "$READS" -eq 0 ]] && exit 72
exit 0
}
