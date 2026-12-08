# image-generation: Nano Banana 3 (2026-12-08)

Adds Google's Nano Banana 3 (`gemini-nano-banana-3`, released 2026-12-08) and makes it the default of `scripts/gemini-image.sh`, replacing `gemini-3.1-flash-image` in the skill's routing. Adds Nano Banana 2.1 as the `nb21` alias. The OpenAI side (GPT Image 2.6, see `2026-12-08-gpt-image-2-6.md`) is unchanged and stays the overall default.

## Sources

- Gemini API model page, `aistudio.google.com/docs/models/gemini-nano-banana-3.md`: features, token limits, pricing (image output $30/1M = $0.0336 per 1K image … $0.3402 per 8K; text and thinking $7.50/1M; input $1.50/1M; batch half).
- Image generation guide, `aistudio.google.com/docs/image-generation.md?generate-content=true`: `imageConfig.background`, layer decomposition, object segmentation, `imageConfig.task` `UPSCALE` and `SVG_LAYERING`, hard masks via `imageMetadata.referenceType`, the aspect-ratio and size table (1K-8K, 1:8 to 8:1), the 14-reference limits, and the language list (Hebrew is not on it).
- Nano Banana 2.1 model page: same price; Google steers new projects needing transparency, layers or segmentation to Nano Banana 3.
- DeepMind model card, `deepmind.google/models/model-cards/nano-banana-3/`: base model (Gemini 3.6 Flash, some capabilities from Gemini 4 Hydrogen), knowledge cutoff March 2026, evals against Nano Banana 2.1 and GPT-Image-2.5 Sunburst, known limitations.
- Google blog posts (2026-12-08) for the launch framing; no numbers there.
- Artificial Analysis text-to-image, read 2026-12-08: Nano Banana 3 not listed yet; Nano Banana 2.1 1172 ±11 (#10).

## Live tests (2026-12-08, generateContent v1beta, 1K unless noted)

First pass with a raw client, then the same features through the updated `scripts/gemini-image.sh`:

| Test | Result | Time | Image tokens | Thinking+text tokens | Cost |
|---|---|---|---|---|---|
| Poster, default thinking | JPEG 1024², text correct | 11-14 s | 1,120 | 1,100-1,900 | ≈ $0.042-0.048 |
| Poster, `minimal` | JPEG, text correct | 8 s | 1,120 | ~430 | ≈ $0.037 |
| Poster, 2K `high` | 2048² | 30 s | 1,680 | ~3,500 | ≈ $0.077 |
| Nano Banana 2.1, default | JPEG 1024² | 12 s | 1,120 | ~1,450 | ≈ $0.045 |
| Hebrew poster, 2:3 | "קפה של שכונה" correct, RTL | 20 s | 1,120 | ~2,200 | ≈ $0.050 |
| Transparent sticker | RGBA PNG, alpha 0-255 | 11-15 s | 1,120 | ~1,000 | ≈ $0.041 |
| Cutout from a poster | clean centered cup, RGBA | 10-12 s | 1,120 | ~550-700 | ≈ $0.041 |
| 8:1 banner | 2816×352 | 10 s | 1,120 | ~800 | ≈ $0.040 |
| Layer decomposition (3 and 4 layers) | JPEG background + RGBA layers at original positions | 33 s | 3,360-4,480 | ~2,500-3,850 | ≈ $0.13 |
| Hard mask (cup → iced coffee) | only the white area changed | 18 s | 1,120 | ~1,300 | ≈ $0.047 |
| Layered SVG | SVG + PNG preview | 25-26 s | 1,120 | ~2,800-3,650 | ≈ $0.061 |
| Upscale 512² at `2K` / at `4K` | 1024² / 2048² | 11 s | 1,120 / 1,680 | 0 | ≈ $0.034 / $0.050 |

Findings that changed the skill:
- **Opaque output is JPEG**, transparent output PNG. The script already corrected extensions; it now also saves every returned image (layers) and names the SVG preview.
- **Thinking adds 10-40% to the per-image price** at 1K, and `minimal` cuts it; the script now prints the full cost.
- **The "SVG" embeds the subjects as PNGs** and loads fonts from Google Fonts by `@import`: live text over raster art, not vector paths. GPT Image 2.6 `--output-format svg` stays the route for a true vector logo.
- **Hebrew rendered correctly once.** It's still off Google's language list, so the skill keeps GPT Image first for Hebrew.
- **Cutouts from existing photos** now take one Nano Banana 3 call, so rembg becomes the free offline fallback.

Single runs, one prompt each: these show what works and what it costs, not a quality ranking. Google's own evals are the only quality comparison until the independent boards add it.

## Decisions

- **`nb3` is the Gemini script's default** and takes over Flash's roles (aspect ratios beyond 3:1, search grounding) plus the new image-editing jobs. It costs about the same as Lite at 1K and half of Flash.
- **The overall default stays GPT Image 2.6 Sunburst `max`.** Nano Banana 3 isn't on the independent boards yet; Google's own card has GPT-Image-2.5 Sunburst ahead on color and font control.
- **Pro stays** for 5-character identity lock, style references and skin-critical comparisons.
- **The script leaves Nano Banana 3's thinking level unset** (Google's default `medium`) and keeps `minimal` as the default for Flash and Lite, as before.
