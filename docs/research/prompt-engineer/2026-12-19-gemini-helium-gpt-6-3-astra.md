# Gemini Helium, GPT-6.3 Astra, and a full benchmark refresh (2026-12-19)

Record for the update of the `prompt-engineer` skill on 2026-12-19. It was asked for as "research new models that came out" for Gemini and GPT, then "add them". It is built on top of the December refresh of Dec 2 (`2026-12-02-december-refresh.md`), which found no new text model.

## What was checked

| Vendor | Pages read (all fetched 2026-12-19) | Result |
|---|---|---|
| Google | Gemini API changelog (Dec 1 to Dec 18), models index, deprecations, pricing | **Gemini Helium (Dec 18)** succeeds Hydrogen. Also: Argon deprecated and routed to Carbon (Dec 15), Gemini Decision 2 (Dec 15), paid cache writes from Jan 12 2027 (announced Dec 11), durable implicit caching (Dec 4), mid-conversation system instructions (Dec 3) |
| OpenAI | API changelog (Nov 19 to Dec 18), models index, deprecations, pricing | **GPT-6.3 Astra (Dec 11)** replaces GPT-6.2 Astra as the flagship. Also: persistent reasoning (beta), audio input, the `video_read` tool, self-serve fine-tuning shut down (Dec 15) |
| Anthropic | Platform release notes (Nov 30 to Dec 18), models overview | No new model. Async tools on the Messages API (Dec 9) was noted and not added in this round |
| Web search | Seven searches on new releases from the three vendors and others | Confirmed the two releases; nothing else released by these vendors. Grok 4.8 (limited beta) and two Kimi K3.1 Pro variants appeared in single trackers only |

Found and not added: Gemini Titanium (Dec 16, a cyber-defense model for vetted partners, not in the public API; read from a search result only), the Gemini Live, Transcribe, Nano Banana, Lyria and GPT-Live releases (not text models), Anthropic's async tools, GPT-6.3 Astra's healthcare configuration beyond its model ID, OpenAI's Agents API outcome checks (Dec 14).

## Sources

Google:
- G1 Gemini API changelog, `aistudio.google.com/docs/changelog.md`
- G2 What's new in Gemini Helium, `aistudio.google.com/docs/whats-new-gemini-helium.md`
- G3 Gemini Helium model page, `aistudio.google.com/docs/models/gemini-helium.md`, and the models index
- G4 Choosing a model and Latest Gemini models, `aistudio.google.com/docs/choosing-a-model.md`, `/latest-model.md`
- G5 Thinking, long decode, caching, deprecations and pricing pages (same site)
- G6 Mid-conversation system instructions and the Decisions API guide (same site)
- G7 Launch post "Introducing Gemini Helium", `blog.google/innovation-and-ai/models-and-research/gemini-models/introducing-gemini-helium`
- G8 Model card, `deepmind.google/models/model-cards/gemini-helium/`
- V1 Google Cloud developer's guide for Helium, `docs.cloud.google.com/gemini/platform/models/guides/gemini-helium`
- V2 Google Cloud model page for Helium, `docs.cloud.google.com/gemini/platform/models/gemini/helium`

OpenAI:
- O1 API changelog, `developers.openai.com/api/docs/changelog.md`
- O2 Using GPT-6.3, `developers.openai.com/api/docs/guides/latest-model.md`
- O3 GPT-6.3 Astra model page and the models index, `developers.openai.com/api/docs/models/gpt-6.3-astra.md`
- O4 Persistent reasoning guide, `.../guides/persistent-reasoning.md`
- O5 Reasoning guide, `.../guides/reasoning.md`
- O6 Audio understanding and video understanding guides, `.../guides/audio-understanding.md`, `.../guides/tools-video-understanding.md`
- O7 Model selection guide, pricing, deprecations, Fast mode, background mode, prompt caching and keep-the-prefix guides (same site)
- O8 Launch post "Introducing GPT-6.3 Astra", `openai.com/index/introducing-gpt-6-3-astra` (through a rendering extractor)
- O9 System card, `deploymentsafety.openai.com/gpt-6-3-astra`
- O10 Codex model catalog, `codex-rs/models-manager/models.json` in `openai/codex` (the `instructions_template` for `gpt-6.3-astra` against `gpt-6.2-astra`)
- H1 AWS Bedrock model card for GPT-6.3 Astra, `docs.aws.amazon.com/bedrock/latest/userguide/model-card-openai-gpt-6-3-astra.html`

Benchmarks:
- A1 Artificial Analysis free API, pulled 2026-12-19 15:48 IST (812 variants, index version 5.1)
- A2 Artificial Analysis model pages, one per table row, fetched 2026-12-19 15:50 to 16:07 IST
- A3 Artificial Analysis Intelligence Index methodology page and its version history
- B1 BullshitBench `data/v2/latest/leaderboard.csv`, repository at `f0b467f` (268 rows)
- B2 GDPx, `gdpx.semianalysis.com`, read in a browser with all 28 models selected
- B3 Arena Agent leaderboard, `arena.ai/leaderboard/agent`, board dated Dec 18

## The two models: facts used

**Gemini Helium** (G1-G8, V1-V2). `gemini-helium`, GA Dec 18 2026 on the free and paid tiers; "adapted from Gemini 4 Hydrogen" (G8); Google's default ("Start with `gemini-helium`", G4). $1.50 / $7.50, cached input $0.075, implicit caching only. `thinking_level` `minimal`, `low`, `medium`, `high` (default), `xhigh`; `minimal` is "API only; not offered in Google Antigravity" (V1). One 1,048,576-token window; 65,536 output tokens per request, streaming or not. March 2026 cutoff (G8). Video parts default to `"auto"` processing for synchronous requests from supported SDK versions (background requests, REST and older SDKs stay on `"static"`), and PDFs to page images only (G2, V1). Google Cloud: `global` and `us` only, "eu isn't supported"; `medium` "Calibrated slightly higher than gemini-4-hydrogen MEDIUM, so rebenchmark" (V1). Model card: unjustified refusals 6.00 points lower than 3.8 Flash. Launch post: "over 40% fewer output tokens" at the default level for Hydrogen's top score, "cuts unrequested actions by more than half and fabricated claims nearly in half". No Helium prompting guide exists (checked Dec 19).

**GPT-6.3 Astra** (O1-O10, H1). `gpt-6.3-astra`, Dec 11 2026; $8 / $40, cached input $0.40, cache writes $10 (30 min) and $20 (12 h); 1,050,000-token context, 128,000 output; May 18 2026 cutoff; effort `low` to `max`, and "When you omit effort in either API, the model defaults to `medium`" (O5). "GPT-6.3 Astra doesn't support Pro mode or Ultrafast mode" (O2). New: audio input, the `video_read` tool, persistent reasoning (`reasoning.experimental.persistent.deadline: "24h"` with the hosted `clock` tool, O4). System card (O9): "more persistent when it encountered obstacles ... when permission was required, GPT-6.3 Astra was also more likely to proceed without asking"; Respecting Warnings misbehavior 17.4% to 29.3%; the paired work-around test 28.21% to 23.67%; benign biology chat requests answered 70.1% (6.2 Astra 92.0%, GPT-6 Astra 99.3%); multi-turn jailbreak resistance 88.4% (80.9%). The Codex prompt for 6.3 Astra is 18,141 characters against 25,933 for 6.2 Astra, without the frontend-design, coding-style and formatting-rules sections (O10). Bedrock: launch day, text and image input only (H1).

## Benchmarks: what changed since Nov 26

- **Artificial Analysis moved to Intelligence Index v5.1** (A3: "Replaced CritPt v2 (Hard Subset) with FrontierPhysics, keeping its 10% weight"; AutomationBench-AA 1.5; GDP.pdf v1.1). Of the 62 rows now in the table, 52 were also in the Nov 26 table: their scores fell by 0.4 to 5.3 points (median 3.5), and cost per task rose 10-25% on 38 of them, 4.1-5.6× on Claude Haiku 5.5, 1.5-1.9× on Grok 4.7 and between 0.94× and 2.2× on GPT-6 Luna. The API returns the index and the speed as whole numbers; the table takes the index from the model pages.
- **No v5.1 score** for GPT-6.2 Astra, GPT-6 Astra, GPT-6.1 Sol, Gemini 4 Argon, Gemini 3.8 Flash, Gemini 3.5 Flash-Lite, Claude Fable 5.1 and Claude Haiku 4.5, so twelve rows left the table (GPT-6.2 Astra 5, Argon 2, 3.8 Flash 3, Flash-Lite 1, Haiku 4.5 1) and ten came in (GPT-6.3 Astra 5, Helium 5): 64 rows became 62.
- **New rows.** GPT-6.3 Astra: `max` 61.5, $8.06, 977 s, 64% hallucination; `xhigh` 58.9, $3.37, 436 s; `high` 57.6, $2.39, 306 s; `medium` 53.7, $1.20, 183 s; `low` 38.6, $0.41, 76 s. Helium: `xhigh` 54.8, $3.80, 649 s, 18%; `high` 49.8, $2.28, 383 s, 16%; `medium` 39.9, $0.91, 173 s; `low` 25.1, $0.21, 62 s; `minimal` 20.9, $0.15, 45 s, 59%.
- **Frontiers, computed by script over the 62 rows.** Cost: Luna `low` and `medium`, Terra `low`, `medium`, `high` and `xhigh`, 6.2 Sol at every level, 6.3 Astra `low`, `high`, `xhigh` and `max`, Neon `xhigh`, Fable 5.2 `max`. Time: Luna `low`, Helium `minimal`, `low` and `medium`, 6.3 Astra at every level, Fable 5.2 `max`.
- **Arena Agent leaderboard (B3), Dec 18:** GPT-6.3 Astra `max` second (1,396) behind Fable 5.2 (1,448); Helium `xhigh` ninth (1,285).
- **GDPx (B2), Dec 19:** 28 models. GPT-6.3 Astra first at 29.3% ($118 per task); with safety-classifier domains excluded 34.9%; on the software-engineering domain 28.9% against Fable 5.2's 24.4%. Helium is not on the board.
- **BullshitBench (B1):** GPT-6.3 Astra 32% clear pushback at `low` and 52% at `max` (red 27% and 7%). No Helium row.

## What changed in the skill

| File | Change |
|---|---|
| `references/gemini.md` | Model list rewritten around Carbon, Neon and Helium; Helium bullet; Hydrogen marked superseded; Argon marked deprecated and its long description moved out; thinking table, per-hop caps, first-token waits; Decision 2; mid-conversation system instructions; paid cache writes from Jan 12 2027 and the Gemini API's durable caching; Helium's video and PDF defaults; model-choice paragraph |
| `references/gemini-4.md` | New *Prompting Gemini Helium* and *Migration to Gemini Helium*; Argon's facts moved in from `gemini.md`; Hydrogen and Argon sections marked; every Artificial Analysis figure re-read |
| `references/gpt.md` | Model list for GPT-6.3 Astra; new *GPT-6.3 Astra: what's new in the API*; effort table; Pro mode and Ultrafast exceptions; fine-tuning shutdown. *Prompting GPT-6.2* and the migration section moved out |
| `references/gpt-6.md` | Now the per-model file for every GPT-6 model: new *Prompting GPT-6.3 Astra* and *Migration to GPT-6.3 Astra*; *Prompting GPT-6.2* and *Migration to GPT-6.2 and GPT-6* moved in from `gpt.md` |
| `references/model-selection.md` | Table rebuilt (62 rows, index v5.1); frontiers, per-model entries, Arena, GDPx, BullshitBench, decision rules and methodology rewritten |
| `references/model-selection-refresh.md` | Variant count, index version, and a note on whole-number API values and null scores after a version change |
| `SKILL.md` | 28 in-place edits (routing to `gpt-6.md` and `gemini-4.md`, effort, sampling, caching and initiative cells); still 495 lines |
| `README.md`, `grok.md`, `kimi.md`, `claude-sonnet-haiku.md`, `gpt-hosts.md` | The file table; figures quoted from Artificial Analysis; GPT-6.3 Astra on Bedrock |

**Why the GPT files were rearranged.** `gpt.md` was 63.0 KB, over what one read returns, before anything was added. Per-model prompting and the migration checklists now live in `gpt-6.md` for every GPT-6 model, the way `gemini-4.md` and the Claude per-model files work, and `gpt.md` keeps the model list and the shared API rules. `gpt.md` is 55.7 KB and `gpt-6.md` 31.9 KB. Step 0b now sends every GPT-6 task to both.

**Why Argon's description moved.** `gemini.md` reached 60.6 KB with Helium. Argon is deprecated, so its long entry moved to `gemini-4.md` and a short notice stayed. `gemini.md` is 61.0 KB and `gemini-4.md` 33.0 KB after the review fixes (Hydrogen's launch claims moved to `gemini-4.md` as well).

## Data

Artificial Analysis, pulled 2026-12-19 (index v5.1). The last two columns are the Nov 26 pull (v5.0.2) for the rows that were in it.

| Model | Effort | Intel | Cost / task | Time / task | tok/s | Halluc. | Nov 26 intel | Nov 26 cost |
|---|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| Claude Fable 5.2 | max | 61.6 | $32.63 | 3074 s | 108 | 59% | 64.8 | $26.54 |
| Claude Fable 5.2 | xhigh | 59.0 | $18.26 | 1817 s | 109 | 60% | 62.2 | $14.83 |
| Claude Fable 5.2 | high (default) | 58.1 | $11.00 | 1116 s | 109 | 58% | 61.9 | $9.08 |
| Claude Fable 5.2 | medium | 53.5 | $4.61 | 502 s | 108 | 58% | 56.3 | $3.80 |
| Claude Fable 5.2 | low | 50.6 | $3.74 | 419 s | 109 | 56% | 53.9 | $3.10 |
| GPT-6.3 Astra | max | 61.5 | $8.06 | 977 s | 54 | 64% | - | - |
| GPT-6.3 Astra | xhigh | 58.9 | $3.37 | 436 s | 54 | 58% | - | - |
| GPT-6.3 Astra | high | 57.6 | $2.39 | 306 s | 55 | 53% | - | - |
| GPT-6.3 Astra | medium (default) | 53.7 | $1.20 | 183 s | 54 | 50% | - | - |
| GPT-6.3 Astra | low | 38.6 | $0.41 | 76 s | 51 | 51% | - | - |
| Gemini 4 Neon | xhigh | 59.1 | $7.52 | 1255 s | 125 | 14% | 61.5 | $6.44 |
| Gemini 4 Neon | high (default) | 56.8 | $4.39 | 849 s | 121 | 14% | 59.8 | $3.74 |
| Gemini 4 Neon | medium | 50.5 | $2.18 | 467 s | 122 | 16% | 54.9 | $1.90 |
| Gemini 4 Neon | low | 38.8 | $1.02 | 209 s | 122 | 19% | 44.1 | $0.88 |
| Gemini 4 Carbon | high | 55.1 | $8.80 | 1550 s | 85 | 11% | 60.1 | $7.76 |
| Gemini 4 Carbon | medium (default) | 53.4 | $7.53 | 1341 s | 86 | 4% | 58.4 | $6.59 |
| Gemini 4 Carbon | low | 50.2 | $8.01 | 1234 s | 74 | 20% | 54.2 | $7.19 |
| Claude Opus 5.5 | max | 55.1 | $12.22 | 1728 s | 116 | 50% | 59.1 | $10.04 |
| Claude Opus 5.5 | xhigh | 53.6 | $7.40 | 1128 s | 110 | 65% | 57.5 | $6.05 |
| Claude Opus 5.5 | high | 47.6 | $4.17 | 675 s | 108 | 64% | 51.8 | $3.46 |
| Claude Opus 5.5 | medium (default) | 44.7 | $2.91 | 494 s | 108 | 67% | 48.3 | $2.45 |
| Claude Opus 5.5 | low | 31.8 | $1.16 | 219 s | 108 | 66% | 34.8 | $0.98 |
| Gemini Helium | xhigh | 54.8 | $3.80 | 649 s | 248 | 18% | - | - |
| Gemini Helium | high (default) | 49.8 | $2.28 | 383 s | 247 | 16% | - | - |
| Gemini Helium | medium | 39.9 | $0.91 | 173 s | 248 | 20% | - | - |
| Gemini Helium | low | 25.1 | $0.21 | 62 s | 215 | 30% | - | - |
| Gemini Helium | minimal | 20.9 | $0.15 | 45 s | 231 | 59% | - | - |
| GPT-6.2 Sol | max | 53.8 | $1.14 | 718 s | 64 | 55% | 57.3 | $1.01 |
| GPT-6.2 Sol | xhigh | 51.8 | $0.73 | 446 s | 63 | 56% | 55.6 | $0.65 |
| GPT-6.2 Sol | high | 51.1 | $0.65 | 380 s | 63 | 60% | 54.8 | $0.56 |
| GPT-6.2 Sol | medium | 47.9 | $0.47 | 272 s | 62 | 61% | 52.4 | $0.41 |
| GPT-6.2 Sol | low | 35.9 | $0.22 | 141 s | 58 | 66% | 40.6 | $0.18 |
| Claude Sonnet 5.5 | max | 52.0 | $12.25 | 2333 s | 149 | 43% | 54.7 | $10.02 |
| Claude Sonnet 5.5 | xhigh | 46.4 | $4.96 | 1088 s | 139 | 62% | 49.9 | $4.09 |
| Claude Sonnet 5.5 | high (default) | 37.7 | $1.98 | 508 s | 143 | 64% | 41.5 | $1.64 |
| Claude Sonnet 5.5 | medium | 27.9 | $0.94 | 280 s | 138 | 50% | 30.9 | $0.78 |
| Claude Sonnet 5.5 | low | 23.1 | $0.63 | 204 s | 132 | 48% | 25.6 | $0.51 |
| Gemini 4 Hydrogen | xhigh | 49.9 | $3.61 | 863 s | 196 | 8% | 54.1 | $3.16 |
| Gemini 4 Hydrogen | high (default) | 46.8 | $2.17 | 545 s | 177 | 9% | 51.0 | $1.87 |
| Gemini 4 Hydrogen | medium | 36.0 | $0.90 | 250 s | 178 | 12% | 41.1 | $0.80 |
| Gemini 4 Hydrogen | low | 22.0 | $0.41 | 91 s | 175 | 19% | 26.9 | $0.37 |
| GPT-6.1 Terra | max | 47.0 | $1.08 | 1323 s | 51 | 35% | 51.4 | $0.96 |
| GPT-6.1 Terra | xhigh | 41.1 | $0.46 | 614 s | 50 | 37% | 45.3 | $0.40 |
| GPT-6.1 Terra | high | 37.9 | $0.31 | 398 s | 52 | 37% | 42.5 | $0.26 |
| GPT-6.1 Terra | medium (default) | 33.7 | $0.20 | 284 s | 49 | 40% | 38.1 | $0.17 |
| GPT-6.1 Terra | low | 25.0 | $0.078 | 111 s | 50 | 42% | 29.4 | $0.071 |
| GPT-6.1 Terra | none | 28.2 | $0.27 | 231 s | 52 | 77% | 30.5 | $0.23 |
| Kimi K3.1 Pro | max (default) | 43.1 | $4.59 | 2293 s | 35 | 37% | 46.6 | $3.68 |
| Claude Haiku 5.5 | max | 34.1 | $2.28 | 1092 s | 257 | 34% | 36.5 | $0.41 |
| Claude Haiku 5.5 | xhigh | 31.2 | $1.33 | 685 s | 239 | 39% | 34.6 | $0.25 |
| Claude Haiku 5.5 | high | 26.3 | $0.84 | 474 s | 231 | 39% | 30.0 | $0.16 |
| Claude Haiku 5.5 | medium (default) | 22.1 | $0.46 | 305 s | 229 | 40% | 24.6 | $0.092 |
| Claude Haiku 5.5 | low | 17.2 | $0.18 | 177 s | 224 | 40% | 18.6 | $0.044 |
| Grok 4.7 | xhigh | 34.0 | $14.89 | 1226 s | 94 | 20% | 35.4 | $7.77 |
| Grok 4.7 | high (default) | 33.3 | $11.31 | 1067 s | 92 | 20% | 35.2 | $6.18 |
| Grok 4.7 | low | 27.8 | $4.28 | 523 s | 90 | 34% | 31.1 | $2.92 |
| GPT-6 Luna | max | 24.4 | $0.27 | 634 s | 141 | 79% | 27.9 | $0.15 |
| GPT-6 Luna | xhigh | 20.6 | $0.16 | 423 s | 124 | 84% | 23.5 | $0.10 |
| GPT-6 Luna | high | 18.8 | $0.11 | 322 s | 126 | 85% | 21.5 | $0.073 |
| GPT-6 Luna | medium (default) | 16.3 | $0.052 | 202 s | 118 | 85% | 18.5 | $0.042 |
| GPT-6 Luna | low | 8.9 | $0.005 | 31 s | 116 | 85% | 9.7 | $0.005 |
| GPT-6 Luna | none | 9.0 | $0.16 | 138 s | 104 | 80% | 9.4 | $0.071 |

## Review

**Round 1 (Dec 19).** Two reviewers read a staged copy of the change with the sources above; neither saw the other's answer.

- **Gemini** (`gemini-4-neon` at `medium`, 29 reads, 5 minutes), scoped to `gemini.md`, `gemini-4.md` and the Gemini cells of `SKILL.md`: 10 findings, all confirmed against Google's pages and fixed. Seven were text that still sent a reader to Hydrogen or Argon (the Carbon and Neon sections, the Hydrogen and Argon migration checklists, the 3.8 Flash and 2.5 Pro upgrade notes, the Antigravity override list, the cutoff list, a "(below)" left behind by the move). Three were about Helium itself: `top_k` "is not supported in the Interactions API and returns a `400` error regardless of value"; the `auto` video default applies only from supported SDK versions; and `SKILL.md` had listed Helium at `minimal` among settings that turn reasoning off.
- **Codex** (`gpt-6.2-sol` at `high`, live web, 97 reads, 8 minutes), on the whole change: 24 findings, 5 high. 22 were confirmed and fixed; two (the same point in the skill and in this record) were refuted:

| # | Finding | Verdict and fix |
|---|---|---|
| 1 | The persistent-reasoning recovery note recorded the `call_id` but not the result | Confirmed. The note now saves the result and checks the external system before a retry |
| 2 | `gpt.md` said deleting whole history items keeps GPT-6.2's reasoning; OpenAI lists "deleting a user or assistant message" as a prefix change (text older than this round, and the open item of the Dec 2 record) | Confirmed. Sentence replaced |
| 3 | Helium's `auto` video default was stated without the SDK condition | Confirmed (also found by Gemini). Qualified in three places |
| 4 | The Carbon migration checklist still offered `gemini-4-argon` as a model ID | Confirmed (also found by Gemini). Carbon only |
| 5 | Video coverage was read from `video_read_call`; the result is in `video_read_call_output` | Confirmed. Both named |
| 6, 7 | Four table times "round down" (436.5 printed as 436) | Refuted. The data file handed to the reviewer had one decimal; the values are 436.473, 173.486, 1067.469 and 523.452. The file now has three decimals |
| 8 | The sampling summary hid `top_k`'s 400 on the Interactions API | Confirmed (also found by Gemini). Added in `SKILL.md` and `gemini.md` |
| 9 | `store=false` was given as the setting for sensitive data; it does not turn off implicit or durable caching | Confirmed. Qualified in `gemini.md` and `model-selection.md` |
| 10 | The cache-read list in `gpt.md` left out GPT-6.3 Astra | Confirmed. Added |
| 11 | README rows described the old layout | Confirmed. Three rows rewritten |
| 12 | "(below)" in Argon's moved description | Confirmed (also found by Gemini). Points to `gemini.md` |
| 13 | The Hydrogen checklist still read as Google's first pick for Flash migrations | Confirmed (also found by Gemini). Marked, with a pointer to the Helium checklist |
| 14 | The time-frontier headline gave one cutoff that its own list contradicted | Confirmed. Headline rewritten |
| 15 | "Costs more than GPT-6.2 Sol at the same score" does not hold for Helium `xhigh`, which Sol does not reach | Confirmed. Both sentences now name the levels (corrected again in the fix round) |
| 16 | GPT-6.2 Sol was called the weakest GPT-6 model on false premises; GPT-6.3 Astra is lower at `low` | Confirmed. Stated per effort level |
| 17 | The Jan 12 cache-write note left out that it is the Gemini API and that Batch is exempt | Confirmed. Both added |
| 18 | The mid-conversation recipe left out replaying the original `tools` list | Confirmed. Added, with the two 400 cases |
| 19 | The expired-deadline recipe left out the item order | Confirmed. "Tool result followed by a `configuration_update`", and when `reasoning_deadline_exceeded` applies |
| 20 | Misalignment-monitoring coverage left out GPT-6.3 Astra | Confirmed against the system card. Added in two places |
| 21 | Decision 2 changes `score` confidence and can shift with sibling questions | Confirmed. Added |
| 22 | Grok 4.7's 20% hallucination rate sat next to its `low` setting, which reads 34% | Confirmed. Both figures given |
| 23 | "OpenAI's default pick" dropped the model-selection guide's "For most API workflows, start with GPT-6.2 Sol" | Confirmed. Restored |
| 24 | Flash-Lite's 324 tok/s had no row in the data file | Confirmed as unsupported by the staged data. The figure is from the same API pull; it is now dated in the text and recorded in the notes file |

**Fix round.** Codex (`gpt-6.2-sol` at `medium`) read the fixes as diffs against the round 1 text (31 reads, 2 minutes) and found four more defects, all confirmed and fixed: the reworded Helium-against-Sol comparison was wrong at the low end (Helium `low` and `minimal` cost less than any Sol level); the shared orchestration recipe in *Prompting Gemini 4 Argon* and two "under Carbon, Neon or Argon" phrases still named Argon; two more summaries still called `top_k` ignored; and the model bullet's video default lacked "synchronous requests". A second pass on those four fixes (14 reads, 1 minute) returned "sound with reservations" with one medium finding: the cross-provider sampling line in `SKILL.md` now mentioned `top_k` but still said Gemini ignores values that are out of range, which return 400. That sentence was reworded and a third, one-sentence check returned "sound" with no findings.

Not reviewed by a second model: the wording of this fix-round paragraph and of the Test section's last edits, written after the last pass.

## Test

Two tasks, each answered twice by a fresh agent (Claude Sonnet 5.5, high effort) that could use only the skill's files: once with the revised skill, once with the version it was built on (the Dec 2 refresh). The checks were written before the answers came back and are facts a correct answer has to contain.

| Task | Revised skill | Dec 2 version |
|---|---|---|
| Move a long-running coding agent off `gpt-6.2-astra` (Pro mode, Ultrafast, omitted effort, legacy style blocks, an agent that kept going after warnings, multi-hour tickets, screen recordings) | 10 of 10 | 1 of 10 |
| Decide whether a document-intake pipeline on Vertex `eu` should move its Hydrogen worker and Argon reviewer | 9 of 9 | 1 of 9 |
| Total | 19 of 19 | 2 of 19 |

With the Dec 2 version the first answer said it had no data on a successor to GPT-6.2 Astra, and the second could not name the new Google model and treated Argon as still served. With the revised skill the first answer moved to `gpt-6.3-astra`, removed Pro mode and Ultrafast, pinned effort, used persistent reasoning for the long tickets and put stop conditions first; the second said Helium is not served in `eu`, that Argon's requests already run on Carbon, and that Helium's PDF default drops the extracted text layer. Mean tokens per run: 201.3K revised against 185.7K (8% more); mean time 134 s against 110 s.

Every reference file came back whole in one read in these runs, and in a separate check of `gpt.md`, `gpt-6.md`, `gemini.md`, `gemini-4.md`, `model-selection.md` and `claude.md`.

Limits: one run per task and version; the checks are the author's and lean on facts only the new text holds, so the gap measures whether the new content reaches an answer, not general quality; the runs used the text as it stood before the review fixes and were not repeated.

## Not re-read in this round

- The Claude, Kimi, Grok and LangGraph files, apart from figures quoted from Artificial Analysis; the Dec 2 refresh covered them.
- Microsoft's Foundry post for GPT-6.3 Astra (the page timed out; the skill marks the Foundry date as unverified) and OpenAI's ZDR and data-residency terms for it beyond the Fast mode guide.
- Whether the managed Antigravity agent will move its default to Helium (its page still names Hydrogen).
- Artificial Analysis sub-benchmark scores (the file no longer repeats the Nov 7 figures), GDPx finance and legal results, and Arena rows below rank 15.
- Google's Safety and Security Report for Helium, and the Vertex caching overview (the Jan 12 2027 sentence there was last read on Nov 17).
- Anthropic's async tools guide: read, not added; it belongs in a Claude round.
