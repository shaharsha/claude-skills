# December refresh (2026-12-02)

Record for the update of the `prompt-engineer` skill on 2026-12-02. It was a scheduled check of Anthropic, OpenAI, Google, Moonshot, xAI and LangChain for changes since each provider file was last read (Kimi Nov 10, LangGraph Nov 13, Claude and GPT Nov 18, Grok about Nov 18, Gemini Nov 26).

**No vendor shipped a new text model in that window.** The changes are passed dates, retired IDs, moved docs, host details and a few request rules.

## What was checked

| Area | Pages read (all fetched 2026-12-02) | Result |
|---|---|---|
| Anthropic | Models overview, deprecations, API release notes, best-practices page, Fable 5.2 guide, effort, refusals, task budgets, mid-conversation system messages | No new model. Sonnet 4.5 retired Nov 30; Opus 4.5 deprecated Nov 23 (retires Jan 22 2027); Haiku 4.5 has no deprecation notice; Opus 4.8 fast mode removed Nov 30; Enterprise Frontier Safeguards ZDR in beta since Nov 23; the Fable 5.2 guide's code-ownership sentence and figures changed; a new payments and financial-records block |
| OpenAI | Deprecations, changelog (newest entry Nov 24), models, pricing, Evals and Promptfoo guides, Google Cloud guide, Microsoft Foundry reasoning page | No new text model. Hosted Evals, Datasets, `v1/prompts` and Agent Builder shut down Nov 30; a Dec 11 2026 shutdown batch (`gpt-5*`, `o3*`); `gpt-5.3-codex` and `gpt-5.1` now map to `gpt-6.2-sol`; Flex is being wound down |
| Google | Gemini API changelog, pricing, models, deprecations, Vertex guides and thought-signatures page | No new Gemini 4 model, no Neon prompting guide. Argon and Carbon at $4 / $20 since Dec 1; 2.5 Pro and Flash routing live since Dec 1; `prefix_mismatch_behavior` is gone from Google's docs; 3.8 and 3.6 Flash prices double Jan 1 2027 |
| Moonshot | Model list, pricing, guides, Kimi Code pages, Hugging Face repo, vLLM recipe, Bedrock card, Foundry, Fireworks, Together, Databricks, OpenRouter | API contract unchanged. K3.1 Pro weights are public (repo created Nov 2); self-hosting needs vLLM 0.35 (nightly) and a sampling override; Foundry has two separate entries; K2 retirement still has no exact date |
| xAI | Release notes (newest entry Nov 19), reasoning, structured outputs, function calling, regions, caching, moderation pages, SDK README, Bedrock, Foundry, Vertex, OCI | No Grok 4.8 or 5, no new prompting guide. Docs moved to docs.grok.com; `grok-build-0.1` ended Nov 19; TypeScript SDK is now `@grok/sdk`; xAI's own pages disagree on whether `stop` errors on the Responses API |
| LangChain | PyPI and npm, GitHub releases and source, docs | `langgraph` 1.2.25, `langchain` 1.5.2, `langchain-core` 1.8.5, `deepagents` 0.7.44. No Deep Agents 0.8 or 1.0. `per_call` HITL is still opt-in; `read_file` default is 1,000 lines; `langgraph-supervisor` is archived; built-in harness profiles unchanged (none for Claude 5.x, GPT-6 or Gemini 4) |
| Artificial Analysis | Free API, 772 variants | No new model from the five families since Neon; prices and cost per task unchanged on the rows sampled, so the Nov 26 table stands. The free endpoint returned the index as whole numbers on this date |

## How it was done

1. Six research agents, one per area, read the skill's files and then the live pages, and wrote notes with a source and date for each fact.
2. Six editing agents applied the notes to the provider files and re-fetched the high-impact claims at the source. Each listed the changes `SKILL.md` and `model-selection.md` needed; those were applied by hand.
3. Regression evals: four cases, the edited skill against the Nov 26 snapshot, no web access.
4. A Codex consistency review (GPT-6.2 Sol, high effort), then fix-delta rounds on the fixes.

## Left out on purpose

- Rumored or unreleased models: Fable 5.5, Grok 4.8, Gemini 4 "Helium", Kimi K4, GPT-6.2 Cyber on Bedrock.
- Single-source claims: GPT-5.6 retiring Dec 23, Anthropic's next model slipping to January 2027.
- News that changes nothing for a prompt or agent author (billing mechanics, rate-limit tiers, vendor launch posts without measurements).

## Could not be confirmed (worded as open in the skill)

- Whether Microsoft Foundry rejects sampling parameters on GPT-6: Microsoft's reasoning page contradicts itself.
- Whether xAI's Responses API ignores or rejects `stop`: two xAI pages disagree.
- Whether Vertex still returns 400 on an edited Gemini 4 history: the docs now say mismatched thoughts are dropped; not tested against the server.
- Kimi Code's default effort for K3.1 Pro: its pages say both `high` and `max`.
- Vertex's 3.8 Flash promotional credit and the "non-global endpoints cost 10% more" line.
- The Azure-sold Kimi K3.1 Pro price on Foundry (community source only).
- Not re-checked this round: the Live Search 410 on xAI, Bedrock Converse rejecting `temperature`, the AWS Bedrock ZDR offer for Fable 5.2.

## Evals

Four regression cases (Kimi agent, Grok research assistant, Gemini router, Deep Agents review), graded against 31 assertions. The Kimi and Grok cases ran once per configuration, the Gemini and Deep Agents cases three times.

| Case | Edited skill | Nov 26 snapshot |
|---|---|---|
| Kimi agent | 8/8 | 8/8 |
| Grok research assistant | 8/8 | 8/8 |
| Gemini router (3 runs) | 21/24 | 22/24 |
| Deep Agents review (3 runs) | 19/21 | 20/21 |

The two versions score the same within run-to-run variation. These cases were written in October and both versions sit near their ceiling, so they show the refresh broke nothing; they do not measure the December facts. One assertion added for this round (Argon and Carbon cost $4 / $20 now) failed in 5 of 6 Gemini runs on both sides because every answer recommended Neon and never priced Argon or Carbon: the assertion is badly posed, not a skill defect. The first Deep Agents run on the edited skill did not recommend per-call approval; LangChain's direct quote ("Use per-call mode for new agents") had been paraphrased away and was restored, and both later runs recommended it.

## Codex review

Round 1 reported 23 consistency findings. Most were in text older than this change. 21 were confirmed and fixed, one was scoped (deferred remote MCP in Gemini tool retrieval), and one is left open: `gpt.md` says deleting whole history items keeps GPT-6.2's reasoning, while `langgraph.md` quotes OpenAI as naming truncation of old turns among the edits that drop it. That needs a read of OpenAI's page, not a wording change.

The first fix-delta round found 7 follow-ups in the fixes (among them: the signal table still matched `from openai` before a `gemini-*` model ID, so the Gemini row now sits above the GPT row). All 7 were fixed. A second fix-delta round returned "sound with reservations" with one medium finding (the `drop_block` exception in `SKILL.md` needed "adaptive thinking only"); that four-word fix was applied and not reviewed again.
