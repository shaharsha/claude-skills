# Engines: Codex and Gemini

`scripts/pair.sh` already handles everything below. Read this when a run fails,
when you need a flag the script does not expose, or when you call a CLI by hand.
Gemini measurements that name no model, dated before 2026-11-17 or undated, were
taken on Gemini 4 Argon, the default until then; the default was then Hydrogen and is, since
2026-12-02, Neon for reviews and consults (at medium until 2026-12-19, then high). Most
have not been re-run on either.
This skill's own Codex measurements that name no model, dated before 2026-11-21
or undated, were taken on an earlier default: GPT-6.1 Sol from 2026-09-29,
GPT-6 Astra from 2026-09-23, GPT-5.6 Sol before. It is now GPT-6.2 Sol.

## Codex (OpenAI)

Tested on codex-cli 0.179.0, signed in with a ChatGPT plan.

- **Model:** `gpt-6.2-sol` by default since 2026-11-21 (GPT-6.1 Sol before).
  Efforts `low` to `max`. Usage counts against the ChatGPT plan's limits, not an
  API bill. On Artificial Analysis (Intelligence Index v5) 6.2 Sol scores 54.9
  at `high` for $0.56 a task, against 6.1 Sol's 50.3 for $0.59, at the same
  $2 / $10 per 1M; 57.3 at `max` for $1.01. A ChatGPT login needs codex-cli
  0.166 or later for it: 0.165 answered "The 'gpt-6.2-sol' model is not
  supported when using Codex with a ChatGPT account". Two things OpenAI reports
  for the 6.2 models: they leave a known obstacle out of the final answer more
  often (Codex's own developer prompt, which `codex exec` uses, reduces that,
  so still check the answer shows it reached the material), and they refuse a
  wider set of dual-use security work; for a review that probes exploits or
  attack chains, `--model gpt-6.1-sol`.
- **`--model gpt-6.3-astra`** (Dec 11 2026; OpenAI's flagship, $8 / $40 per 1M,
  efforts `low` to `max`) answered the four-check smoke consult right in 10 s
  at `medium` on codex-cli 0.172 (2026-12-19). On Artificial Analysis index
  v5.1 (Dec 19; not comparable with the v5 figures above, every model dropped
  2-5 points) it scores 57.6 at `high` for $2.39 a task in 306 s and 53.7 at
  `medium` for $1.20, against 6.2 Sol's 51.1 at `high` for $0.65 and 53.8 at
  `max` for $1.14. Usage still counts against the ChatGPT plan, at the plan's
  rate for the bigger model. Two notes for a reviewer: OpenAI's system card
  calls it more likely to proceed without asking when a permission is needed
  (the sandbox keeps a review read-only either way), and on BullshitBench it
  pushes back on a false premise 32% of the time at `low` and 52% at `max` (6.2
  Sol 46% and 42%). Not measured on this skill's reviews yet.
- **What the script passes on every call:** `--json` (events on stdout), `-o` (the
  final answer), `--skip-git-repo-check`, the sandbox as both `-s` and
  `-c sandbox_mode=...` (with denied folders, a permission profile and no `-s`), `approval_policy="never"`, `web_search`
  (`disabled` / `cached` / `live`), CLAUDE.md as a fallback instruction file, and
  the prompt on stdin.
- **`--ignore-user-config`, on every call (codex_review.sh too).** This machine's
  `~/.codex/config.toml` loads the Linear MCP server (with write tools) and the
  ChatGPT app's browser, Chrome and computer-use plugins, all running outside the
  sandbox. A reviewer of untrusted code gets none of them. Auth still comes from
  `~/.codex`; the script restates `project_doc_max_bytes=400000`, which that
  config raised so torque's ~394 KB CLAUDE.md is not cut at 32 KiB.
- **Features off, on every call (`codex_lockdown.sh`).** `--ignore-user-config`
  is not enough: Codex turns some account-level features on with no config at
  all. Measured 2026-11-04: a read-only consult could list the account's ChatGPT
  app connectors (`list_mcp_resources` → `codex_apps`), which act through your
  account outside the sandbox. The script sets `features.<name>=false` for app
  connectors, plugins, browser and computer use, hooks, image generation and
  plugin installs; with them off, the same call lists nothing, and
  `--selftest` checks that after every upgrade. `codex_review.sh` also sets
  `web_search` on every call (off unless `--web`/`--search`): left unset, Codex
  gives the reviewer its web tool by default.
- **Folders no model may read** (`--deny-read`, `~/.config/pair-intelligence/deny-read`,
  `PAIR_DENY_READ`). The read-only sandbox reads the whole disk, and on
  2026-11-12 a reviewer pointed at one repository opened a benchmark answer-key
  folder beside it. With a list, the scripts swap `sandbox_mode` for a
  permission profile (`default_permissions="pair_review"`, extending
  `:read-only` or, for `--runnable`, `:workspace` with its network off) whose
  `filesystem` table denies each path, given and resolved, and pass no `-s`:
  in codex-cli 0.165 `-s` turns a profile off. Before Codex starts, `codex
  sandbox` with the same tier must be refused each path that exists, or the run
  stops (exit 71). Tested 2026-11-13: cat, ls, stat, cp -r, git -C, a symlink
  into the folder and the `/private` spelling were all refused, and a live
  `codex exec` got "Operation not permitted" through a symlink. Codex's prompt
  names the denied paths (PR #23924), so it knows they exist. A denied path
  inside a git repository denies that repository's git directory too (history,
  reflogs and stray objects can all hold the file), so a run in that repository
  reads a copy made for it (`pair_mirror.sh`): the trees of the commits it needs,
  without the denied paths, committed with the original authors and dates so
  their shas are the same every run, plus the uncommitted changes, also without
  them. The copy lives under `~/.cache/pair-intelligence/mirrors/`, one folder per
  session (a resumed one is rebuilt at the same path), and is removed after each
  run. A resumed session must run with every deny entry it began with, config
  lines and `--deny-read` flags alike: one missing stops it (`STATUS=deny_missing`,
  naming the entry), so pass the same flags again. A line `<repo> :: <path>` in the list denies that path in the repository,
  in every worktree `git worktree list` shows for it, and in a clone of the same
  `origin`: torque keeps its benchmark answers in `agent/bench` of every checkout,
  and on 2026-12-03 a review in the main checkout, with nothing denied, printed
  147 lines of them from an `rg` that widened to the whole repository. Gemini
  reads under `--cwd`, each `--image` and each `--read`: one that overlaps a
  denied path is refused (exit 64). `--runnable` copies the copy.
- **A cut turn returns no text.** A Codex consult at high effort over two
  repositories was cut at 600 s with nothing (2026-11-13), so a consult at
  `high` or above now defaults to 1200 s.
- **Log noise:** `git: error: couldn't create cache file '/tmp/xcrun_db-...'`
  lines in a Codex log come from the read-only sandbox and are harmless.
- **Reads are counted.** Codex reads files only through shell commands, so
  `pair.sh` prints `READS=` (commands it ran) and stops a review or consult
  that read nothing in a folder with something to read: `STATUS=unread`, exit
  72, the answer kept. `codex_review.sh` does the same from its log (exit 72,
  a warning on top of the review). Measured three times, 2026-11-02 to 11-04,
  each with every other check passing: a prompt saying the model "cannot run
  anything" (taken as a ban on reading) and a run inside another sandbox.
- **A live browser** (`--domains`, any mode, browse included) swaps the sandbox
  flags for a permission profile: `default_permissions="pair_browse"` extending
  `:read-only` (`:workspace` with `--runnable`), with
  `network.enabled=true`, `--enable network_proxy` (no domain rules, so the proxy
  refuses every host) and one `network.unix_sockets` entry, the broker's. Tested
  with `codex sandbox`: the broker answers; the internet gets 403 at the proxy;
  other sockets, the repo and `/tmp` refuse; reads still work. `network_proxy` is
  marked experimental, so `pair_preflight.py` re-checks all four inside the same
  profile before every such run, and Codex does not start if one fails (exit 71).
- **`--runnable`** (review, consult; `codex_review.sh` too): Codex runs in a
  detached git worktree of the repo with the uncommitted changes applied and the
  untracked files copied (`pair_scratch.sh`), as `workspace-write` with
  `network_access=false`, and the copy is removed after the run (staged changes
  land in its index, so `git diff --cached` inside works too). It runs the
  repository's own code, so use it on code you would run yourself. `:workspace`
  also lets it write to `/tmp` and `$TMPDIR` (measured), so the real repo, this
  skill and the run's output may not live there (refused, exit 64): Codex could
  edit the repo, or a script the host runs later. With a browser too,
  nothing the browser host runs or writes may live there: its socket folder sits
  in `~/.cache/pair-intelligence/sock`, and run files under a temp `PAIR_OUT` are
  refused (exit 64), or Codex could rewrite the host wrapper or plant a link
  where a screenshot lands.
- **Success** is a `turn.completed` event with a non-empty answer file. Codex exits
  0 when its tools failed, so the exit code alone means nothing.
- **Sessions:** `codex exec resume <id>` continues one; the script maps your
  `--name` labels to ids in `~/.cache/pair-intelligence/sessions.json`, under a
  lock, and a resumed session keeps its engine, mode and directory.
- **What the event stream leaves out:** image views (`view_image`) do not appear in
  `--json` events; they are in the session log under `~/.codex/sessions/`. Judge an
  image round by its answer (coordinates, quoted on-screen text). A browse round can
  read hundreds of thousands of input tokens, almost all from cache.

Traps, each seen in testing:

- **Hangs on stdin.** With a prompt argument and an open, non-terminal stdin it
  waits forever on "Reading additional input from stdin" (upstream issue #20919,
  open). Send the prompt on stdin with `-`, or redirect `< /dev/null`.
- **`-i` swallows the prompt.** The image flag takes several values, so a prompt
  after it is read as a file name. Give image paths in the prompt instead; Codex
  opens them itself.
- **Resume drops the sandbox.** A resumed session falls back to the global config
  (often `danger-full-access` on this machine) unless the sandbox is passed again
  with `-c sandbox_mode=...`.
- **`codex exec --search` is rejected.** Use `-c web_search="live"`.
- **`ERROR codex_models_manager ... failed to refresh available models`** can
  appear in a log when the model list cannot be fetched; the run is unaffected.
- **Nested sandboxes fail.** Started inside another tool's sandbox it reports
  `sandbox_apply: Operation not permitted` or that "the shell host failed during
  handshake", and may still exit 0 with an apology for an answer, or answer
  confidently from the prompt alone ("I could not independently read checkout
  files", 2026-11-04). Run it outside; `READS=0` is the sign.
- **Chrome will not start inside its sandbox**, and its built-in browser cannot
  run from `codex exec` ("The browser access host is unavailable": it needs a
  pipe only the desktop app provides, and its Chrome backend is your logged-in
  Chrome). The script's own browser works around both.
- **agent-browser's socket is not safe to hand over.** A client with different
  settings makes the daemon relaunch Chrome its way, allow-list gone (measured).
  Hence the broker: Codex's `pair-browser` sends its arguments to
  `pair_broker.py`, which runs the grammar wrapper outside the sandbox.
- **`codex mcp-server` was removed** (0.154). Its replacement, `codex app-server`,
  is marked experimental, so this skill keeps to `codex exec`.
- **PDFs are not accepted as input.** Convert them first.
- **It cannot run code read-only on macOS:** `python3` dies on its temp and cache
  directories (`couldn't create cache file ... Operation not permitted`), and the
  turn still ends `ok`. Its runtime claims are deductions; it usually says so.
  Use `--runnable` when the review should run the tests.

By hand, read-only:

```bash
codex exec -s read-only -c 'sandbox_mode="read-only"' --skip-git-repo-check \
  --json -o /abs/answer.md - < /abs/prompt.md > /abs/events.jsonl
```

## Gemini (Google), through agy (the default)

Tested on the Antigravity CLI (`agy`) 1.4.12 with a Gemini API key, 2026-11-02.

- **Auth: Vertex AI or an API key, never the Antigravity login.** Google's FAQ
  forbids driving agy from other tools with that login. `PAIR_AGY_AUTH` picks:
  - `vertex` (what `auto`, the default, picks when `PAIR_AGY_ADC` names a file,
    or the `~/.config/gcloud/adc-agy-*.json` files hold exactly one
    service-account key, or there is exactly one such file): plain Vertex AI,
    billed to the project (startup credits). Best is a service-account key with
    only `roles/aiplatform.user` (billed to its `quota_project_id` if it has one,
    else its `project_id`), which never
    expires; this Mac has `adc-agy-sa-shahar-personal.json`. A copy of your own
    ADC (project from its `quota_project_id`) works too but expires, see below. agy reads the project from that
    field before `GOOGLE_CLOUD_QUOTA_PROJECT`, and the main
    `application_default_credentials.json` pins another client's project, so the
    script refuses it. `meta.json` records `auth: vertex:<project>`. Google ends
    these logins on a schedule (the token refresh answers `invalid_rapt`), and
    agy then says "Run 'agy' to log in", pointing at the login this skill must
    not use. So the script refreshes the token once before each run: when the
    login has expired, `auto` falls back to the API key and says so, a forced
    `vertex` stops (exit 69), and either way the message gives the fix: run
    `gcloud auth application-default login`, then refresh the copy
    (`~/.local/bin/agy-vertex --refresh-adc` on this Mac).
    A project's tokens-per-minute quota can run out on a long Argon review
    (seen: `429 RESOURCE_EXHAUSTED` after 10 and after 30 minutes, once with an
    answer written but the turn marked ERROR). On the Vertex route the script
    waits a minute and continues the same conversation once, if at least two
    minutes of the time limit are left (`PAIR_AGY_RETRY_WAIT` sets the wait). A
    turn that still ends on the quota is `STATUS=quota`, exit 75, with the
    reason there was no retry: wait a few minutes and rerun, with a narrower
    prompt or a lower `--web-budget`, or set `PAIR_AGY_AUTH=key`. A 429 that
    comes after the answer's step finished (seen twice: a later call hit it)
    leaves the answer whole, so that run is `STATUS=ok` with no retry and a
    note in `stderr.log`. If agy fails before any output with "authentication
    required" (seen once on Vertex, gone on the next run), the script retries
    once; a second failure is `STATUS=auth`, exit 69. agy's message then says
    to run `agy` to log in: ignore it, this skill never uses that login;
  - `key`: `"modelProvider": "gemini"` in `--settings` and the key in
    `GEMINI_API_KEY` (from the environment, else OpenCode's `auth.json`). Never
    combine the two: `modelProvider` switches a Vertex run back to the key.
  Neither secret reaches argv or the output.
- **Models:** reviews and consults default to `gemini-4-neon` at `high`
  (Neon since 2026-12-02, at `medium` until 2026-12-19: on AA index v5.1 Neon
  scores 50.5 at `medium` and 56.8 at `high`, for about twice the cost and 1.7x
  the time; `high` is not yet measured on real reviews). Ideate, research and
  browse stay on `gemini-4-hydrogen`
  (the default for everything from 2026-11-17). **`gemini-helium`** (Dec 18
  2026) succeeds Hydrogen at the same $1.50 / $7.50 and is Google's upgrade
  target for it; Hydrogen is still served. agy lists Helium only when it runs
  on its own Google login, which this skill never uses: on the Vertex and
  API-key routes agy 1.6.1 serves a model list built into the binary, which
  lacks it (`STATUS=bad_model`, exit 64, on 2026-12-19), and its `--settings`
  refuses `customModels`. So `--model gemini-helium` runs through OpenCode
  when neither `--backend` nor `PAIR_GEMINI_BACKEND` picks a backend, calling
  the Gemini API with the key: the four-check smoke consult came back right in
  4 s at `high`. OpenCode has no `pair-fs`, so a Helium review cannot run git:
  put the diff in a file under `--cwd` and name it in the prompt. Its levels are `minimal` to
  `xhigh`. On AA index v5.1 (Dec 19) Helium scores 49.8 at `high` for $2.28 a
  task in 383 s and 54.8 at `xhigh` for $3.80, against Hydrogen's 46.8 ($2.17)
  and 49.9 ($3.61) at 30-40% more time; but it hallucinates about twice as
  often (16-18% against 8-9%). On Vertex it is served on `global` and `us`
  only. **Gemini 4 Argon is deprecated** (2026-12-15): requests to
  `gemini-4-argon` from existing projects now run on Carbon at Carbon's
  price, and new projects cannot call it. Three real torque reviews (a
  code diff and two plans) rerun on both settings with their original prompts:
  Neon `medium` and Hydrogen `high` each caught the same 14 of the 24 findings
  of the Codex round, Neon added 9 new real findings to Hydrogen's 5, both made
  2 wrong claims, and Neon took 1,395 s against 1,726 s for about 30% less money
  (from token counts at list price; most of the saving on the diff). On the plan read against two repositories
  both caught only 3 of Codex's 11, so a Gemini review adds to a Codex round and
  does not replace it; and Neon stated a finding a live check refuted with
  "Confidence: High", so do not take its confidence labels at face value. On
  Artificial Analysis (Intelligence Index v5, list prices, pulled 2026-12-02)
  Neon scores 54.9 at `medium` for $1.90 a task, 59.8 at `high` for $3.74 and
  61.5 at `xhigh` for $6.44; Hydrogen 41.1 at `medium` for $0.80, 51.0 at
  `high` for $1.87 and 54.1 at `xhigh` for $3.16; Carbon 60.1 at `high` for
  $7.76; Argon 50.5 at `high` for $7.06. Hydrogen runs about 220 output tokens a
  second, Argon 108. A review or consult runs at `high` on any model unless `--effort` or the
  id names an effort.
  `--model gemini-4-carbon` stays for the hardest plans, though on AA v5.1
  Neon `high` now beats it (56.8 for $4.39 a task against 55.1 for $8.80). The
  id carries the effort: `gemini-4-neon-high` (the script adds `-<effort>` to
  `--model gemini-4-neon`); `--effort xhigh` works on Hydrogen, Neon and Helium,
  `minimal` on Helium only. Neon `high` answered the same smoke consult in 35 s
  (2026-12-02), and Neon `medium` a similar four-check consult in 13 s, all right. A smoke test on 2026-11-17 (one small consult through agy, all
  four right): Hydrogen `high` 26 s, Argon `high` 33 s, Hydrogen `xhigh` 65 s,
  Carbon `high` 173 s.
- **Run folders pile up** under `~/.cache/pair-intelligence` (273 by
  2026-11-13). To prune: `find ~/.cache/pair-intelligence -mindepth 1 -maxdepth 1
  -type d -mtime +14 -exec rm -rf {} +` (sessions.json stays).
- **Cost:** a Gemini run prints `TOKENS=in:N,out:N,cached:N`, and `out` includes
  thinking (the sums matched the billing export to the token on 2026-11-04 and
  11-05). Per 1M tokens, Hydrogen costs $1.50 input, $7.50 output and $0.075
  cached input, flat, and Helium the same; Neon $3 / $15 / $0.15; Carbon $4 /
  $20 / $0.20 (its launch promotion, which halved that, ended on Nov 30 2026;
  Argon, now deprecated, ran at the same price). From Jan 12 2027 a cache write
  on a Gemini 4 model through the Gemini API costs 1.25x input (Batch exempt). Measured on Argon, over 69 runs on
  2026-11-02 to 11-07 at list price, a review cost a median $3.32 (90th
  percentile $5.66, highest $10.53; the median read 3.3M input and cached
  tokens) and a consult $1.08 ($3.08). Several engines or rounds per document
  multiply it: a five-page reference panel across sessions came to about
  $90-104. An Argon fix-delta round still read broadly (340K-950K input
  tokens for a three-finding delta, 2026-11-10; not yet measured on Hydrogen or Neon):
  run fix-delta rounds on Codex.
- **What the script sets up:**
  - a private HOME (`~/.local/share/pair-intelligence/agy-home`, `PAIR_AGY_HOME`)
    so your agy settings, login, hooks and MCP servers stay out;
  - an empty workspace under `$TMPDIR`, outside any repository, removed after
    the run. The project is a folder agy may read, never its workspace (see
    traps);
  - a PreToolUse hook in that home, `agy_gate.py`, which decides every tool call
    from this run's `agy-policy.json`: reads only under `--cwd` (plus images and
    the shots folder), no `.env` or key files under any name, case or link;
    shell commands only `pair-fs`, `pair-browser` (with `--domains`) and
    `pair-fetch` (with `--web live`), and only when zsh would take every word
    literally (outside quotes just letters, digits and `_./:@,+=%-`; nothing but
    `$`, backquote, backslash and `!` refused inside double quotes; single quotes
    free); `search_web` unless `--web off`; every other tool refused, its own
    `read_url_content` included. Two limits keep a turn from ending with nothing
    (see traps): after 70% of `--timeout` every tool is refused with a reason
    telling the model to answer now, and searches plus `pair-fetch` reads stop
    at `--web-budget` (default 40 for research, 20 otherwise; ignored with a
    warning on Codex and OpenCode, whose search nothing can count; reads of local
    files do not count). The prompt states both up front, and asks the model to
    quote a file only with text it read in that turn, with path and line
    (2026-11-04: an Argon review quoted plan text that was not there). A
    review's default `--timeout` is 30 minutes on Gemini (20 on Codex): 4 of 10
    good Argon reviews ran past 1000 s (2026-11-02/04; Neon and Hydrogen are faster). Its decisions land in
    `RUN_DIR/gate.log`;
  - a settings floor under the gate: writes, MCP, URL reads and actuation, and
    the metacharacter pattern denied, so a broken gate still cannot write;
  - stream-json in and out, `--print-timeout`, `--disable-slash-commands`,
    `--conversation <id>` to resume.
- **`pair-fs`** (`pair_fs.py`): `ls`, `find GLOB`, `grep` (ripgrep, gitignore
  aware) and `git status|diff|log|show|blame|ls-files|cat` with an allow-list of
  flags. Every path is resolved and must stay inside the roots. Files named like
  secrets (`.env*`, keys, `.netrc`...; any case, through any link) never print.
  Git has many ways to name a file's contents, so none is accepted: a revision
  has no `:` (no `HEAD:file`, `:0:file`, reflog dates) and may not be a blob id
  or a tag that points at one, values attach to their flag (`-U3`,
  `--format=X`: git reads a separate word as a revision), `-L` is blame-only
  and numeric, `--follow` is gone, and every diff, show and log excludes secret
  files by pathspec. `pair-fs git cat REV PATH` reads a file
  at a revision with the path checked. Git runs only when the repository sits
  inside the roots (its history would show the rest) and its config names no
  program (filters, `gpg.program`, pagers, drivers, includes and the like),
  judged on each key's section and variable: a branch or remote whose name holds
  "driver" or "helper" no longer turns git off (it did, 2026-11-04); on
  top, fsmonitor, pager, external diff, textconv, hooks and signature checks
  are switched off per call. Protection is by file name: a secret pasted into
  `config.py` is just code to it.
- **`pair-fetch`** (`pair_fetch.py`, `--web live` only): one public http(s) page
  as text, checked on every redirect against loopback, private and metadata
  addresses, wrapped in untrusted-content markers.
- **Success** is a `result` event with status SUCCESS, a non-empty response and
  no `denied_actions`. `RUN_DIR/tools.txt` lists every tool call with the gate's
  refusals, which is how you see what Gemini read and searched. A read the gate
  refused, of a file the prompt names, makes the run `STATUS=blocked` (exit 71):
  on 2026-12-03 a review whose plan sat in `/tmp` answered only "I am blocked,
  please copy the file" and still reported ok. `pair.sh` also warns before the
  run about each file the prompt names outside the readable folders; `--read
  <path>` adds one (agy only; OpenCode reads only inside `--cwd`).

Traps, each seen in testing:

- **Length limits are not followed.** Asked for "at most 12 items" and "30
  lines", Argon wrote 16 items and about 40 KB (2026-11-05), as Google says it
  does. Read the answer file rather than printing it whole, and shape what you
  need with the prompt's structure, not a count.
- **A dropped connection can end a turn early** ("stream idle timeout", "read:
  operation timed out", "cannot rewind body after connection loss"; four runs,
  2026-11-07 to 11-12). The script continues the same conversation once after
  10 s, on either route, if time is left. When the answer's step had finished
  before the drop, the answer is whole and the run reports `STATUS=ok` (two
  runs came back "failed" with a complete 31-41 KB answer before this). A batch
  that asks for many labels in one answer can hit the output limit: split it.
- **`GIT=off`** means pair-fs refused git for the run, and Gemini saw the
  working tree only: on 2026-11-11 it read main instead of the PR head and all
  11 answers came back unsure. pair-fs refuses a repository whose config names a
  program git could run; `core.hooksPath` (husky) is no longer among them,
  since no command it runs fires a hook. For a ref or a diff, stage it with
  `pair_stage.sh` or check it out in a worktree.

- **A project as workspace runs its code.** agy loads `.agents/` hooks, MCP
  servers, rules and agents from its workspace and each parent up to the repo
  root, and it started a repo's `mcp_config.json` server even with `mcp(*)`
  denied. Hence the scratch workspace. A side effect: the repo's AGENTS.md is
  not loaded; put the conventions that matter in the prompt.
- **An Ask ends the run silently.** Anything its rules leave at "ask" is
  auto-denied in headless mode, and the run then ends with an empty response,
  status SUCCESS and exit 0. The gate answers every call so this does not happen;
  if it does, the script reports `STATUS=denied`.
- **No list, grep or page tools in key mode.** The model gets read, write, shell,
  search and agent-management tools only; `pair-fs` and `pair-fetch` fill the
  gap. Without a fetcher it ran 12 searches and opened no page.
- **Rules cannot govern search or scheduling.** `search_web`, `schedule`,
  `send_message` and the subagent tools have no permission action, and
  `read_url(*)` does not stop search; the gate does.
- **Its own browser tools attach to your real Chrome** (DevTools MCP, logged-in
  profile). The gate refuses them; use `--domains`.
- **Its shell is zsh.** A command line is expanded before any wrapper sees it,
  and a glob qualifier such as `*(e:'cmd':)` runs code (measured: `*(.)`
  expanded). Hence the gate's word-by-word check.
- **Its own `--print-timeout` returns "partial output" as SUCCESS, exit 0**, and
  only stderr says the turn was cut. Cut during tool calls, that output is
  nothing: three runs on 2026-11-02 (10, 20 and 30 minutes, 19 to 222 steps)
  all came back empty. The script reports `STATUS=timeout` (exit 124), keeps an
  answer if one arrived, and otherwise says there is none and how many tool
  calls were made. The gate's deadline exists so this does not happen.
- **Unlimited search eats the time and the quota.** Given a review and
  `--web cached` for 30 minutes, Argon ran 159 searches, each narrower than the
  last, until Vertex answered 429; with `--web live` it read 86 pages in 20
  minutes. Neither run wrote an answer. Hence `--web-budget`.
- **`--sandbox` and `--mode plan` are not read-only:** the first confines only
  shell commands and leaves the project writable, the second is a prompt prefix.
- **Hangs on stdin**, like the others: the script feeds stream-json from a file.

## Gemini, through OpenCode v2 (`--backend opencode`)

The fallback. Same model and key, about three times the input tokens per call
(OpenCode's system prompt; measured on Argon), no web search, and no live browser
outside browse. In the 2026-11-02 comparison (same model and effort, Argon) the two matched on a review,
a screenshot with five planted defects (both found all five) and a consult.
OpenCode won research until agy got `pair-fetch`; after that agy read the same
primary sources (API reference, all six SDK READMEs) and cited them directly.

Tested on OpenCode 2.6.4 with a Gemini API key (2.2.5 before 2026-12-19). Its
`models` list did not show `gemini-helium` on 2026-12-19, yet a run with
`--model gemini-helium` worked: the id goes to the API as given.

- **Binary:** `/Applications/OpenCode.app/Contents/Resources/opencode-cli` (the
  desktop app's v2 CLI). The `opencode` on PATH may be the older v1, whose flags
  differ, and both share one database already migrated to v2, so do not drive it
  with v1. Override the path with `PAIR_OPENCODE`.
- **Models:** the same defaults as on agy: `gemini-4-neon` at `high` for
  reviews and consults ($3 / $15 per million tokens, no free tier),
  `gemini-4-hydrogen` otherwise ($1.50 / $7.50; a rate-limited free tier on the
  API key). Effort is the variant (a `-high` suffix on the id is read the same way):
  `#low`, `#medium`, `#high` (`#xhigh` on Hydrogen, Neon and Helium; `#minimal` on Helium). Argon at low spent no
  reasoning tokens and got a simple check wrong, so the script defaults to
  medium or high.
- **What the script passes:** `run --standalone --agent pair --format json`, the
  model as `google/<model>#<effort>`, `-f` per image, `-s <id>` to continue a
  session, and the prompt on stdin (an argument would show in `ps`).
- **The `pair` agent** is injected through `OPENCODE_CONFIG_CONTENT`: deny
  everything, then allow read, glob and grep, plus webfetch unless the mode's web
  setting is `off` (review and browse default to off); deny `.env` files. Tools it
  may not use are not offered to the model at all. In browse mode the only shell
  command it allows is the generated `pair-browser` wrapper, with redirection,
  `$`, backquotes, parentheses, braces and `~` refused on the raw text (zsh
  runs code from a glob qualifier); OpenCode skips `export` and matches raw
  command text, so the wrapper, not the pattern, does the real checking. `OPENCODE_DISABLE_CLAUDE_CODE=1` keeps Claude's own instructions and
  skills out of its context.
- **Events:** `step_start`, `text`, `tool_use`, `step_finish` (tokens, cost and a
  `reason`: `tool-calls` mid-turn, `stop` at the end) and `error` (for example
  `provider.no-route` for a bad model id). A turn whose last step did not finish
  with `stop` is reported `STATUS=incomplete`; the answer file then holds only
  what arrived. It exits 1 on an
  error and also when one of its tools failed, so the script reads the events.

Traps:

- **Hangs on stdin**, like Codex. Keep stdin closed.
- **No web search:** the search tool appears but every call returns "Web search
  cancelled". `webfetch` works for URLs you give it.
- **Your global OpenCode config still loads**, including its MCP servers. The
  `pair` agent cannot call their tools, but they start, and their credentials sit
  in that file.
- **v2 reads `AGENTS.md`, not `CLAUDE.md`.** A repo's CLAUDE.md conventions do not
  reach Gemini; put what it needs in the prompt.
- **No schema enforcement.** Ask for the layout in the prompt and check it.
- **`--standalone` matters:** without it, runs go through the desktop app's shared
  background service.

Not wired, but worth knowing: calling the Gemini API directly gives Google Search
grounding, enforced JSON and PDF input with no agent overhead, at the cost of
having no local file tools.
