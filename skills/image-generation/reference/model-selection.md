# Model selection — full decision tree

Read this when the 30-second rule in SKILL.md doesn't settle it. Leaderboards as of early December 2026 (Artificial Analysis and arena.ai); costs measured 2026-12-08 at 1024×1024 unless noted.

## The 30-second decision

```
Exploring directions / testing a prompt?        → 2.5 Flare medium (--draft); promote the pick with a Sunburst max edit
Close-up face where skin texture is the point?  → Sunburst max; if skin reads over-sharpened, compare Gemini Pro 4K
Wider or taller than 3:1 (banners 1:4…8:1)?     → gemini-nano-banana-3
Needs real-world visual grounding (image search)? → gemini-nano-banana-3 with --search
Cut out / split into layers / upscale an image   → gemini-nano-banana-3 (--background transparent, layers prompt, --task upscale)
Full-detail final, but it has to be fast         → 2.6 Flare max (~30 s, same price as Sunburst max)
Everything else                                  → 2.6 Sunburst max (the script default)
Transparent PNG                                  → native on Sunburst/Flare (--background transparent)
Editable SVG logo                                → 2.6 with --output-format svg; a full brand system → brand-assets skill
Short looping animation                          → 2.6 with --output-format gif (2-16 frames)
```

## Why 2.6 Sunburst is the default

| Board | 2.6 Sunburst | 2.6 Flare | 2.5 Sunburst | 2.5 Flare | gpt-image-2 |
|---|---|---|---|---|---|
| AA text-to-image, all at `max` (Elo ±95% CI) | **1266 ±14** (#1) | 1228 ±12 (#2) | 1227 ±10 (#3) | 1212 ±10 (#5) | 1197 `high` (#6) |
| AA image editing, all at `max` | 1211 ±13 (#2) | 1207 ±12 (#3) | 1205 ±11 (#4) | 1188 ±10 (#5) | — |
| Arena text-to-image (Nov 29) | 1414 `medium` (#2) | 1377 `medium` (#6) | **1430** (#1) | 1397 (#3) | 1382 `medium` (#4) |
| Arena image edit (Nov 29) | 1480 `medium` (#3) | 1458 `medium` (#6) | **1519** (#1) | 1484 (#2) | 1461 `medium` (#5) |

How to read it: Artificial Analysis compares every OpenAI model at `max`, the setting this skill ships at, and there 2.6 Sunburst leads text-to-image with no interval overlap. Arena only tests 2.6 at `medium`, where the low rungs changed most, so it says little about `max`. On AA editing, Microsoft's MAI-Image-2.7 is #1 at 1218 ±13, overlapping the 2.6 and 2.5 Sunbursts (it isn't wired into these scripts). Best Gemini on these boards: Nano Banana 2.1 (`--model nb21`; Nano Banana 3, released 2026-12-08, wasn't ranked yet), 1172 ±11 (#10) on AA text-to-image and #10 on Arena edit; the wired-in Nano Banana 2 scores 1145 and Pro 1116. Arena no longer shows separate text-rendering and portrait boards.

At `max` every Sunburst and Flare costs the same (7,024 tokens ≈ $0.21 at 1024²), so the choice between them is quality against time: 2.6 Sunburst ~87 s, 2.6 Flare ~30 s, 2.5 Sunburst ~110 s in the same batch.

## Comparison matrix

| | Sunburst | Flare | Gemini Pro | Nano Banana 3 | Gemini Lite |
|---|---|---|---|---|---|
| Model ID | `gpt-image-2.6-sunburst` | `gpt-image-2.6-flare` (fast finals), `gpt-image-2.5-flare` (drafts) | `gemini-3-pro-image` | `gemini-nano-banana-3` | `gemini-3.1-flash-lite-image` |
| Role here | finals, edits | fast finals (2.6 `max`), drafts (2.5 `medium`) | skin-critical portraits, many refs | extreme ratios, search grounding, cutouts, layers, upscaling | cheapest Gemini drafts |
| Typical latency | ~30 s (`high`) – ~90 s (`max`) | ~30 s (2.6 `max`), ~12 s (2.5 `medium`) | ~10-30 s | ~8 s (`minimal`) – ~15 s (default) | ~4 s |
| Max size | 3840×2160 (≤ 3:1) | same | 4K, 10 standard ratios | 8K, ratios to 1:8 / 8:1 | 1K only |
| Transparent | ✅ native | ✅ native | ❌ (rembg) | ✅ native, plus cutouts from photos | ❌ (rembg) |
| References | ≤ 16 | ≤ 16 | ≤ 14 (5 high-fidelity; 6 objects / 5 characters / 3 style) | ≤ 14 (10 objects / 4 characters) | objects only; weak at multi-ref |
| Hebrew text | ✅ verified | ✅ verified | not on Google's language list | not on list (passed one test) | not on list |
| Prompt style | labeled sections, exclusions OK | same prompts as Sunburst | narrative, no negatives | narrative, no negatives | narrative |
| Cost | `max` ≈ $0.17-0.21 | 2.6 `max` ≈ $0.21 · 2.5 `medium` ≈ $0.013 | $0.134 / $0.24 (4K) | ≈ $0.04-0.05 (1K incl. thinking) · $0.34 (8K) | $0.034 |

## Decision by asset type

### Brand logo / mark / wordmark
Explore 4-6 directions on Flare `--draft` at 1024×1024. Promote the pick with a Sunburst `max` edit. Transparent: `--background transparent`. Need a scalable file? `--output-format svg` on 2.6 returns an SVG (one per call). Monochrome line art can also be keyed with ImageMagick for mathematically clean alpha. Hebrew wordmarks: Sunburst/Flare, never Gemini.

### Icon set (multiple icons sharing a style)
One grid call keeps the style locked: Sunburst `max`, 6-8 icons per grid (≤ 12), explicit grid spec ("strict 3×2 grid, each icon inside the central 70% of its cell"). Transparent natively. For a new icon in an existing set, edit with the set as references. App Store icons can't be transparent — ship a flattened iOS copy.

### Mobile UI / web dashboard
Sunburst `max` — UI is text-dense and text rendering is where it leads most. Describe the UI as shipped, not as a sketch. Portrait 1024×1536 for phones; 1536×1024 or 2048×1152 for dashboards.

### Marketing hero / banner
Sunburst `max` at the target aspect (≤ 3:1). Wider than 3:1 → gemini-nano-banana-3, which goes to 8:1. If a headline is in the image, keep it short and quoted.

### Product photography
Sunburst `max`. Catalog cutouts: native transparent background. Cutting products out of existing photos: Nano Banana 3 (`--ref photo.png --background transparent`, prompt naming the product). Multi-angle consistency: pass the first approved shot as a reference to the next.

### Portraits / lifestyle with people
Sunburst `max` first. Reviewers still call close-up 2.5 skin over-sharpened or "fractal" on zoom; when skin texture is the point, generate the same brief on Gemini Pro 4K and let the human pick.

### Infographic / diagram / slide
Sunburst `max`. Specify the grid, hierarchy and every label in quotes. Keep labels short; dense small text is still the weak spot. For data that must be exact, generate the frame and set the numbers in a real design tool.

### Illustration / stylized work
Sunburst `max`; some testers preferred gpt-image-2 for style transfer, so if a stylization brief disappoints, A/B against `--model gpt-image-2 --quality high`.

## Specialists outside these scripts

Worth knowing, not wired in:
- **Native SVG:** Recraft V4.1 Vector (`recraftv4_1_vector`, ~$0.08; Pro Vector ~$0.30) draws vector paths directly; 2.6's SVG is written by a text model from a rendered image. Recraft's text layout supports Latin/Greek/Cyrillic only, so not for Hebrew.
- **MAI-Image-2.7** (Microsoft Foundry, ~$0.035 per 1024² on AA): #1 on AA image editing, #4 on AA text-to-image, at a sixth of the `max` price. Worth an A/B for editing-heavy work.
- **Cheap high-volume API models:** MAI-Image-2.6 (~$0.039), Grok Imagine Image 2.0 ($0.04-0.08), Meta Muse Image (~$0.01, under 2K). Midjourney still has no official API.

## Tiebreakers

1. Text in the image, any language → Sunburst.
2. Will be edited further → Sunburst; use `--markup` to point at the region.
3. Speed matters and it won't ship as-is → 2.5 Flare `--draft`. Speed matters and it will ship → 2.6 Flare `max`.
4. Shape the 3:1 cap can't hold → Nano Banana 3.
5. Working on an existing image (cut out, split into layers, upscale, change only a masked area) → Nano Banana 3.
6. Still unsure → generate on Sunburst and Flare at the same prompt and let the human pick.
