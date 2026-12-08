#!/usr/bin/env bash
# openai-image.sh — generate or edit images via OpenAI GPT Image (2.6 / 2.5 Sunburst and Flare, 2).
#
# Usage:
#   ./openai-image.sh --prompt "..." --output path.png [options]
#
# Options:
#   --prompt "..."              (required) prompt text (≤ 32,000 chars)
#   --output path.png           (required) output file path
#   --model ID                  default: gpt-image-2.6-sunburst
#                                 gpt-image-2.6-sunburst  best quality; anything that may ship
#                                 gpt-image-2.6-flare     faster, cheaper finals
#                                 gpt-image-2.5-flare     drafts (what --draft uses)
#                                 gpt-image-2.5-sunburst  previous generation (not deprecated)
#                                 gpt-image-2             shuts down 2027-02-10
#   --draft                     shortcut for --model gpt-image-2.5-flare --quality medium
#                               (~15 s, ~1¢ at 1024x1536). Put it AFTER any --model/--quality.
#   --quality low|medium|high|xhigh|max|auto   default: max
#                               ⚠ The 2.5/2.6 ladder is re-cut: "high" ≈ gpt-image-2 "medium"
#                               in output tokens, and "max" ≈ gpt-image-2 "high".
#                               xhigh/max exist only on the 2.5 and 2.6 models. Avoid "auto" — it
#                               lands on different budgets for identical calls.
#   --complexity low|medium|high    2.6 only; default: omitted (the API uses high). How much the
#                               model plans before rendering. low suits one-detail edits.
#   --size WxH                  default: 1024x1024
#                               each edge ≤ 3840px and a multiple of 16, ratio ≤ 3:1,
#                               total pixels 655,360–8,294,400; above 2560x1440 is experimental on 2.5.
#                               Common: 1024x1024, 1024x1536, 1536x1024, 2048x1152, 2560x1440, 3840x2160
#   --background opaque|transparent|auto   default: opaque
#                               transparent: native on 2.5/2.6 (png, webp, or svg on 2.6);
#                               preview on gpt-image-2.
#   --output-format png|jpeg|webp|svg|gif   default: png
#                               svg, gif: 2.6 only, n=1. svg: a text model writes the SVG from a
#                               rendered reference; --svg-model ID (default gpt-6.2-astra, "none"
#                               to omit the field if your project has no SVG model selection).
#                               gif: --frame-count 2-16 (default 9), --frame-duration-ms 20-2000
#                               (default 200); --size is per frame (multiples of 16, or auto).
#   --moderation auto|low           default: auto
#   --n N                           default: 1 (1-10; extras saved as path-2.png, path-3.png, ...)
#   --ref path.png                  (repeatable, ≤ 16) reference image(s) → /v1/images/edits.
#                                   Number them in the prompt by role ("image 1 = product, image 2 = style").
#   --markup overlay.png            edits only: a transparent PNG the same size as the first --ref,
#                                   with circles/arrows/notes marking what to change. Not with a mask.
#
# Prints one line to stderr per call with latency, output tokens and the token cost.
#
# Env:
#   OPENAI_IMAGE_API_KEY (required)   An OpenAI API key with image access
#                                     → "OpenAI (image generation)" section.

set -euo pipefail

PROMPT=""
OUTPUT=""
QUALITY="max"
SIZE="1024x1024"
BACKGROUND="opaque"
OUTPUT_FORMAT="png"
MODERATION="auto"
N=1
MODEL="gpt-image-2.6-sunburst"
COMPLEXITY=""
MARKUP=""
FRAME_COUNT=""
FRAME_DURATION=""
SVG_MODEL="gpt-6.2-astra"
REFS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prompt)          PROMPT="$2"; shift 2 ;;
    --output)          OUTPUT="$2"; shift 2 ;;
    --quality)         QUALITY="$2"; shift 2 ;;
    --size)            SIZE="$2"; shift 2 ;;
    --background)      BACKGROUND="$2"; shift 2 ;;
    --output-format)   OUTPUT_FORMAT="$2"; shift 2 ;;
    --moderation)      MODERATION="$2"; shift 2 ;;
    --n)               N="$2"; shift 2 ;;
    --ref)             REFS+=("$2"); shift 2 ;;
    --model)           MODEL="$2"; shift 2 ;;
    --complexity)      COMPLEXITY="$2"; shift 2 ;;
    --markup)          MARKUP="$2"; shift 2 ;;
    --frame-count)     FRAME_COUNT="$2"; shift 2 ;;
    --frame-duration-ms) FRAME_DURATION="$2"; shift 2 ;;
    --svg-model)       SVG_MODEL="$2"; shift 2 ;;
    --draft)           MODEL="gpt-image-2.5-flare"; QUALITY="medium"; shift ;;
    --input-fidelity)
      echo "Error: don't send input_fidelity — gpt-image-2 ignores it and OpenAI says to omit it on 2.5/2.6." >&2
      echo "References are processed at high fidelity automatically." >&2
      exit 1
      ;;
    -h|--help)         sed -n '1,50p' "$0"; exit 0 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

[[ -z "$PROMPT" ]] && { echo "Error: --prompt is required" >&2; exit 1; }
[[ -z "$OUTPUT" ]] && { echo "Error: --output is required" >&2; exit 1; }

case "$QUALITY" in low|medium|high|xhigh|max|auto) ;; *)
  echo "Error: --quality must be low|medium|high|xhigh|max|auto" >&2; exit 1 ;; esac
if [[ "$QUALITY" == "xhigh" || "$QUALITY" == "max" ]] && [[ "$MODEL" != gpt-image-2.[56]-* ]]; then
  echo "Error: quality=$QUALITY exists only on the gpt-image-2.5 and 2.6 models (got $MODEL; its top is 'high')." >&2
  exit 1
fi
if [[ -n "$COMPLEXITY" ]]; then
  case "$COMPLEXITY" in low|medium|high) ;; *)
    echo "Error: --complexity must be low|medium|high" >&2; exit 1 ;; esac
  [[ "$MODEL" == gpt-image-2.6-* ]] || { echo "Error: --complexity exists only on the gpt-image-2.6 models (got $MODEL)" >&2; exit 1; }
fi
case "$OUTPUT_FORMAT" in png|jpeg|webp) ;;
  svg|gif)
    [[ "$MODEL" == gpt-image-2.6-* ]] || { echo "Error: --output-format $OUTPUT_FORMAT needs a gpt-image-2.6 model (got $MODEL)" >&2; exit 1; }
    [[ "$N" == 1 ]] || { echo "Error: --output-format $OUTPUT_FORMAT needs --n 1" >&2; exit 1; }
    ;;
  *) echo "Error: --output-format must be png|jpeg|webp|svg|gif" >&2; exit 1 ;;
esac
if [[ -n "$FRAME_COUNT$FRAME_DURATION" && "$OUTPUT_FORMAT" != "gif" ]]; then
  echo "Error: --frame-count / --frame-duration-ms only apply with --output-format gif" >&2; exit 1
fi
if [[ -n "$MARKUP" ]]; then
  [[ "$MODEL" == gpt-image-2.[56]-* ]] || { echo "Error: --markup needs a gpt-image-2.5 or 2.6 model (got $MODEL)" >&2; exit 1; }
  [[ ${#REFS[@]} -gt 0 ]] || { echo "Error: --markup is an edit: pass the image to change as the first --ref" >&2; exit 1; }
  [[ -f "$MARKUP" ]] || { echo "Error: markup not found: $MARKUP" >&2; exit 1; }
fi

if [[ "$BACKGROUND" == "transparent" ]]; then
  if [[ "$OUTPUT_FORMAT" == "jpeg" ]]; then
    echo "Error: transparent backgrounds need --output-format png, webp or svg" >&2; exit 1
  fi
  if [[ "$MODEL" != gpt-image-2.[56]-* ]]; then
    echo "Note: transparency on $MODEL is a preview feature and has been reported to fail intermittently;" >&2
    echo "      prefer a gpt-image-2.6 or 2.5 model, or fall back to an opaque backdrop + scripts/rembg.sh." >&2
  fi
fi

[[ ${#REFS[@]} -gt 16 ]] && { echo "Error: the edits endpoint accepts at most 16 reference images" >&2; exit 1; }

# Validate size constraints (each edge ≤ 3840, multiple of 16, ratio ≤ 3:1)
if [[ "$OUTPUT_FORMAT" == "gif" ]]; then
  # GIF size is per frame: auto, or multiples of 16; the API checks its own frame budget
  if [[ "$SIZE" != "auto" ]] && ! [[ "$SIZE" =~ ^([0-9]+)x([0-9]+)$ && $(( BASH_REMATCH[1] % 16 + BASH_REMATCH[2] % 16 )) -eq 0 ]]; then
    echo "Error: --size for gif must be auto or WxH in multiples of 16" >&2; exit 1
  fi
elif [[ "$SIZE" =~ ^([0-9]+)x([0-9]+)$ ]]; then
  W="${BASH_REMATCH[1]}"
  H="${BASH_REMATCH[2]}"
  if (( W > 3840 || H > 3840 )); then
    echo "Error: --size $SIZE: each edge must be ≤ 3840px" >&2
    exit 1
  fi
  if (( W % 16 != 0 || H % 16 != 0 )); then
    echo "Error: --size $SIZE: both edges must be multiples of 16" >&2
    exit 1
  fi
  LONG=$(( W > H ? W : H ))
  SHORT=$(( W < H ? W : H ))
  if (( LONG * 10 > SHORT * 30 )); then
    echo "Error: --size $SIZE: long:short ratio must be ≤ 3:1" >&2
    exit 1
  fi
  TOTAL=$(( W * H ))
  if (( TOTAL < 655360 || TOTAL > 8294400 )); then
    echo "Error: --size $SIZE: total pixels must be 655,360–8,294,400 (got $TOTAL)" >&2
    exit 1
  fi
else
  echo "Error: --size must be WxH format (e.g. 1024x1024)" >&2
  exit 1
fi

: "${OPENAI_IMAGE_API_KEY:?Set OPENAI_IMAGE_API_KEY to an OpenAI API key with image access}"

# Make sure output dir exists
mkdir -p "$(dirname "$OUTPUT")"
START=$(date +%s)

# Pick endpoint
if [[ ${#REFS[@]} -eq 0 ]]; then
  # OPENAI_IMAGE_API_BASE is a test hook (a local fake API); leave it unset in real use - it decides where the key is sent
  ENDPOINT="${OPENAI_IMAGE_API_BASE:-https://api.openai.com}/v1/images/generations"
  BODY=$(jq -n \
    --arg model "$MODEL" \
    --arg prompt "$PROMPT" \
    --arg quality "$QUALITY" \
    --arg size "$SIZE" \
    --arg background "$BACKGROUND" \
    --arg output_format "$OUTPUT_FORMAT" \
    --arg moderation "$MODERATION" \
    --argjson n "$N" \
    --arg complexity "$COMPLEXITY" \
    --arg frame_count "$FRAME_COUNT" \
    --arg frame_duration "$FRAME_DURATION" \
    --arg svg_model "$SVG_MODEL" \
    '{model:$model, prompt:$prompt, quality:$quality, size:$size, background:$background, output_format:$output_format, moderation:$moderation, n:$n}
     + (if $complexity != "" then {complexity:$complexity} else {} end)
     + (if $frame_count != "" then {frame_count:($frame_count|tonumber)} else {} end)
     + (if $frame_duration != "" then {frame_duration_ms:($frame_duration|tonumber)} else {} end)
     + (if $output_format == "svg" and $svg_model != "none" then {svg:{model:$svg_model}} else {} end)')

  echo "▸ POST $ENDPOINT (generate, model=$MODEL, n=$N, quality=$QUALITY${COMPLEXITY:+, complexity=$COMPLEXITY}, size=$SIZE, background=$BACKGROUND, format=$OUTPUT_FORMAT)" >&2
  RESP=$(curl -sS -X POST "$ENDPOINT" \
    -H "Authorization: Bearer $OPENAI_IMAGE_API_KEY" \
    -H "Content-Type: application/json" \
    -d "$BODY")
else
  ENDPOINT="${OPENAI_IMAGE_API_BASE:-https://api.openai.com}/v1/images/edits"
  echo "▸ POST $ENDPOINT (edit, model=$MODEL, ${#REFS[@]} ref(s)${MARKUP:+ + markup}, quality=$QUALITY${COMPLEXITY:+, complexity=$COMPLEXITY}, size=$SIZE, background=$BACKGROUND, format=$OUTPUT_FORMAT)" >&2

  CURL_ARGS=(
    -sS -X POST "$ENDPOINT"
    -H "Authorization: Bearer $OPENAI_IMAGE_API_KEY"
    # --form-string, not -F: -F cuts a value at its first ";" and treats a leading @ or < as a file
    --form-string "model=$MODEL"
    --form-string "prompt=$PROMPT"
    --form-string "quality=$QUALITY"
    --form-string "size=$SIZE"
    --form-string "background=$BACKGROUND"
    --form-string "output_format=$OUTPUT_FORMAT"
    --form-string "n=$N"
  )
  [[ -n "$COMPLEXITY" ]] && CURL_ARGS+=(--form-string "complexity=$COMPLEXITY")
  [[ -n "$FRAME_COUNT" ]] && CURL_ARGS+=(--form-string "frame_count=$FRAME_COUNT")
  [[ -n "$FRAME_DURATION" ]] && CURL_ARGS+=(--form-string "frame_duration_ms=$FRAME_DURATION")
  [[ "$OUTPUT_FORMAT" == "svg" && "$SVG_MODEL" != "none" ]] && CURL_ARGS+=(--form-string "svg[model]=$SVG_MODEL")
  [[ -n "$MARKUP" ]] && CURL_ARGS+=(-F "markup=@$MARKUP")
  for ref in "${REFS[@]}"; do
    [[ -f "$ref" ]] || { echo "Error: ref not found: $ref" >&2; exit 1; }
    CURL_ARGS+=(-F "image[]=@$ref")
  done
  RESP=$(curl "${CURL_ARGS[@]}")
fi

# Check for error
if echo "$RESP" | jq -e '.error' >/dev/null 2>&1; then
  echo "API error:" >&2
  echo "$RESP" | jq '.error' >&2
  exit 1
fi

# Save each returned image
COUNT=$(echo "$RESP" | jq '.data | length')
[[ "$COUNT" -eq 0 ]] && { echo "Error: no images in response" >&2; exit 1; }

BASE="${OUTPUT%.*}"
EXT="${OUTPUT##*.}"

for ((i=0; i<COUNT; i++)); do
  if [[ $i -eq 0 ]]; then
    OUT="$OUTPUT"
  else
    OUT="${BASE}-$((i+1)).${EXT}"
  fi
  echo "$RESP" | jq -r ".data[$i].b64_json" | base64 --decode > "$OUT"
  echo "✓ saved: $OUT" >&2
done

# Cost from the response's own token usage (GPT Image 2 / 2.5 / 2.6 rates, standard tier).
# For SVG this covers the image model only; the SVG authoring model bills separately.
# image output $30/1M, image input $8/1M, text input $5/1M.
echo "$RESP" | jq -r --argjson secs "$(( $(date +%s) - START ))" '
  (.usage // {}) as $u
  | ($u.output_tokens // 0) as $out
  | ($u.input_tokens_details.image_tokens // 0) as $img
  | ($u.input_tokens_details.text_tokens // 0) as $txt
  | "  \($secs)s · output_tokens=\($out) · cost≈$\((($out*30 + $img*8 + $txt*5) / 1000000 * 1000 | round) / 1000)"
    + (if .svg_usage then " + SVG author \(.svg_usage.model): \(.svg_usage.input_tokens) in / \(.svg_usage.output_tokens) out tokens, billed at that model'"'"'s rates" else "" end)' >&2

# Print first output path on stdout so callers can capture it
echo "$OUTPUT"
