# shellcheck shell=bash
# Sourced by pair.sh and codex_review.sh: the Codex features a second-opinion
# run must not have.
#
# --ignore-user-config drops the user's MCP servers and plugins from config.toml,
# but these features are on by default without any config (codex-cli 0.165,
# `codex features list`). Measured 2026-11-04: with --ignore-user-config alone, a
# read-only consult listed the account's ChatGPT app connectors
# (list_mcp_resources -> server "codex_apps"), which act through the user's
# account outside the sandbox; with these off, it listed none. Browser and
# computer use drive a real browser or desktop, hooks run local commands, and a
# reviewer needs no image generation or plugin installs.
#
# -c features.<name>=false rather than --disable <name>: a name a later Codex
# drops is then an unknown config key, not an unknown flag.
CODEX_LOCKDOWN=()
for _feature in apps plugins remote_plugin plugin_sharing browser_use browser_use_external \
    browser_use_full_cdp_access computer_use in_app_browser in_app_local_automation hooks \
    image_generation skill_mcp_dependency_install tool_suggest; do
  CODEX_LOCKDOWN+=(-c "features.$_feature=false")
done
unset _feature

# --- folders no second opinion may read ----------------------------------------------
# Codex's read-only sandbox reads the whole disk: on 2026-11-12 a reviewer pointed
# at one repository opened a benchmark answer-key folder beside it on its own.
# A permission profile denies reads of named paths (codex-cli 0.165:
# permissions.<profile>.filesystem = {"<abs path>" = "deny"}; tested with `codex
# sandbox` on 2026-11-13: cat, ls, stat, cp -r, git -C, a symlink into the folder
# and the /private spelling were all refused). Passing -s to `codex exec` turns a
# profile off, so a run with denied folders passes none.
#
# The list: one path per line in ${XDG_CONFIG_HOME:-~/.config}/pair-intelligence/deny-read
# (# starts a comment), then PAIR_DENY_READ (colon-separated), then --deny-read.
# Each must be absolute or start with ~/, or be `<repo> :: <path inside it>`. Sets PAIR_DENY (array of absolute paths)
# and PAIR_DENY_TABLE (the TOML inline table, empty when there is nothing to deny).
pair_deny_load() {  # args: the --deny-read values
  local cfg="${XDG_CONFIG_HOME:-$HOME/.config}/pair-intelligence/deny-read" tmp p
  tmp="$(mktemp "${TMPDIR:-/tmp}/pair-deny.XXXXXX")"
  python3 - "$cfg" "${PAIR_DENY_READ:-}" "$@" > "$tmp" <<'PY' || { rm -f "$tmp"; return 64; }
import os, sys
cfg, env, flags = sys.argv[1], sys.argv[2], sys.argv[3:]
items = []
if os.path.isfile(cfg):
    for line in open(cfg, encoding="utf-8", errors="replace"):
        line = line.split("#", 1)[0].strip()
        if line:
            items.append(line)
import re, subprocess
# Colon-separated, but a `<repo> :: <path>` entry keeps its double colon.
items += [p for p in re.split(r"(?<!:):(?!:)", env) if p.strip()] + flags
for it in items:
    if "\n" in it or "\r" in it:
        sys.stderr.write("a path no reviewer may read cannot hold a line break: %r\n" % it); sys.exit(64)
def absolute(p):
    p = p.strip()
    if "\n" in p or "\r" in p:
        sys.stderr.write("a path no reviewer may read cannot hold a line break: %r\n" % p); sys.exit(64)
    if p.startswith("~/"):
        p = os.path.join(os.path.expanduser("~"), p[2:])
    if not os.path.isabs(p):
        sys.stderr.write("a folder no reviewer may read must be an absolute path or start with ~/: %s\n" % p)
        sys.exit(64)
    return p
def git_out(*a):
    r = subprocess.run(["git", "-c", "core.fsmonitor=false", *a], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else None
def remote_key(url):
    # git@github.com:Org/Repo.git, https://github.com/Org/Repo -> github.com/org/repo
    u = (url or "").strip().lower()
    u = re.sub(r"^[a-z+]+://", "", u)
    u = re.sub(r"^[^@/]+@", "", u)
    u = u.replace(":", "/", 1) if "/" not in u.split(":", 1)[0] else u
    return re.sub(r"(\.git)?/*$", "", u)
# `<repo> :: <path inside it>`: that path in the repository, in every worktree git
# lists for it, and in the repository the run reads when that is another clone of
# the same remote. Torque keeps benchmark answers in agent/bench in every checkout
# (40 worktrees on 2026-12-19), which no single absolute path covers.
run_repo = os.environ.get("PAIR_DENY_RUN_REPO", "")
expanded = []
for item in items:
    # Any "::" makes it a repository line, whatever the spacing: read as one plain
    # path, a typo would deny a path that does not exist and protect nothing.
    if "::" not in item:
        expanded.append(item)
        continue
    parts = [x.strip() for x in item.split("::")]
    if len(parts) != 2 or not parts[0] or not parts[1]:
        sys.stderr.write("`%s` must be `<repo> :: <path inside it>`\n" % item.strip()); sys.exit(64)
    repo, rel = absolute(parts[0]), parts[1]
    if os.path.isabs(rel) or rel.startswith("~") or ".." in rel.split("/") or not rel.strip("/."):
        sys.stderr.write("in `%s`, the part after :: must be a path inside the repository\n" % item.strip()); sys.exit(64)
    rel = rel.strip("/")
    wts = git_out("-C", repo, "worktree", "list", "--porcelain")
    if wts is None:
        sys.stderr.write("the deny-read list names %s, which is not a git repository; fix the list (%s)\n" % (repo, cfg)); sys.exit(64)
    for line in wts.splitlines():
        if line.startswith("worktree "):
            expanded.append(os.path.join(line[len("worktree "):], rel))
    origin = git_out("-C", repo, "remote", "get-url", "origin")
    if run_repo and origin:
        top = git_out("-C", run_repo, "rev-parse", "--show-toplevel")
        theirs = git_out("-C", run_repo, "remote", "get-url", "origin") if top else None
        if top and theirs and remote_key(theirs) == remote_key(origin):
            expanded.append(os.path.join(top.strip(), rel))
paths = []
for p in expanded:
    p = absolute(p)
    # Both spellings: the path as given and with its links resolved.
    for q in (os.path.normpath(p), os.path.realpath(p)):
        if q not in paths:
            paths.append(q)
# A denied path inside a git repository can be read from its object store without
# opening the file: `git show HEAD:held/key.txt`, a reflog entry, a stash, even a
# loose object left by a `git add` that was undone. No check of history finds them
# all (a review, 2026-11-13, found four ways past one), so the repository's git
# directory is denied with it, whatever git knows about the path, and named on the
# second output. Keep answer keys outside the repositories you review.
import subprocess
def common_dir(d):
    r = subprocess.run(["git", "-C", d, "-c", "core.fsmonitor=false", "rev-parse", "--path-format=absolute",
                        "--git-common-dir"], capture_output=True, text=True)
    return os.path.realpath(r.stdout.strip()) if r.returncode == 0 and r.stdout.strip() else ""
# Where git keeps the history of a denied path: the repository around it, and any
# repository, linked worktree or submodule inside a denied folder, whose storage
# may live outside it (a worktree's .git is a file pointing elsewhere; found in a
# review, 2026-11-13).
places = []
for p in list(paths):
    d = p
    while not os.path.isdir(d) and d != os.path.dirname(d):
        d = os.path.dirname(d)
    places.append(d)
    if os.path.isdir(p):
        seen = 0
        def unreadable(err):
            # A folder that cannot be listed may hide a worktree: refuse rather than guess.
            sys.stderr.write("cannot check %s for git repositories (%s); deny-read needs to list every folder in it\n"
                             % (getattr(err, "filename", p), err.strerror or err))
            sys.exit(64)
        for root, dirs, files in os.walk(p, onerror=unreadable):
            seen += 1
            if seen > 200000:
                sys.stderr.write("%s is too large to check for git repositories inside it; deny a narrower folder\n" % p)
                sys.exit(64)
            if ".git" in dirs or ".git" in files:
                places.append(root)
            dirs[:] = [x for x in dirs if x != ".git"]
# A repository may read objects from other stores (objects/info/alternates,
# from `git clone --reference` or `--shared`): the denied files' blobs can sit
# there, outside its git directory, so each store is denied too, transitively.
def alternates(objdir, seen):
    f = os.path.join(objdir, "info", "alternates")
    try:
        # One entry per LF, as git reads it (splitlines would also break at U+2028).
        lines = open(f, "rb").read().decode("utf-8", "surrogateescape").split("\n")
    except FileNotFoundError:
        return
    except OSError as err:
        sys.stderr.write("cannot read %s (%s); deny-read needs every object store\n" % (f, err)); sys.exit(64)
    for line in lines:
        line = line.rstrip("\r")   # a path may end in a space; only line ends go
        if not line or line.startswith("#"):
            continue
        alt = os.path.realpath(line if os.path.isabs(line) else os.path.join(objdir, line))
        if alt not in seen:
            seen.append(alt)
            alternates(alt, seen)
gitdirs = []
for d in places:
    common = common_dir(d)
    if not common:
        continue
    if common not in paths:
        paths.append(common)
    if common not in gitdirs:
        gitdirs.append(common)
    stores = []
    alternates(os.path.join(common, "objects"), stores)
    for alt in stores:
        if alt not in paths:
            paths.append(alt)
# Third: the entries as given (config lines, PAIR_DENY_READ, flags), so a resumed
# session can check that none was dropped; repository lines re-expand each run.
sys.stdout.write("".join(q + "\0" for q in paths) + "\0" + "".join(q + "\0" for q in gitdirs)
                 + "\0" + "".join(q.strip() + "\0" for q in items))
PY
  PAIR_DENY=(); PAIR_DENY_GITDIRS=(); PAIR_DENY_INPUTS=()
  local part=0
  while IFS= read -r -d '' p; do
    if [[ -z "$p" ]]; then part=$((part + 1)); continue; fi
    case $part in 0) PAIR_DENY+=("$p") ;; 1) PAIR_DENY_GITDIRS+=("$p") ;; *) PAIR_DENY_INPUTS+=("$p") ;; esac
  done < "$tmp"
  rm -f "$tmp"
  PAIR_DENY_TABLE=""
  [[ ${#PAIR_DENY[@]} -gt 0 ]] && PAIR_DENY_TABLE="$(python3 -c 'import json, sys; print("{" + ",".join("%s=\"deny\"" % json.dumps(p) for p in sys.argv[1:]) + "}")' "${PAIR_DENY[@]}")"
  return 0
}

# Refuse a folder or file that overlaps a denied path either way: a root inside a
# denied folder, or a denied path inside a root. Used for Gemini's readable roots
# (--cwd and each --image: it reads under them by its own rules) and for the
# repository a --runnable copy is made from (the copy would carry the files out
# of the denied folder into an allowed one).
pair_deny_overlap() {  # $1: what it is (for the message), $2: the path
  local p
  for p in ${PAIR_DENY[@]+"${PAIR_DENY[@]}"}; do
    # macOS volumes ignore letter case by default: /x/Held and /x/held are one folder.
    if python3 -c '
import os, sys, unicodedata
def key(p):
    p = os.path.realpath(p)
    # macOS volumes ignore case and Unicode composition by default.
    return unicodedata.normalize("NFC", p).lower() if sys.platform == "darwin" else p
c, p = key(sys.argv[1]), key(sys.argv[2])
sys.exit(0 if os.path.commonpath((c, p)) in (c, p) else 1)' "$2" "$p"; then
      echo "$1 $2 overlaps $p, which no reviewer may read (the pair-intelligence deny-read list); stage only what the run needs with pair_stage.sh and point there" >&2
      return 64
    fi
  done
}

# True (0) when the repository at $1 has its git directory denied: a denied path
# lies inside it or inside a linked worktree of it, so a run there could not read
# its history. pair.sh and codex_review.sh then run in a copy (pair_mirror.sh).
pair_deny_repo_denied() {  # $1: a folder in the repository the run reads
  local common g
  common="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || return 1
  common="$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$common")"
  for g in ${PAIR_DENY_GITDIRS[@]+"${PAIR_DENY_GITDIRS[@]}"}; do
    [[ "$g" == "$common" ]] && return 0
  done
  return 1
}

# Refuse a run in a repository whose git directory is denied, where no copy can
# be made (a --runnable round, which copies the real repository).
pair_deny_repo_check() {  # $1: the repository the run reads
  if pair_deny_repo_denied "$1"; then
    echo "the repository at $1 holds a path no reviewer may read, so its git directory is denied with it and the run could not read its history; stage what the run needs with pair_stage.sh (no history) and point there, or keep the denied path outside the repository" >&2
    return 64
  fi
  return 0
}

# The denied paths inside the repository around $1, relative to its top, one per
# line: what its copy leaves out. Exit 64 when a denied path holds the whole
# repository (a copy would have nothing in it).
pair_deny_inside() {  # $1: a folder in the repository
  python3 - "$(git -C "$1" rev-parse --show-toplevel)" ${PAIR_DENY[@]+"${PAIR_DENY[@]}"} <<'PY'
import os, sys, unicodedata
def key(p):
    # macOS volumes ignore case and Unicode composition by default.
    return unicodedata.normalize("NFC", p).lower() if sys.platform == "darwin" else p
top, denied = os.path.realpath(sys.argv[1]), sys.argv[2:]
ktop = key(top)
rels = []
for p in denied:
    for q in (os.path.normpath(p), os.path.realpath(p)):
        kq = key(q)
        if os.path.commonpath((ktop, kq)) == kq:
            sys.stderr.write("%s is inside %s, which no reviewer may read; there is nothing to copy\n" % (top, q))
            sys.exit(64)
        if os.path.commonpath((ktop, kq)) != ktop:
            continue
        # The part below the top; the copy leaves it out in any letter case.
        # The components below the top, in the spelling the deny path gives them:
        # git's icase folds ASCII letters only, so a lowercased É would miss.
        rel = "/".join([c for c in q.split("/") if c][len([c for c in top.split("/") if c]):])
        # The git directory is never copied (the copy is built from trees).
        if rel == ".git" or rel.startswith(".git/") or rel in rels:
            continue
        rels.append(rel)
print("\n".join(rels))
PY
}

# Prove, inside the very tier the run will use, that each denied path that exists
# is refused, through its resolved spelling (a symlink itself sits in an allowed
# folder; what it points to is what must be refused). `ls -d DIR/.` and `wc -c
# FILE` print nothing of the contents even when allowed. This also catches a later
# Codex that renames or drops the profile keys.
pair_deny_preflight() {  # $1: the folder to run in; rest: the sandbox tier's -c arguments
  local dir="$1" p real out; shift
  for p in ${PAIR_DENY[@]+"${PAIR_DENY[@]}"}; do
    [[ -e "$p" ]] || continue
    real="$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$p")"
    if [[ -d "$real" ]]; then
      out="$(cd "$dir" && codex sandbox "$@" -- /bin/ls -d "$real/." 2>&1)"
    else
      out="$(cd "$dir" && codex sandbox "$@" -- /usr/bin/wc -c "$real" 2>&1)"
    fi
    if [[ "$out" != *"Operation not permitted"* ]]; then
      echo "the deny-read check failed, so Codex was not started: inside the run's sandbox $p was readable ($out)" >&2
      return 71
    fi
  done
}

# The sandbox tier for a run with denied folders: read-only, or the writable
# runnable copy with its network off (sandbox_workspace_write.network_access is
# ignored once a profile is active). Sets CODEX_DENY_TIER.
pair_deny_tier() {  # $1: :read-only or :workspace
  CODEX_DENY_TIER=(-c 'default_permissions="pair_review"' -c "permissions.pair_review.extends=\"$1\""
                   -c "permissions.pair_review.filesystem=$PAIR_DENY_TABLE")
  [[ "$1" == ":workspace" ]] && CODEX_DENY_TIER+=(-c 'permissions.pair_review.network.enabled=false')
  return 0
}

# How many lines of a run's log name a denied path: a command that tried one (the
# sandbox refused it, or, with nothing denied at the time, read it), a search that
# widened to the whole disk, or a prompt that quotes the path. Prints the count.
# Lines that only repeat the prompt or the answer (the log echoes both) are not
# counted: on 2026-12-19 a live run's 3 hits were all the prompt and the answer.
pair_deny_touched() {  # $1: the log, $2: the prompt sent, $3: the answer file
  python3 - "$1" "${2:-}" "${3:-}" ${PAIR_DENY[@]+"${PAIR_DENY[@]}"} <<'PY'
import sys
log, sent, answer = sys.argv[1:4]
denied = [d.rstrip("/") for d in sys.argv[4:] if d.rstrip("/")]
def read(p):
    try:
        return open(p, encoding="utf-8", errors="replace").read() if p else ""
    except OSError:
        return ""
known = read(sent) + "\n" + read(answer)
n = 0
for l in read(log).splitlines():
    if any(d in l for d in denied) and l.strip() not in known:
        n += 1
print(n)
PY
}

# The prompt as the model gets it when it reads a copy: paths into the original
# repository point into the copy instead, where git works and Gemini may read.
# A prompt naming /abs/torque/api/x.py otherwise sends the reviewer back to the
# original, whose git directory is denied. Prints the rewritten text.
pair_mirror_rewrite() {  # $1: prompt file, $2: the repository's top, $3: the copy
  python3 - "$1" "$2" "$3" <<'PY'
import os, re, sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
copy = sys.argv[3].rstrip("/")
spellings = {sys.argv[2].rstrip("/"), os.path.realpath(sys.argv[2])}
# macOS: /var, /tmp and /etc are links into /private, and a prompt may use either.
spellings |= {t[len("/private"):] for t in spellings if t.startswith("/private/")}
for top in sorted(spellings, key=len, reverse=True):
    # Only the whole path: not /x/torque inside /x/torque-brand or /private/x/torque.
    text = re.sub(r"(?<![\w./-])" + re.escape(top) + r"(?![\w.-])", lambda m: copy, text)
sys.stdout.write(text)
PY
}

# The paths a session's copy left out when it began (sessions.json "mirror_without"),
# one per line: a resumed session leaves them out too, even when this run's deny
# list no longer names them. $2 is a label or a session id.
pair_session_without() {  # $1: sessions.json, $2: label or session id
  python3 - "$1" "$2" <<'PY'
import json, pathlib, sys
p, key = pathlib.Path(sys.argv[1]), sys.argv[2]
d = json.loads(p.read_text() or "{}") if p.exists() else {}
v = d.get(key) or next((x for x in d.values() if x.get("session_id") == key), {})
if v.get("mirror") and not isinstance(v.get("mirror_without"), list):
    sys.stderr.write("session %s ran in a copy but its record does not say what the copy left out; start a fresh session\n" % key)
    sys.exit(64)
print("\n".join(v.get("mirror_without") or []))
PY
}

# A resumed session must run with every deny entry it began with (a config line,
# PAIR_DENY_READ or a --deny-read flag): refused (64) when one is missing, naming
# it. Checked rather than replayed: a repository line in the current list then
# re-expands to the worktrees that exist now (replaying the old expansion missed
# a worktree added between rounds, 2026-12-19). Uses PAIR_DENY_INPUTS.
pair_session_deny_check() {  # $1: sessions.json, $2: label or session id
  python3 - "$1" "$2" ${PAIR_DENY_INPUTS[@]+"${PAIR_DENY_INPUTS[@]}"} <<'PY'
import json, os, pathlib, sys
p, key, now = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3:]
d = json.loads(p.read_text() or "{}") if p.exists() else {}
v = d.get(key) or next((x for x in d.values() if x.get("session_id") == key), {})
def norm(e):
    e = e.strip()
    return os.path.expanduser(e) if e.startswith("~/") else e
have = {norm(e) for e in now}
missing = [e for e in (v.get("deny_read") or []) if norm(e) not in have]
if missing:
    sys.stderr.write("session %s began with deny-read entries this run does not have: %s. Pass each again "
                     "with --deny-read (or restore it in the deny-read list), or start a fresh session.\n"
                     % (key, "; ".join(missing)))
    sys.exit(64)
PY
}

# Adds each line of $2 to the array named $1 unless an element equals it exactly.
pair_add_unique() {  # $1: array name, $2: lines
  local _line _have _e
  while IFS= read -r _line; do
    [[ -n "$_line" ]] || continue
    _have=0
    eval 'for _e in ${'"$1"'[@]+"${'"$1"'[@]}"}; do if [[ "$_e" == "$_line" ]]; then _have=1; fi; done'
    [[ $_have -eq 1 ]] || eval "$1"'+=("$_line")'
  done <<< "$2"
}
