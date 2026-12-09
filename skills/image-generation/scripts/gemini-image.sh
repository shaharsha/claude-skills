#!/usr/bin/env bash
# gemini-image.sh — generate or edit images via Google Gemini Nano Banana
#
# Usage:
#   ./gemini-image.sh --prompt "..." --output path.png [options]
#
# Options:
#   --prompt "..."             (required, except with --task upscale) prompt text
#   --output path.png          (required) output file path; the extension is corrected to the
#                              returned type (opaque Nano Banana 3 output comes back as JPEG)
#   --model nb3|nb21|flash|pro|lite|<full-id>   default: nb3
#                              nb3   = gemini-nano-banana-3        (Nano Banana 3, ~$0.034 at 1K + thinking)
#                              nb21  = gemini-nano-banana-2.1      (Nano Banana 2.1, same price)
#                              flash = gemini-3.1-flash-image      (Nano Banana 2, $0.067 at 1K)
#                              pro   = gemini-3-pro-image          (Nano Banana Pro)
#                              lite  = gemini-3.1-flash-lite-image (Nano Banana 2 Lite, 1K only, ~$0.034)
#                              The *-preview IDs were shut down 2026-06-25; passing one is an error.
#   --aspect 1:1|16:9|9:16|4:5|5:4|4:3|3:4|3:2|2:3|21:9|1:4|4:1|1:8|8:1
#                              default: unset, so the API matches the first --ref's shape, or makes
#                              a 1:1 square with no --ref (Pro: the 10 standard ratios only)
#   --size 512|1K|2K|4K|8K     default: 1K ("0.5K" is accepted as an alias for 512; 8K is nb3 only;
#                              nb3 has no 512; Pro has no 512; Lite is 1K only)
#   --thinking minimal|medium|high
#                              nb3/nb21: omitted = the API default (medium). minimal is ~2x faster.
#                              flash/lite: default minimal (they take minimal|high). Pro always thinks.
#   --include-thoughts         (flag) include reasoning trace in response
#   --search                   (flag) enable Google Search grounding
#   --ref path.png             (repeatable, up to 14)
#
# Nano Banana 3 only:
#   --background auto|opaque|transparent
#                              transparent returns an RGBA PNG. With a --ref and a prompt naming the
#                              object, it cuts that object out of the photo (segmentation).
#   --task upscale|svg         upscale: enlarge each --ref (no prompt; --size 2K|4K|8K, default 2K;
#                              8K needs a 2K-tier input). svg: layered SVG with live <text> and <g>
#                              groups (subjects are embedded PNGs), plus a PNG preview saved
#                              next to it as <name>-preview.png. Single-turn, no --search.
#   --mask mask.png            hard-mask edit: a black/white PNG the size of the first --ref;
#                              only the white area changes.
#
# Every image the API returns is saved: the first to --output, the rest as <name>-2, <name>-3, ...
# (layer decomposition returns the background plus one transparent PNG per layer).
# Prints one line to stderr with latency, tokens and (for nb3/nb21) the cost, thinking included.
#
# Env:
#   GEMINI_IMAGE_API_KEY (required)  A Google AI Studio key; GEMINI_API_KEY is used when it is unset
#                                    → "Google AI Studio (image generation)" section.

set -euo pipefail

PROMPT=""
OUTPUT=""
MODEL_ALIAS="nb3"
ASPECT="1:1"
ASPECT_SET=false
SIZE="1K"
SIZE_SET=false
THINKING=""
INCLUDE_THOUGHTS=false
SEARCH=false
BACKGROUND=""
TASK=""
MASK=""
REFS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --prompt)            PROMPT="$2"; shift 2 ;;
    --output)            OUTPUT="$2"; shift 2 ;;
    --model)             MODEL_ALIAS="$2"; shift 2 ;;
    --aspect)            ASPECT="$2"; ASPECT_SET=true; shift 2 ;;
    --size)              SIZE="$2"; SIZE_SET=true; shift 2 ;;
    --thinking)          THINKING="$2"; shift 2 ;;
    --include-thoughts)  INCLUDE_THOUGHTS=true; shift ;;
    --search)            SEARCH=true; shift ;;
    --ref)               REFS+=("$2"); shift 2 ;;
    --background)        BACKGROUND="$2"; shift 2 ;;
    --task)              TASK="$2"; shift 2 ;;
    --mask)              MASK="$2"; shift 2 ;;
    -h|--help)           sed -n '1,47p' "$0"; exit 0 ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

[[ -z "$OUTPUT" ]] && { echo "Error: --output is required" >&2; exit 1; }
[[ ${#REFS[@]} -gt 14 ]] && { echo "Error: max 14 reference images" >&2; exit 1; }

# Resolve model alias
case "$MODEL_ALIAS" in
  nb3)   MODEL="gemini-nano-banana-3" ;;
  nb21)  MODEL="gemini-nano-banana-2.1" ;;
  flash) MODEL="gemini-3.1-flash-image" ;;
  pro)   MODEL="gemini-3-pro-image" ;;
  lite)  MODEL="gemini-3.1-flash-lite-image" ;;
  *)     MODEL="$MODEL_ALIAS" ;;
esac
if [[ "$MODEL" == *-preview ]]; then
  echo "Error: $MODEL was shut down on 2026-06-25. Use nb3 (gemini-nano-banana-3), flash or pro." >&2
  exit 1
fi
IS_NB3=false; [[ "$MODEL" == gemini-nano-banana-3 ]] && IS_NB3=true

# The API spells the smallest size "512" ("0.5K" now returns 400).
[[ "$SIZE" == "0.5K" ]] && SIZE="512"
if [[ "$SIZE" == "8K" && "$IS_NB3" != true ]]; then
  echo "Error: --size 8K exists only on nb3 (gemini-nano-banana-3)" >&2; exit 1
fi

# Nano Banana 3-only options
for opt in BACKGROUND TASK MASK; do
  if [[ -n "${!opt}" && "$IS_NB3" != true ]]; then
    echo "Error: --$(echo "$opt" | tr 'A-Z' 'a-z') exists only on nb3 (gemini-nano-banana-3), got $MODEL" >&2; exit 1
  fi
done
case "$BACKGROUND" in ""|auto|opaque|transparent) ;; *)
  echo "Error: --background must be auto|opaque|transparent" >&2; exit 1 ;; esac
case "$TASK" in
  "") ;;
  upscale)
    [[ ${#REFS[@]} -gt 0 ]] || { echo "Error: --task upscale needs the image(s) to enlarge as --ref" >&2; exit 1; }
    [[ -z "$PROMPT" ]] || { echo "Error: --task upscale takes no --prompt (the API rejects text with it)" >&2; exit 1; }
    [[ "$ASPECT_SET" == false ]] || { echo "Error: --task upscale keeps each input's aspect; drop --aspect" >&2; exit 1; }
    [[ "$SIZE_SET" == true ]] || SIZE="2K"
    [[ "$SIZE" =~ ^(2K|4K|8K)$ ]] || { echo "Error: --task upscale needs --size 2K, 4K or 8K" >&2; exit 1; }
    ;;
  svg)
    [[ "$SEARCH" == false ]] || { echo "Error: --task svg doesn't support --search" >&2; exit 1; }
    ;;
  *) echo "Error: --task must be upscale or svg" >&2; exit 1 ;;
esac
[[ -n "$PROMPT" || "$TASK" == "upscale" ]] || { echo "Error: --prompt is required" >&2; exit 1; }
if [[ -n "$MASK" ]]; then
  [[ ${#REFS[@]} -gt 0 ]] || { echo "Error: --mask needs the image to edit as the first --ref" >&2; exit 1; }
  [[ -f "$MASK" ]] || { echo "Error: mask not found: $MASK" >&2; exit 1; }
fi
if [[ -n "$THINKING" ]]; then
  case "$THINKING" in minimal|medium|high) ;; *)
    echo "Error: --thinking must be minimal|medium|high" >&2; exit 1 ;; esac
fi

GEMINI_IMAGE_API_KEY="${GEMINI_IMAGE_API_KEY:-${GEMINI_API_KEY:-}}"
: "${GEMINI_IMAGE_API_KEY:?Set GEMINI_IMAGE_API_KEY (or GEMINI_API_KEY) to a Google AI Studio key}"

mkdir -p "$(dirname "$OUTPUT")"
START=$(date +%s)

# All intermediate JSON / base64 lives on disk to avoid argv limits with
# large reference images (a 4K JPEG base64-encoded is several MB).
TMPDIR_REQ=$(mktemp -d)
trap 'rm -rf "$TMPDIR_REQ"' EXIT
PARTS_FILE="$TMPDIR_REQ/parts.json"
BODY_FILE="$TMPDIR_REQ/body.json"
RESP_FILE="$TMPDIR_REQ/resp.json"

# Text first, then references (the order this script has always used). A hard-mask edit follows
# Google's documented order instead: base image, mask, then the instruction.
if [[ -n "$PROMPT" && -z "$MASK" ]]; then
  jq -n --arg t "$PROMPT" '[{text: $t}]' > "$PARTS_FILE"
else
  echo '[]' > "$PARTS_FILE"
fi

# append_image <path> [referenceType]: add an inline image part (via --rawfile, no argv crossing)
append_image() {
  local path="$1" reftype="${2:-}" mime b64file next="$TMPDIR_REQ/parts.next.json"
  [[ -f "$path" ]] || { echo "Error: ref not found: $path" >&2; exit 1; }
  mime=$(file --mime-type -b "$path")
  b64file="$TMPDIR_REQ/$(basename "$path").$RANDOM.b64"
  base64 < "$path" | tr -d '\n' > "$b64file"
  jq --arg mt "$mime" --rawfile d "$b64file" --arg rt "$reftype" \
    '. + [{inline_data: {mime_type: $mt, data: $d}} + (if $rt != "" then {imageMetadata: {referenceType: $rt}} else {} end)]' \
    < "$PARTS_FILE" > "$next"
  mv "$next" "$PARTS_FILE"
}

if [[ ${#REFS[@]} -gt 0 ]]; then
  for i in "${!REFS[@]}"; do
    if [[ -n "$MASK" && $i -eq 0 ]]; then
      append_image "${REFS[$i]}" BASE_IMAGE
      append_image "$MASK" MASK
    else
      append_image "${REFS[$i]}"
    fi
  done
fi
if [[ -n "$PROMPT" && -n "$MASK" ]]; then
  jq --arg t "$PROMPT" '. + [{text: $t}]' < "$PARTS_FILE" > "$PARTS_FILE.next" && mv "$PARTS_FILE.next" "$PARTS_FILE"
fi

# generationConfig (small, fits in argv)
UPPER_BG=$(echo "$BACKGROUND" | tr 'a-z' 'A-Z')
case "$TASK" in upscale) UPPER_TASK=UPSCALE ;; svg) UPPER_TASK=SVG_LAYERING ;; *) UPPER_TASK="" ;; esac
[[ "$ASPECT_SET" == true ]] || ASPECT=""
GEN_CONFIG=$(jq -n \
  --arg aspect "$ASPECT" \
  --arg size "$SIZE" \
  --arg bg "$UPPER_BG" \
  --arg task "$UPPER_TASK" \
  '{responseModalities: ["IMAGE"],
    imageConfig: ({imageSize: $size}
      + (if $aspect != "" then {aspectRatio: $aspect} else {} end)
      + (if $bg != "" then {background: $bg} else {} end)
      + (if $task != "" then {task: $task} else {} end))}')

if [[ "$MODEL" == gemini-3.1-flash-image || "$MODEL" == gemini-3.1-flash-lite-image ]]; then
  [[ -z "$THINKING" ]] && THINKING="minimal"
fi
if [[ -n "$THINKING" && "$TASK" != "upscale" ]] || [[ "$INCLUDE_THOUGHTS" == true ]]; then
  GEN_CONFIG=$(jq \
    --arg level "$THINKING" \
    --argjson include "$INCLUDE_THOUGHTS" \
    '. + {thinkingConfig: ((if $level != "" then {thinkingLevel: $level} else {} end) + {includeThoughts: $include})}' <<<"$GEN_CONFIG")
fi

jq -n \
  --slurpfile parts "$PARTS_FILE" \
  --argjson genCfg "$GEN_CONFIG" \
  '{contents: [{parts: $parts[0]}], generationConfig: $genCfg}' \
  > "$BODY_FILE"

if [[ "$SEARCH" == "true" ]]; then
  jq '. + {tools: [{google_search: {}}]}' < "$BODY_FILE" > "$BODY_FILE.next" && mv "$BODY_FILE.next" "$BODY_FILE"
fi

# GEMINI_IMAGE_API_BASE is a test hook (a local fake API); leave it unset in real use - it decides where the key is sent
ENDPOINT="${GEMINI_IMAGE_API_BASE:-https://generativelanguage.googleapis.com}/v1beta/models/${MODEL}:generateContent"

echo "▸ POST $ENDPOINT" >&2
echo "  model=$MODEL aspect=${ASPECT:-auto} size=$SIZE refs=${#REFS[@]} thinking=${THINKING:-default} search=$SEARCH${BACKGROUND:+ background=$BACKGROUND}${TASK:+ task=$TASK}${MASK:+ mask=yes}" >&2

# Layers, 4K/8K and SVG can take minutes; Google says to allow 300 s or more.
curl -sS --max-time 600 -X POST "$ENDPOINT" \
  -H "x-goog-api-key: $GEMINI_IMAGE_API_KEY" \
  -H "Content-Type: application/json" \
  --data-binary "@$BODY_FILE" > "$RESP_FILE"

if jq -e '.error' < "$RESP_FILE" >/dev/null 2>&1; then
  echo "API error:" >&2
  jq '.error' < "$RESP_FILE" >&2
  exit 1
fi

# Every non-thought image part, in order. REST returns camelCase (inlineData/mimeType);
# the SDK uses snake_case. Accept both.
jq -c '
  [ .candidates[0].content.parts[]?
    | select((.thought // false) | not)
    | (.inlineData // .inline_data) as $d
    | select($d != null)
    | { mime: ($d.mimeType // $d.mime_type), data: $d.data }
    | select(.mime | startswith("image/"))
  ]' < "$RESP_FILE" > "$TMPDIR_REQ/images.json"
COUNT=$(jq 'length' < "$TMPDIR_REQ/images.json")

if [[ "$COUNT" -eq 0 ]]; then
  echo "Error: no image in response" >&2
  jq '.candidates[0] // .' < "$RESP_FILE" >&2
  exit 1
fi

ext_for() {
  case "$1" in
    image/png) echo png ;; image/jpeg) echo jpg ;; image/webp) echo webp ;; image/svg+xml) echo svg ;; *) echo "" ;;
  esac
}
BASE="${OUTPUT%.*}"
FIRST_OUT=""
N_MAIN=0
for ((i=0; i<COUNT; i++)); do
  MIME_OUT=$(jq -r ".[$i].mime" < "$TMPDIR_REQ/images.json")
  EXT_WANT=$(ext_for "$MIME_OUT")
  if [[ "$TASK" == "svg" && "$MIME_OUT" != "image/svg+xml" ]]; then
    OUT="${BASE}-preview.${EXT_WANT:-png}"        # the flattened preview of a layered SVG
  else
    N_MAIN=$((N_MAIN + 1))
    if [[ $N_MAIN -eq 1 ]]; then
      OUT="$OUTPUT"
      if [[ -n "$EXT_WANT" && "${OUTPUT##*.}" != "$EXT_WANT" ]]; then
        OUT="${BASE}.${EXT_WANT}"
        echo "ℹ API returned $MIME_OUT; saving as $OUT instead of $OUTPUT" >&2
      fi
      FIRST_OUT="$OUT"
    else
      OUT="${BASE}-${N_MAIN}.${EXT_WANT:-${OUTPUT##*.}}"   # layers 2..N, or extra images
    fi
  fi
  jq -r ".[$i].data" < "$TMPDIR_REQ/images.json" | base64 --decode > "$OUT"
  echo "✓ saved: $OUT ($MIME_OUT)" >&2
done
[[ -z "$FIRST_OUT" ]] && FIRST_OUT="$OUT"

# Tokens and cost. Nano Banana 3 / 2.1 rates: image output $30/1M, text and thinking output $7.50/1M,
# input $1.50/1M. Other models print tokens only.
jq -r --argjson secs "$(( $(date +%s) - START ))" --arg model "$MODEL" '
  (.usageMetadata // {}) as $u
  | ([$u.candidatesTokensDetails[]? | select(.modality == "IMAGE") | .tokenCount] | add // 0) as $img
  | (($u.candidatesTokenCount // 0) - $img + ($u.thoughtsTokenCount // 0)) as $txt
  | ($u.promptTokenCount // 0) as $in
  | "  \($secs)s · image_tokens=\($img) · thinking+text_tokens=\($txt) · input_tokens=\($in)"
    + (if ($model | test("^gemini-nano-banana-(3|2\\.1)$"))
       then " · cost≈$\((($img*30 + $txt*7.5 + $in*1.5) / 1000000 * 1000 | round) / 1000)"
       else "" end)' < "$RESP_FILE" >&2

if [[ "$INCLUDE_THOUGHTS" == "true" ]]; then
  THOUGHTS=$(jq -r '.candidates[0].content.parts[] | select(.text? and .thought? == true) | .text' < "$RESP_FILE" 2>/dev/null || true)
  if [[ -n "$THOUGHTS" ]]; then
    echo "─── thoughts ───" >&2
    echo "$THOUGHTS" >&2
    echo "────────────────" >&2
  fi
fi

echo "$FIRST_OUT"
