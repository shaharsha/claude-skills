# Google Gemini image models — operational reference

Read this file before writing any prompt for a Gemini image model (`gemini-nano-banana-3`, `gemini-nano-banana-2.1`, `gemini-3.1-flash-image`, `gemini-3-pro-image`, `gemini-3.1-flash-lite-image`). Sources: Google AI image-generation docs (primary; `aistudio.google.com/docs/image-generation.md` returns markdown), the model pages, Vertex AI docs, Google Cloud "Ultimate prompting guide for Nano Banana," DeepMind model cards, and live tests made for this skill.

## API surface

- **Endpoint:** `POST https://generativelanguage.googleapis.com/v1beta/models/{MODEL_ID}:generateContent`
- **Auth:** `x-goog-api-key: $GEMINI_IMAGE_API_KEY`
- **Model IDs:**
  - `gemini-nano-banana-3` (Nano Banana 3) — released 2026-12-08, stable. Google's pick "for new projects"; the script's default. See the next section.
  - `gemini-nano-banana-2.1` (Nano Banana 2.1) — the update to Nano Banana 2; same price as Nano Banana 3, none of its new features
  - `gemini-3.1-flash-image` (Nano Banana 2) — GA 2026-05-28; Google now calls it "previous-generation"
  - `gemini-3-pro-image` (Nano Banana Pro) — GA 2026-05-28
  - `gemini-3.1-flash-lite-image` (Nano Banana 2 Lite) — GA 2026-06-30; 1K only, returns JPEG, ~4 s, $0.034; not built for multi-reference or multi-turn editing

  **Status changes (2026):** the `*-preview` IDs were shut down 2026-06-25 (the script refuses them); all Imagen models shut down 2026-08-17; `gemini-2.5-flash-image` reached shutdown 2026-10-02. Google now recommends its Interactions API, but `generateContent` on `v1beta` with `imageConfig` still works (verified 2026-10-02: 16:9 at 1K returned 1376×768). Thinking is always on; Nano Banana 3 and 2.1 accept `thinkingLevel` minimal/medium/high (default medium), Flash and Lite accept minimal/high, Pro has no level.

## Nano Banana 3 — what's new and how the script calls it

Nano Banana 3 is adapted from Gemini 3.6 Flash, with some capabilities from Gemini 4 Hydrogen; knowledge cutoff March 2026 (DeepMind model card). Everything below is Nano Banana 3 only and was verified live on 2026-12-08 through `scripts/gemini-image.sh`.

| Feature | API field | Script flag | Verified result |
|---|---|---|---|
| Native transparency | `imageConfig.background`: `AUTO` (default), `OPAQUE`, `TRANSPARENT` | `--background transparent` | RGBA PNG, alpha 0-255, ~11 s at 1K |
| Cut an object out of a photo | a `--ref` plus a prompt naming the object, with `TRANSPARENT` | `--ref photo.png --background transparent --prompt "Extract only the …"` | clean cup-and-saucer cutout, ~10 s; replaces rembg for most photos |
| Layer decomposition | prompt asking for 3-6 named full-canvas layers, `background` left at `AUTO` | `--ref image.png --prompt "Decompose this image into N full-canvas registered layers: (1) the clean background … (2) …"` | Layer 0 opaque JPEG (inpainted background), Layers 1-N transparent PNGs at original positions; saved as `<name>`, `<name>-2`, … About $0.13 and ~33 s for 3-4 layers at 1K (each layer bills as an image) |
| Layered SVG | `imageConfig.task: "SVG_LAYERING"` | `--task svg` | an SVG with live `<text>` and `<g>` groups plus a PNG preview, ~25 s. **The subjects are embedded PNGs, and fonts load from Google Fonts by `@import`**, so it is editable text over raster art, not vector paths. For a true vector logo use GPT Image 2.6 `--output-format svg` |
| Upscale | `imageConfig.task: "UPSCALE"`, image-only input, no `aspectRatio` | `--task upscale --ref img.png --size 2K\|4K\|8K` | a 512² logo came back 1024² at `2K` and 2048² at `4K` (`4K` is 4× for inputs up to 2K-tier, billed at the tier actually produced: 2048² = $0.050), ~11 s. 8K needs a 2K-tier input: go 1K → 2K → 8K. Check the output size |
| Hard-mask edit | `imageMetadata.referenceType`: `BASE_IMAGE` on the photo, `MASK` on a black/white PNG of the same size | `--ref photo.png --mask mask.png` | only the white area changed (cup → iced coffee), ~18 s |
| 8K output | `imageSize: "8K"` | `--size 8K` | 11,340 image tokens ≈ $0.34; Google says to allow 300 s+ |
| Thinking level | `thinkingConfig.thinkingLevel` | `--thinking minimal\|medium\|high` | 1K poster: `minimal` 8 s / ~400 thinking tokens; default `medium` 14 s / ~1,900; 2K `high` 30 s / ~3,500 |

**Output format:** opaque results come back as **JPEG** unless you ask for PNG; transparent ones as PNG. The script corrects the file extension and says so.

**Cost includes thinking.** Google's per-image prices ($0.034 at 1K, $0.050 at 2K, $0.113 at 4K, $0.34 at 8K) count only the image tokens. Thinking and text tokens bill at $7.50/1M and input at $1.50/1M, so a 1K poster cost ≈ $0.048 at the default level and ≈ $0.037 at `minimal`. The script prints the full cost per call.

**Google's own comparison** (model card, thinking on, vs Nano Banana 2.1 and GPT-Image-2.5 Sunburst; GPT settings not stated): Nano Banana 3 led on text rendering (0.716 vs 0.652), transparency (0.93 vs 0.922), layered SVG (1093 vs 994), layer decomposition (1109 vs 997), character consistency and product consistency. GPT-Image-2.5 Sunburst led on color control (1146 vs 1033) and font control (1045 vs 1034), and Nano Banana 2.1 beat 3 on stylization (1098 vs 1040). Its visual-design lead over GPT (1015 vs 1012) is inside the error bars. Independent boards hadn't ranked it yet on 2026-12-08.

**Known limitations (model card):** small text is "often blurry in 1K outputs"; masked or doodle edits follow instructions partly and can leave ink behind; edits sometimes keep the input pose; left/right gets confused.

The bundled `scripts/gemini-image.sh` wraps this. See [../scripts/README.md](../scripts/README.md).

## Request shape (REST)

Minimal text-to-image:
```json
{
  "contents": [{"parts": [{"text": "PROMPT"}]}],
  "generationConfig": {
    "responseModalities": ["IMAGE"],
    "imageConfig": {
      "aspectRatio": "16:9",
      "imageSize": "2K"
    }
  }
}
```

With reference images (inline base64):
```json
{
  "contents": [{
    "parts": [
      {"text": "PROMPT"},
      {"inline_data": {"mime_type": "image/png", "data": "<BASE64>"}}
    ]
  }],
  "generationConfig": { ... }
}
```

With a thinking level (Nano Banana 3/2.1: minimal/medium/high; Flash: minimal/high; Pro has no level):
```json
{
  "generationConfig": {
    "responseModalities": ["IMAGE"],
    "thinkingConfig": {"thinkingLevel": "high", "includeThoughts": false}
  }
}
```

**Critical gotchas:**
- `imageSize` value uses **uppercase K**: `"2K"` works, `"2k"` is rejected.
- `aspectRatio` MUST be set in `imageConfig` — that is what controls the output shape. Google's own examples now also end the prose with "Aspect ratio 16:9."; repeating it in the text is harmless, but never rely on the text alone.
- Output is base64 in `inline_data`, never a URL. Nano Banana 3 returns JPEG for opaque images and PNG for transparent ones; Nano Banana 2 Lite returns JPEG; the others return PNG.
- For multi-turn raw REST, you MUST echo `thought_signature` from the previous turn's response into the next turn's parts, or the call fails. The Python SDK's chat object handles this automatically.

## Nano Banana 3 vs Flash vs Pro — full spec

| | Nano Banana 3 | Flash 3.1 | Pro 3 |
|---|---|---|---|
| Knowledge cutoff | Mar 2026 | Jan 2025 | Jan 2025 |
| Input token limit | 131,072 | 131,072 | 65,536 |
| Output token limit | 65,536 | 32,768 | 32,768 |
| Reference images | up to 14 (10 objects + 4 characters) | up to 14 (10 objects + 4 characters) | up to 14 (6 objects + 5 characters + 3 style; 5 at high fidelity) |
| Resolutions | 1K (default), 2K, 4K, 8K | 512, 1K (default), 2K, 4K — the API spells it `512`; `0.5K` now returns 400 | 1K (default), 2K, 4K |
| Aspect ratios | 1:1, 1:4, 4:1, 1:8, 8:1, 2:3, 3:2, 3:4, 4:3, 4:5, 5:4, 9:16, 16:9, 21:9 | same | Same minus extreme (1:4, 4:1, 1:8, 8:1) |
| Thinking mode | `minimal`/`medium` (default)/`high` | `minimal`/`high` | on by default, not user-tunable |
| Google Search grounding | web + image search | web + image search | web only |
| Transparency, layers, segmentation, SVG, upscale, hard mask | ✅ | — | — |
| Cost / image | $0.034 (1K) - $0.34 (8K), plus thinking tokens | $0.045 (512) - $0.151 (4K) | $0.134 (1K-2K) - $0.24 (4K) |
| SynthID watermark | always on (plus C2PA) | always on | always on |

**Pick Nano Banana 3 (the default) for:** extreme aspect ratios (1:8…8:1) · search grounding · transparent assets · cutting objects out of existing photos · layer splits · upscaling to 4K/8K · masked edits · cheap Gemini drafts.
**Pick Pro when:** multi-character (≤5 people) · style references (3 style slots) · skin-critical portrait comparisons.
**Flash and 2.1** still work; Google points new projects to Nano Banana 3.

## Prompt structure — house rules

Gemini is **deeply narrative**, not keyword-driven. Verbatim from Google: *"Describe the scene, don't just list keywords. The model's core strength is its deep language understanding. A narrative, descriptive paragraph will almost always produce a better, more coherent image than a list of disconnected words."*

### The official six-element scaffolding

1. **Subject** — be specific. *"A stoic robot barista with glowing blue optics."*
2. **Composition** — framing. *"Extreme close-up" / "wide shot" / "portrait" / "Dutch angle."*
3. **Action** — what's happening. *"Brewing a cup of coffee."*
4. **Location** — setting. *"A futuristic cafe on Mars."*
5. **Style** — *"3D animation" / "film noir" / "watercolor" / "editorial photography."*
6. **Editing (if modifying)** — *"be direct and specific: change the man's tie to green."*

### The Google Cloud "Creative Director" formula

`[Subject] + [Action] + [Location/context] + [Composition] + [Style]`

Verbatim example:
> *"[Subject] A striking fashion model wearing a tailored brown dress, sleek boots, and holding a structured handbag. [Action] Posing with a confident, statuesque stance, slightly turned. [Location/context] A seamless, deep cherry red studio backdrop. [Composition] Medium-full shot, center-framed. [Style] Fashion magazine style editorial, shot on medium-format analog film, pronounced grain, high saturation, cinematic lighting effect."*

### Length

**2-6 sentences.** The Gemini 3 family is responsive to *concise, direct* prompts. Hit the six elements but don't pad.

### Negative phrasing — DO NOT USE

Verbatim from docs: *"Use positive framing: Describe what you want, not what you don't want (e.g. 'empty street' instead of 'no cars')."*

**Negative prompts ("no text, no watermark, no people") are actively counterproductive on these models — they anchor attention on the forbidden concept.** Always rewrite as positive constraints:

| ❌ Don't say | ✅ Say |
|---|---|
| "no people" | "empty street" / "deserted plaza" |
| "no text" | "uncluttered composition without typography" or just don't mention text |
| "no watermark" | (don't mention watermarks) |
| "no gradients" | "flat solid colors" |
| "no background" | "pure white background" |

### Conversational vs structured

Both work. Bracketed `[Subject]...[Style]` scaffolding is more reproducible across a batch. Pure narrative is better for one-off hero shots.

### "Show, don't tell" reasoning prompts

Reasoning prompts that exploit Gemini 3's thinking layer:

> *"Create a diagram of photosynthesis as if it were a recipe, showing sunlight as an ingredient, chlorophyll as the chef."*

Use for infographics, conceptual illustrations, anything benefiting from a planning step.

## Multi-turn editing (the killer feature)

Pattern: **target the change, lock the rest.**

Verbatim semantic-masking pattern:
> *"Using the provided image, change only the [specific element] to [new element]. Keep everything else in the image exactly the same."*

**The "keep everything else exactly the same" clause is load-bearing.** Without it the model drifts.

Other tested patterns:
- **Removal:** *"Remove the man from the photo."*
- **Style transfer with structure preserved:** *"Transform the provided photograph of a modern city street at night into the artistic style of Vincent van Gogh's 'Starry Night', with swirling brushstrokes and deep blues/bright yellows. Keep the original composition and silhouettes."*
- **Aspect-ratio lock on edit:** include *"Do not change the input aspect ratio."*
- **Character naming for consistency:** *"The character 'Dana' as established. Now show Dana at the café."*

### State model

The API is *nominally* stateless per HTTP call, but the Python SDK's `chat` object maintains an in-memory transcript. With raw REST you must (a) re-send the full prior `contents` array including previous image parts each turn, and (b) echo `thought_signature` verbatim, or the turn fails.

### "Change X, keep Y" three rules

1. **Lead with the target:** *"Change only the background..."*
2. **End with preservation:** *"...keep the subject, pose, lighting, and framing exactly the same."*
3. **Avoid ambiguous "this image" references** when multiple are attached — say "the first image / the product photo / the reference labeled A."

## Reference images / style consistency

**Limits (both models cap at 14):**
- Nano Banana 3 / 2.1 / Flash: up to 10 object + 4 character images
- Pro: up to 6 object + 5 character images

(Google doesn't document what classifies object vs character at the API level — the model decides internally. For brand work, treat all as "object" and stay under budget.)

### Role assignment

Pro guidance verbatim: *"Clearly define the role of each. (e.g., Use Image A for pose)"*. Assign roles explicitly:

> *"Image 1 is the product. Image 2 is the lighting reference. Image 3 is the color palette. Image 4 is the background style. Compose a product hero shot using Image 1 as the subject, Image 2's three-point softbox setup, Image 3's color grading, Image 4's minimalist negative-space composition."*

### Brand-style-guide loading pattern (Pro-only, exploits 14-image window)

> *"Style guide references: Images 1-3 are the logo in light/dark/mono variants. Images 4-6 are the brand color palette swatches. Images 7-9 are hero photography style. Images 10-12 are typography samples. Image 13 is the product. Generate a launch hero for 'Spring 2026 Collection' that (a) uses the wordmark from Image 1, (b) pulls primary color from Image 4, (c) matches the photographic style of Images 7-9, (d) uses typography from Image 12. Aspect ratio 16:9, 4K."*

### Subject consistency across shots

Sketch the initial subject, then in subsequent calls: *"Using the same character established above..."* Works in chat mode. For stateless mode, re-attach the canonical character image as a reference every call.

## Text rendering

Pro is the best-in-class model for text in images — ~94% character accuracy on Google's internal benchmark.

### Rules (verbatim Google Cloud)

1. **Quote the exact text:** `"Happy Birthday"`, `"URBAN EXPLORER"`.
2. **Describe the font:** *"bold, white, sans-serif font"* or *"Century Gothic 12px font"*.
3. **Translate/localize:** write the prompt in English, name the target-language text output.
4. **Text-first hack:** *"When generating text for an image, Gemini Image models work best if you first converse with it to generate the text concepts, and then ask for an image with that text."* In chat: first ask Gemini to *write* the headline, then ask for the image using that headline.

### Multi-text styling example (verbatim)

> *"A high-end, glossy commercial beauty shot of a sleek, minimalist nude-colored face moisturizer jar resting on a warm studio background. The lighting is soft and radiant. Next to the product, render three lines of text with the following exact styling: For the top line, the word 'GLOW' in a flowing, elegant Brush Script font. For the middle line, the text '10% OFF' in a heavy, blocky Impact font. For the bottom line, the text 'Your First Order' in a thin, minimalist Century Gothic font."*

### Text-as-window example (verbatim)

> *"A typographic poster with a solid black background, bold letters spell 'New York', filling the center of the frame. The text acts as a cut-out window. A photograph of New York skyline is visible ONLY inside the letterforms."*

### Hebrew / Arabic / RTL

**Known weak spot.** Hebrew is not on Google's best-performance language list for any of these models, Nano Banana 3 included. Nano Banana 3 did render "קפה של שכונה" correctly in one 2026-12-08 test (2:3, 1K, default thinking), but one run isn't evidence enough: put Hebrew text on GPT Image first; if the image must come from Gemini, use the two-stage workflow (text-free image + composite text). Google's own tip for any in-image text: generate the text first, then ask for the image with that text. See [hebrew-rtl.md](hebrew-rtl.md).

## Output controls

| Control | How |
|---|---|
| Aspect ratio | `imageConfig.aspectRatio` — NOT in prompt text |
| Resolution | `imageConfig.imageSize`: `"512"`, `"1K"`, `"2K"`, `"4K"`, `"8K"` (Nano Banana 3). Uppercase K mandatory |
| Modalities | `responseModalities`: `["TEXT", "IMAGE"]` standard; `["IMAGE"]` image-only (cleaner, slightly cheaper) |
| Format | Base64 in `inline_data`. Nano Banana 3: JPEG when opaque, PNG when transparent (set `image/png` to force PNG) |
| Count per call | Default 1; `candidateCount` is exposed but capped at 1 for these models. For N variants: parallel calls, OR ask "generate 4 variations arranged in a 2×2 grid on one canvas" and slice client-side |
| Seed / determinism | Not documented. Lock via specific prompt + reference images, not a seed |
| Watermark | SynthID always on, cannot be disabled via API |
| Transparent background | **Nano Banana 3:** `imageConfig.background: "TRANSPARENT"` (`--background transparent`) returns an RGBA PNG. Older models: generate on white and post-process with `rembg`, or pass the image to Nano Banana 3 with a prompt naming the object |

## Thinking mode

**What it does:** internal reasoning phase before generation. Plans composition, checks facts, resolves conflicting instructions, decides layout. Especially helpful for:
- Infographics and diagrams (facts must be correct)
- Complex multi-reference compositions (5+ inputs)
- Text-heavy images with specific styling rules
- Prompts with conditional logic

**How to enable / configure:**
- **Pro:** thinking is on by default. Not user-tunable. You can set `includeThoughts: true` to inspect the reasoning trace.
- **Nano Banana 3 and 2.1:** `thinkingLevel` `"minimal"`, `"medium"` (the API default; the script leaves it unset) or `"high"`. Google suggests prototyping at `minimal`/`medium` and raising to `high` for dense layouts or complex occlusions. Thinking tokens bill at $7.50/1M.
- **Flash:** `thinkingConfig: { thinkingLevel: "minimal" | "high", includeThoughts: true|false }`. Use `"high"` for quality-sensitive jobs; `"minimal"` (default) for cost/latency.

**Cost/latency impact:**
- Adds latency.
- Pro produces images in ~6-10s with thinking on.
- On Flash, thinking tokens are **always billed** even if you hide the trace — `includeThoughts: false` saves bandwidth, not money.

## Pricing (per image, AI Studio paid tier; Nano Banana 3 and 2.1 December 2026, others April 2026)

| Model | Resolution | Per-image cost |
|---|---|---|
| Nano Banana 3 / 2.1 | 1K | $0.0336 + thinking |
| Nano Banana 3 / 2.1 | 2K | $0.0504 + thinking |
| Nano Banana 3 / 2.1 | 4K | $0.113 + thinking |
| Nano Banana 3 | 8K | $0.340 + thinking |
| Flash 3.1 | 512 | $0.045 |
| Flash 3.1 | 1K | $0.067 |
| Flash 3.1 | 2K | $0.101 |
| Flash 3.1 | 4K | $0.151 |
| Pro 3 | 1K | $0.134 |
| Pro 3 | 2K | $0.134 |
| Pro 3 | 4K | $0.24 |

Token rates: Nano Banana 3 / 2.1 $1.50/M input · $30/M image output · $7.50/M text and thinking output. Flash $0.50/M input · $60/M output. Pro $2/M input · $120/M output (image), $12/M output (text).

**Batch API** ≈ 50% off, 24h turnaround. Use for high-volume non-interactive jobs.

**No free tier** for these models. Batch halves the price. Upscaling bills 1,120 input tokens per image plus the output tier actually produced.

## Failure modes

1. **No transparent backgrounds before Nano Banana 3.** On older models generate on white and post-process; Nano Banana 3 does it natively.
2. **Negative prompts backfire.** Use positive framing only.
3. **Small text fidelity degrades** (<16pt rendered). Compose small text in post.
4. **Arabic/Hebrew RTL shaping is unreliable** (Hebrew isn't on the best-performance list). Put Hebrew text on GPT Image, or use the text-free + composite workflow. See [hebrew-rtl.md](hebrew-rtl.md).
5. **Aspect ratio comes from `imageConfig.aspectRatio`.** Text in the prompt doesn't set it.
6. **Character consistency drifts past 5 people** (Pro's documented limit).
7. **Grammar in translations can break** on long passages. For translated marketing copy, translate manually and quote the final text.
8. **Complex blending artifacts** when 14 references are packed with conflicting styles. Choose references that complement.
9. **Facts can be wrong even with Search grounding.** Always verify numbers on infographics.
10. **Safety policies block:** deceptive imagery, real-person deepfakes without consent, explicit content. No per-prompt safety dial.
11. **Thought signatures must be preserved** across multi-turn raw-REST calls.
12. **`thinkingLevel="minimal"` on Flash doesn't save cost,** only latency — thinking tokens always billed. On Nano Banana 3 `minimal` does save money: fewer thinking tokens (~430 vs ~1,100-1,900 at 1K), which bill at $7.50/1M.
13. **Model churn** — four Nano Banana generations shipped in 2026. Pin the model ID, and re-check Google's model list before trusting this file's defaults.
15. **Nano Banana 3 "SVG" is not vector art** (2026-12-08 test): live `<text>` and `<g>` groups wrap embedded PNG subjects, and the font loads from Google Fonts at view time. Outline the text before sending to print.
14. **Outpainting does not keep canvas placement** (Pro, 2026-10, one test). Given a sharp image in the middle of a taller canvas with blurred placeholder bands, Pro re-laid out the whole scene: it filled the bottom band well but left the top band blurry, and returned 1536x2752 (0.558, not exactly 9:16). Check every band, crop what it skipped, and resize to the exact aspect.

## Canonical examples by asset type (verbatim from Google)

**Fashion editorial (5-element framework):**
```
[Subject] A striking fashion model wearing a tailored brown dress, sleek
boots, and holding a structured handbag. [Action] Posing with a confident,
statuesque stance, slightly turned. [Location/context] A seamless, deep
cherry red studio backdrop. [Composition] Medium-full shot, center-framed.
[Style] Fashion magazine style editorial, shot on medium-format analog
film, pronounced grain, high saturation, cinematic lighting effect.
```

**Product photography:**
```
A high-resolution, studio-lit product photograph of a minimalist ceramic
coffee mug in matte black on polished concrete with three-point softbox
setup.
```

**Photorealistic portrait:**
```
A photorealistic close-up portrait of an elderly Japanese ceramicist with
deep, sun-etched wrinkles, inspecting a tea bowl in a sun-drenched
workshop, golden hour light streaming through rice-paper windows.
Captured with an 85mm portrait lens at f/1.8, shallow depth of field.
```

**Sticker (white-bg workaround for transparent need):**
```
A kawaii-style sticker of a happy red panda wearing a tiny bamboo hat,
bold outlines, simple cel-shading, vibrant palette. The background must
be pure white.
```

**Style transfer edit:**
```
Transform the provided photograph of a modern city street at night into
the artistic style of Vincent van Gogh's 'Starry Night', with swirling
brushstrokes and deep blues and bright yellows. Keep the original
composition and silhouettes.
```

**Precise inpainting:**
```
Using the provided image, change only the color of the sofa to deep navy
blue. Keep everything else in the image exactly the same — lighting,
framing, all other objects, the texture of the wall.
```

**Grounded infographic (use with `tools: [{google_search: {}}]` on Pro):**
```
Create a diagram of photosynthesis as if it were a recipe, showing
sunlight as an ingredient, chlorophyll as the chef, glucose and oxygen as
the dish. Scientifically accurate. Rendered in a warm illustrated cookbook
style, labeled text in clean sans-serif, 16:9.
```

For more design-specific examples filled in, see [../examples.md](../examples.md).