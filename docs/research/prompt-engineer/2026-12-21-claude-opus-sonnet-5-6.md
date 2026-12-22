# Claude Opus 5.6 and Sonnet 5.6 (2026-12-21)

Record for the update of the `prompt-engineer` skill on 2026-12-21, the day Anthropic released both models. It was asked for as "there's new claude opus 5.6 and sonnet 5.6", then "research them online and add/edit the skill". It is built on top of the Dec 19 round (`2026-12-19-gemini-helium-gpt-6-3-astra.md`).

## What was checked

| Vendor | Pages read (all fetched 2026-12-21) | Result |
|---|---|---|
| Anthropic | Release notes, models overview, both models' overview, what's-new, migration and prompting pages, the system card, the launch post, and the API pages listed below | **Opus 5.6 and Sonnet 5.6** (`claude-opus-5-6`, `claude-sonnet-5-6`), both Dec 21. No Fable 5.6, no Haiku 5.6 |
| OpenAI | API changelog and models index | No new API text model since GPT-6.3 Astra. GPT-Ada was announced on Dec 21 as an invitation-only preview; it is not on the API models page, so the skill names it only where it appears on GDPx |
| Google | Gemini API changelog | No new text model since Gemini Helium |

## Sources

Anthropic (`platform.claude.com/docs/en/...` unless noted):
- C1 `models/overview`, `about-claude/models/choosing-a-model`, `about-claude/pricing`, `about-claude/model-deprecations`, `release-notes/overview`
- C2 `models/opus-5-6/overview`, `/whats-new-opus-5-6`, `/migration-guide`
- C3 `models/sonnet-5-6/overview`, `/whats-new-sonnet-5-6`, `/migration-guide`
- C4 `build-with-claude/prompt-engineering/prompting-claude-opus-5-6` and `prompting-claude-sonnet-5-6`; also the Opus 5.5, Sonnet 5.5 and Fable 5.2 guides and `claude-prompting-best-practices`
- C5 `build-with-claude/preserved-thinking` with `/prefix-checks`, `build-with-claude/thinking/reference/blocks`, `build-with-claude/thinking/titles`
- C6 `build-with-claude/structured-outputs/later-models` and `/output-that-never-matches`
- C7 `build-with-claude/refusals-and-fallback` with `/pricing`, `/reference/categories`, `/reference/fallback-models`, `/server-side-fallback/requests`
- C8 `build-with-claude/effort`, `/effort-per-message`, `/fast-mode`, `/task-budgets`, `/mid-conversation-system-messages`, `/claude-on-amazon-bedrock-legacy`; `agents-and-tools/tool-use/async-tools`, `/advisor-tool`, `/server-tools` and `/computer-use-tool`; `api/service-tiers`; `about-claude/models/optimizing-for-cost-and-intelligence`
- C9 `manage-claude/api-and-data-retention` and `manage-claude/enterprise-frontier-safeguards/overview`
- C10 `release-notes/system-prompts/claude-opus-5-6` and `claude-sonnet-5-6` (the Claude app's prompts)
- C11 System card for Claude Opus 5.6 and Sonnet 5.6 (PDF) and the launch post on anthropic.com

Independent:
- R1 CodeRabbit's evaluation of both models as code reviewers, Dec 21
- A1 Artificial Analysis free API, pulled 2026-12-21 23:07 IST (825 variants, index version 5.1), pulled again at 23:23 to look for speed data
- A2 Artificial Analysis model pages, one per table row
- B1 BullshitBench `data/v2/latest/leaderboard.csv`, repository at `6335f62` (268 rows)
- B2 GDPx, `gdpx.semianalysis.com`, read in a browser with all 33 models selected: overall, safety-classifier domains excluded, and software engineering
- B3 Arena Agent leaderboard, `arena.ai/leaderboard/agent`, board dated Dec 21

## The two models: facts used

**Opus 5.6.** $4 / $20, cache reads $0.20; 1M context, 128K output; thinking always on, default effort `medium`; Oct 2026 cutoff. 30-day data retention unless the organization is eligible for ZDR. Fast mode only on the two Claude Models on Google Cloud options; no 300K batch output. New against Opus 5.5: the `frontier_llm` category and broader `cryptanalysis` coverage.

**Sonnet 5.6.** $2 / $10, cache reads $0.10; same limits and cutoff; thinking always on (`between_tools` now returns 400), default effort `medium` (Sonnet 5.5's is `high`). The `cryptanalysis` category is new against Sonnet 5.5. ZDR-eligible, which makes it the strongest Claude under standard ZDR by AA score.

**Both, against 5.5.** The prefix check returns 400 for every account; Opus 5.6's thinking blocks are read by Opus 5.6 only; structured outputs can end with `schema_enforcement_failed` or without matching the schema; thinking summaries arrive only after a block's reasoning ends; the old computer-use tool is rejected on Bedrock too.

## Benchmarks: what changed since Dec 19

- **AA Intelligence Index v5.1.** 72 rows: the 62 of Dec 19, with the same index and cost, and ten new ones. AA has no speed or time figures for either new model yet.
- **Cost frontier, computed by script.** Everything above 54 points is now Sonnet 5.6 `high` and Opus 5.6 at all five levels. GPT-6.3 Astra `high`, `xhigh` and `max`, Neon `xhigh` and Fable 5.2 `max` left it.
- **Time frontier** (models with speed data only): Helium `medium` left it; the rest is as on Dec 19.
- **AA sub-benchmarks** were read again for every current model; the skill now shows them as a table. The 5.6 models lead on code. On AA-Briefcase and GDPval-AA the 5.5 models have the best scores, at `max`; at `medium` Opus 5.6 is ahead of Opus 5.5 on both.
- **GDPx:** Opus 5.6 first (33.7%, $48.36), GPT-Ada 33.6%, GPT-6.3 Astra 29.3%, Sonnet 5.6 fourth (22.1%, $28.27). Software engineering: Sonnet 5.6 66.7%, Opus 5.6 60.0%, next 28.9%.
- **Arena and BullshitBench** have no 5.6 row yet.

## What changed in the skill

| File | Change |
|---|---|
| `references/claude.md` | Model list turned into a table; the API contract rewritten for "Claude 5.5 on, 5.6 included" with a carry-over table for thinking blocks; new *Structured outputs on 5.6 models*; async tools; effort, caching, fast mode, refusals and fallback, code review updated |
| `references/claude-opus.md` | New *Prompting Opus 5.6*, *When to stay on Opus 5.5*, and *To Opus 5.6* checklists |
| `references/claude-sonnet-haiku.md` | New *Prompting Sonnet 5.6* and *To Sonnet 5.6* checklist; Sonnet 5.5 marked previous |
| `references/claude-fable.md` | When Fable 5.2 is still worth it; its specs moved here from `claude.md`; fallbacks and carry-over corrected; *To Fable 5.2 (from Opus 5.6)* |
| `references/claude-cost.md` | Notes on what was not re-measured on 5.6 |
| `references/model-selection.md` | Table, curves, sub-benchmark table, per-model entries, Arena, GDPx, decision rules, retention |
| `references/model-selection-refresh.md` | Launch-day gaps in AA's data; matching on slug instead of display name |
| `SKILL.md` | In-place edits to routing, effort, caching, thinking and tool cells; still 495 lines, description unchanged |
| `README.md`, `SOURCES.md`, `use-cases.md`, `evals.md`, `langgraph.md`, `agent-harness-patterns.md`, `gemini-4.md`, `grok.md`, `templates/tool-description-template.md` | Mentions of the current Claude models; which app prompts hold a decline for the rest of the conversation |

## Data

Artificial Analysis, pulled 2026-12-21 (index v5.1). `-` = AA has no figure.

| Model | Effort | Intel | Cost / task ($) | Time / task (s) | Output tokens / task | tok/s (API) | Halluc. (%) | Time on Dec 19 (s) |
|---|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| Claude Opus 5.6 | max | 64.822 | 11.371 | - | 199395 | - | 31.0 | - |
| Claude Opus 5.6 | xhigh | 61.985 | 3.350 | - | 68207 | - | 36.1 | - |
| Claude Opus 5.6 | high | 61.202 | 2.122 | - | 44804 | - | 34.7 | - |
| Claude Opus 5.6 | medium (default) | 58.912 | 1.577 | - | 34427 | - | 35.2 | - |
| Claude Opus 5.6 | low | 58.707 | 1.417 | - | 30932 | - | 36.3 | - |
| Claude Sonnet 5.6 | max | 59.140 | 7.818 | - | 221098 | - | 34.6 | - |
| Claude Sonnet 5.6 | xhigh | 57.398 | 2.795 | - | 100196 | - | 38.9 | - |
| Claude Sonnet 5.6 | high | 54.250 | 1.404 | - | 56733 | - | 39.2 | - |
| Claude Sonnet 5.6 | medium (default) | 49.066 | 0.730 | - | 32059 | - | 42.7 | - |
| Claude Sonnet 5.6 | low | 45.924 | 0.553 | - | 24620 | - | 41.7 | - |
| Claude Fable 5.2 | max | 61.621 | 32.630 | 3033.8 | 333452 | 110 | 59.3 | 3073.7 |
| Claude Fable 5.2 | xhigh | 58.985 | 18.260 | 1802.1 | 198503 | 110 | 60.4 | 1817.1 |
| Claude Fable 5.2 | high (default) | 58.053 | 11.003 | 1103.5 | 121622 | 110 | 58.0 | 1116.4 |
| Claude Fable 5.2 | medium | 53.538 | 4.612 | 507.5 | 55057 | 108 | 58.5 | 502.3 |
| Claude Fable 5.2 | low | 50.642 | 3.740 | 415.8 | 45778 | 110 | 56.4 | 418.5 |
| GPT-6.3 Astra | max | 61.458 | 8.065 | 962.0 | 52586 | 55 | 64.0 | 976.9 |
| GPT-6.3 Astra | xhigh | 58.929 | 3.367 | 441.0 | 23932 | 54 | 58.2 | 436.5 |
| GPT-6.3 Astra | high | 57.640 | 2.392 | 300.0 | 17061 | 57 | 53.0 | 306.4 |
| GPT-6.3 Astra | medium (default) | 53.679 | 1.205 | 173.4 | 9845 | 57 | 50.0 | 182.7 |
| GPT-6.3 Astra | low | 38.628 | 0.408 | 71.8 | 3923 | 55 | 51.2 | 75.6 |
| Gemini 4 Neon | xhigh | 59.105 | 7.521 | 1202.7 | 157912 | 131 | 14.4 | 1255.0 |
| Gemini 4 Neon | high (default) | 56.832 | 4.389 | 800.1 | 102828 | 129 | 13.9 | 848.7 |
| Gemini 4 Neon | medium | 50.508 | 2.179 | 441.0 | 57031 | 129 | 16.2 | 467.3 |
| Gemini 4 Neon | low | 38.796 | 1.016 | 206.7 | 25615 | 124 | 18.8 | 208.8 |
| Gemini 4 Carbon | high | 55.122 | 8.800 | 1435.0 | 133744 | 93 | 11.4 | 1549.8 |
| Gemini 4 Carbon | medium (default) | 53.395 | 7.526 | 1236.3 | 114618 | 93 | 4.2 | 1340.6 |
| Gemini 4 Carbon | low | 50.217 | 8.011 | 1154.1 | 91664 | 79 | 19.8 | 1234.0 |
| Claude Opus 5.5 | max | 55.133 | 12.222 | 1690.8 | 201839 | 119 | 50.3 | 1728.1 |
| Claude Opus 5.5 | xhigh | 53.573 | 7.398 | 1100.0 | 124859 | 114 | 65.0 | 1127.8 |
| Claude Opus 5.5 | high | 47.642 | 4.167 | 665.4 | 72909 | 110 | 63.9 | 675.2 |
| Claude Opus 5.5 | medium (default) | 44.708 | 2.912 | 479.8 | 53333 | 111 | 66.9 | 493.7 |
| Claude Opus 5.5 | low | 31.767 | 1.164 | 216.4 | 23592 | 109 | 66.3 | 218.8 |
| Gemini Helium | xhigh | 54.761 | 3.800 | 681.1 | 165826 | 243 | 18.1 | 648.7 |
| Gemini Helium | high (default) | 49.811 | 2.280 | 390.5 | 96988 | 248 | 15.8 | 382.6 |
| Gemini Helium | medium | 39.925 | 0.909 | 181.4 | 44277 | 244 | 19.9 | 173.5 |
| Gemini Helium | low | 25.109 | 0.209 | 63.3 | 13916 | 220 | 29.7 | 62.1 |
| Gemini Helium | minimal | 20.879 | 0.150 | 48.1 | 10838 | 225 | 59.2 | 45.2 |
| GPT-6.2 Sol | max | 53.809 | 1.142 | 667.5 | 45378 | 68 | 55.4 | 717.8 |
| GPT-6.2 Sol | xhigh | 51.794 | 0.733 | 403.8 | 27876 | 69 | 56.2 | 445.8 |
| GPT-6.2 Sol | high | 51.059 | 0.648 | 347.4 | 23859 | 69 | 60.0 | 380.0 |
| GPT-6.2 Sol | medium | 47.894 | 0.474 | 243.2 | 16811 | 69 | 61.1 | 272.4 |
| GPT-6.2 Sol | low | 35.913 | 0.220 | 125.4 | 8092 | 65 | 65.8 | 141.3 |
| Claude Sonnet 5.5 | max | 51.958 | 12.248 | 2265.1 | 347468 | 153 | 43.3 | 2333.0 |
| Claude Sonnet 5.5 | xhigh | 46.395 | 4.964 | 1068.5 | 151752 | 142 | 61.7 | 1088.2 |
| Claude Sonnet 5.5 | high (default) | 37.667 | 1.980 | 513.3 | 73076 | 142 | 63.6 | 507.7 |
| Claude Sonnet 5.5 | medium | 27.870 | 0.941 | 272.0 | 38874 | 143 | 50.0 | 280.0 |
| Claude Sonnet 5.5 | low | 23.092 | 0.628 | 202.8 | 27141 | 134 | 47.7 | 204.3 |
| Gemini 4 Hydrogen | xhigh | 49.929 | 3.606 | 790.4 | 168816 | 214 | 8.5 | 863.0 |
| Gemini 4 Hydrogen | high (default) | 46.773 | 2.165 | 483.5 | 96272 | 199 | 8.7 | 545.2 |
| Gemini 4 Hydrogen | medium | 35.980 | 0.903 | 221.1 | 44606 | 202 | 12.5 | 249.8 |
| Gemini 4 Hydrogen | low | 22.030 | 0.410 | 85.1 | 15959 | 188 | 18.8 | 90.9 |
| GPT-6.1 Terra | max | 46.986 | 1.082 | 1101.5 | 66404 | 60 | 34.5 | 1322.6 |
| GPT-6.1 Terra | xhigh | 41.069 | 0.459 | 516.7 | 30217 | 58 | 36.8 | 614.4 |
| GPT-6.1 Terra | high | 37.931 | 0.312 | 348.3 | 20477 | 59 | 37.0 | 398.1 |
| GPT-6.1 Terra | medium (default) | 33.698 | 0.204 | 243.9 | 13722 | 56 | 39.6 | 284.4 |
| GPT-6.1 Terra | low | 25.024 | 0.078 | 93.7 | 5576 | 59 | 41.6 | 111.3 |
| GPT-6.1 Terra | none | 28.209 | 0.269 | 204.0 | 11935 | 59 | 77.1 | 230.9 |
| Kimi K3.1 Pro | max (default) | 43.057 | 4.594 | 2232.1 | 81184 | 36 | 37.3 | 2292.7 |
| Claude Haiku 5.5 | max | 34.051 | 2.281 | 1082.3 | 281371 | 260 | 34.2 | 1091.9 |
| Claude Haiku 5.5 | xhigh | 31.206 | 1.329 | 677.6 | 164089 | 242 | 39.2 | 684.5 |
| Claude Haiku 5.5 | high | 26.263 | 0.836 | 473.0 | 109428 | 231 | 38.9 | 473.8 |
| Claude Haiku 5.5 | medium (default) | 22.105 | 0.463 | 304.6 | 70193 | 230 | 40.4 | 305.4 |
| Claude Haiku 5.5 | low | 17.170 | 0.184 | 174.3 | 39825 | 228 | 40.5 | 176.9 |
| Grok 4.7 | xhigh | 34.006 | 14.886 | 1516.6 | 118745 | 78 | 20.0 | 1226.1 |
| Grok 4.7 | high (default) | 33.307 | 11.312 | 1227.2 | 101207 | 82 | 20.2 | 1067.5 |
| Grok 4.7 | low | 27.813 | 4.276 | 647.2 | 48669 | 75 | 33.8 | 523.5 |
| GPT-6 Luna | max | 24.386 | 0.270 | 622.7 | 89478 | 144 | 79.3 | 634.4 |
| GPT-6 Luna | xhigh | 20.571 | 0.160 | 402.4 | 52704 | 131 | 84.0 | 423.4 |
| GPT-6 Luna | high | 18.771 | 0.106 | 305.7 | 40689 | 133 | 84.9 | 322.0 |
| GPT-6 Luna | medium (default) | 16.277 | 0.052 | 180.0 | 23548 | 131 | 85.3 | 201.7 |
| GPT-6 Luna | low | 8.925 | 0.005 | 28.8 | 3535 | 123 | 84.8 | 30.6 |
| GPT-6 Luna | none | 8.996 | 0.160 | 123.1 | 14349 | 117 | 80.0 | 138.3 |

## Review

**Round 1 (Dec 21).** Two reviewers read a staged copy of the change with the sources above; neither saw the other's answer.

- **Codex** (`gpt-6.2-sol` at `high`, live web, 70 reads, 6 minutes), on the whole change: 19 findings, 10 high and 9 medium. All were confirmed against the sources and fixed:

| # | Finding | Fix |
|---|---|---|
| 1 | "Append the user's words to the `tool_result` message" fails with 400 when the reply mixes server and client tool calls | Exception added in `claude.md` |
| 2 | The computer-use step named the toolset but not the loop changes that come with it | New paragraph in `claude.md`, *Vision and computer use*; both 5.6 checklists point to it |
| 3 | The "from older models" shortcuts skipped breaking changes that apply per starting model | Steps added, with links to Anthropic's guides (extended after the Gemini review) |
| 4 | The `schema_enforcement_failed` retry advice ignored message threads, where the failed response can stay | Start a new thread |
| 5 | `parse()` and stream helpers can raise on cut-short JSON before the stop reason is visible | Stated, with `messages.create()` as the way round |
| 6 | The Opus 5.6 to Fable 5.2 step said retention carries over; Legacy ZDR approval doesn't | Separate retention check |
| 7 | Foundry takes the deployment name, not the bare ID | Corrected in two places |
| 8 | The `inline-tools` beta isn't available on Bedrock or Google-managed Google Cloud | Header given per platform |
| 9 | `SKILL.md` said older accounts are exempt from the prefix check on the 5.5 generation; Anthropic's page says "Possible 400 error" | Reworded |
| 10 | The Sonnet 5.6 checklist left out the missing context-editing warning | Added |
| 11 | GPT-6.3 Astra was called off the cost frontier; its `low` row is still on it | Corrected |
| 12 | "Opus 5.6 `low` scores more" than Sonnet 5.6 above `high`; Sonnet `max` is 0.4 higher | Corrected |
| 13 | The office-document comparison said the 5.5 models lead "only at `xhigh` and `max`"; on some rows they lead at `high` too | Stated by model, level and benchmark |
| 14 | Fable 5 was listed as taking per-message effort | Fable 5.1 and 5.2 only |
| 15 | "Every switch away from a 5.6 model loses its reasoning"; Sonnet 5.6 to Opus 5.6 keeps it | Exception added |
| 16 | A paraphrase of Anthropic's reasoning-extraction triggers was in quotation marks | Paraphrased openly, and the replayed history added |
| 17 | Fast-mode price was given as the same on both Google Cloud options | On the Google-managed one, Google sets it |
| 18 | The tool table's preamble cell dropped progress updates | Reworded |
| 19 | This record called `cryptanalysis` new against Opus 5.5, which already returned it | Corrected here and in the checklist |

- **Gemini** (`gemini-4-neon` at `high`, 169 reads, 15 minutes), on the Claude files only: 7 findings, all confirmed; it also compared every pasteable prompt with Anthropic's page and found no difference. One repeated Codex's number 19. The rest: Bedrock takes per-message effort on fewer models than `claude.md` said; Mythos models answer 404, not 400, when retention is missing; the Sonnet 5 entry still ended "Prefer Sonnet 5.5 for new work"; two lines in `claude-fable.md` still said the prefix check skips older accounts; and both 5.6 checklists left out steps from Anthropic's guides (endpoint and deployment, account-bound thinking blocks, timeouts while the model thinks, the line that introduces a system message after tool results, encrypted advice, image limits, tool versions). All fixed.

**Fix rounds (Codex, `gpt-6.2-sol` at `medium`, each on the changes since the round before).**

- **First:** 12 findings, 7 high, all confirmed and fixed. Five were fixes that stopped at the first copy or half the rule: `SKILL.md` still told readers to add user text beside pending server-tool results; the computer-use paragraph said to stop at a failed action but not to answer the remaining ones; the streaming header that fails with the toolset was named only in the Sonnet list; the Google-managed price note left out Fable 5.2; one sentence merged two different `parse()` problems. Four were gaps in the new per-model steps: no path from Haiku 5.5; an advisor rule that let Sonnet advisors through; the text editor's required name; the zero-data-retention rules on Bedrock and AWS GovCloud. The other three: the tool table sent short updates to thinking blocks (Opus 5.6 sends most of them as `text`); "the 5.5 models lead at the top effort levels" is not true of Sonnet at `xhigh` on GDPval-AA (1,745 against 1,751); and this record named the wrong Astra in finding 11. A path from Sonnet models to Opus 5.6 was added in the same pass.
- **Second:** 8 findings, 6 high, all confirmed and fixed. Four were steps that the new shortcuts for other starting models left out (advisors that Sonnet 5 and the Haiku models accept and the 5.6 models reject, the Foundry deployment, the batch limit) and one was a step that doesn't apply to Haiku 5.5. The shortcuts now start from "do the whole list" and add only what differs, and both files say to check the steps against Anthropic's guide. The other three: the tool table named `display:"updates"` without its beta header, `eager_input_streaming` belongs on user-defined tools and not on the toolset, and a six-point gap on GDPval-AA was called level.
- **Third:** 5 findings, 3 high, all confirmed and fixed. Three were again about the path from Sonnet models to Opus 5.6, which had been added during the fixes: it left out older Sonnet models, the progress-update display, and the lower default effort. It is now a short list of surprises that sends the reader to Anthropic's guide for the steps. The other two: the checklists named `display:"updates"` without saying it needs a beta header, and the computer-use paragraph applied the toolset's failure rule to ordinary tool calls.
- **Fourth:** 4 findings, all confirmed and all a matter of wording, corrected in place: only input and output prices double from Sonnet to Opus (cache reads cost the same as on Sonnet 5); computer actions are told apart by `toolset_name` as well as `name`; `display:"summarized"` also shows progress updates; the default-effort drop applies to Sonnet 4.6, 5, and 5.5 only. A last check of those four sentences (Dec 22) found nothing.

## Test

Two tasks, each answered twice by a fresh agent (Claude Sonnet 5.6, high effort) that could use only the skill's files: once with the revised skill, once with the version on `main` (Dec 19). The checks were written before the answers came back and are facts a correct answer has to contain.

| Task | Revised skill | Dec 19 version |
|---|---|---|
| Move a coding agent off Opus 5.5 (status line rewritten in `system`, fast mode, 300K batch output, 4,096-token compaction, a self-written `NOTES.md`, a zero-data-retention agreement, rollback) | 10 of 10 | 3 of 10 |
| Decide whether a Sonnet 5.5 chat (`between_tools`) and a bug-fix worker (Structured Outputs) should move to the new Sonnet, Opus, or GPT-6.2 Sol | 10 of 10 | 4 of 10 |
| Total | 20 of 20 | 7 of 20 |

With the Dec 19 version neither answer knew the 5.6 models. The first said so, told the user to confirm zero data retention, fast mode and batch output before switching, and gave the right fix for the status line, but kept `high` effort. The second kept the worker on Sonnet 5.5 and called GPT-6.2 Sol the likely cost winner. With the revised skill the first put the retention question first, kept fast mode and the 300K batch job on Opus 5.5, and started at `medium`; the second kept the chat on Sonnet 5.5, moved the worker to Sonnet 5.6, and gave GPT-6.2 Sol's lower cost per task beside its higher hallucination rate. The figures the two revised-skill answers quote were checked against the skill's text. Mean tokens per run: 192.8K revised against 184.9K (4% more); mean time 61 s against 74 s.

Limits: one run per task and version; the checks are the author's and lean on facts only the new text holds, so the gap measures whether the new content reaches an answer, not general quality; the runs used the text as it stood after the round 1 fixes, before the fix rounds, and were not repeated.

In separate checks, `claude.md` (61,542 bytes, final text), `model-selection.md`, `claude-opus.md`, `claude-sonnet-haiku.md` and `claude-fable.md` each came back whole from one read; the last four were read before the final fixes and grew by less than 1 KB after.

## Not re-read in this round

- The GPT, Gemini, Kimi, Grok and LangGraph files, apart from their mentions of Claude models.
- GDPx finance and legal boards (last read Nov 7), and Arena rows below rank 15.
- Anthropic's cost playbook measurements: they were taken on earlier models, and the skill says so.
- Whether the text that still rests on Opus 5.5 and Opus 5 guidance holds on Opus 5.6. Anthropic says to keep those prompts and change them only where a behavior shows up.
