#!/usr/bin/env bash
# ABOUTME: Generates or edits images using xAI Grok Image API.
# ABOUTME: Posts to /v1/images/generations for generation and /v1/images/edits for editing.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/display.sh"
source "${SCRIPT_DIR}/retry.sh"
source "${SCRIPT_DIR}/input-images.sh"
source "${SCRIPT_DIR}/output-image.sh"
source "${SCRIPT_DIR}/model-fallback.sh"
source "${SCRIPT_DIR}/aspect-ratios.sh"

readonly PROVIDER_NAME="xai"

usage() {
  cat <<EOF
Usage: $(basename "$0") --mode <generate|edit> --prompt <text> --output <path> [options]

Options:
  --mode          generate or edit (required)
  --prompt        Text prompt describing the image (required)
  --output        Output file path (required)
  --input-image   Input image path for edit mode (required for edit, repeatable, max 5)
  --aspect-ratio  Aspect ratio (default: none — model picks); one the model does not draw
                  is refused before the request
                  1:1, 16:9, 9:16, 4:3, 3:4, 3:2, 2:3, 2:1, 1:2,
                  19.5:9, 9:19.5, 20:9, 9:20, 21:9, 5:2, auto
                  Note: single-image edits ignore aspect_ratio (output matches input)
  --resolution    Output resolution: 1k or 2k (LOWERCASE required)
  --size-tier     Size tier run-all.sh hands every provider: 1K, 2K or 4K; sent as
                  --resolution, which wins when both are given
  --quality       low, medium or auto (grok-imagine-image-2.0 only; omitted means auto,
                  which the API serves as low for generation and medium for edits)
  --model         xAI model (default: grok-imagine-image-2.0)
                  Alternative: grok-imagine-image (standard)

Environment:
  XAI_API_KEY         xAI API key (or GROK_API_KEY)
  XAI_IMAGE_MODEL     Override default model
EOF
  exit 1
}

MODE=""
PROMPT=""
OUTPUT=""
INPUT_IMAGES=()
ASPECT_RATIO=""
RESOLUTION=""
SIZE_TIER=""
QUALITY=""
MODEL="${XAI_IMAGE_MODEL:-grok-imagine-image-2.0}"
FALLBACK_MODEL=$(model_fallback_for_default "$PROVIDER_NAME")

PROVIDER_EXTRAS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="$2"; shift 2 ;;
    --prompt) PROMPT="$2"; shift 2 ;;
    --output) OUTPUT="$2"; shift 2 ;;
    --input-image) INPUT_IMAGES+=("$2"); shift 2 ;;
    --aspect-ratio) ASPECT_RATIO="$2"; shift 2 ;;
    --resolution) PROVIDER_EXTRAS+=("$1" "$2"); RESOLUTION="$2"; shift 2 ;;
    --size-tier) SIZE_TIER="$2"; shift 2 ;;
    --quality) PROVIDER_EXTRAS+=("$1" "$2"); QUALITY="$2"; shift 2 ;;
    --model) PROVIDER_EXTRAS+=("$1" "$2"); MODEL="$2"; FALLBACK_MODEL=""; shift 2 ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

if [[ -n "$SIZE_TIER" ]]; then
  case "$SIZE_TIER" in
    1K|2K|4K) ;;
    *) echo "Error: --size-tier must be 1K, 2K or 4K, got '${SIZE_TIER}'" >&2; exit 1 ;;
  esac
  if [[ -z "$RESOLUTION" ]]; then
    case "$SIZE_TIER" in
      1K) RESOLUTION=1k ;;
      2K) RESOLUTION=2k ;;
      4K) RESOLUTION=2k; echo "xAI draws at most 2k; drawing 2k for the 4K size tier" >&2 ;;
    esac
  fi
fi

if [[ -n "$RESOLUTION" ]]; then
  case "$RESOLUTION" in
    1k|2k) ;;
    *) echo "Error: --resolution must be '1k' or '2k' (lowercase required)" >&2; exit 1 ;;
  esac
fi

if [[ -n "$QUALITY" ]]; then
  case "$QUALITY" in
    low|medium|auto) ;;
    *) echo "Error: --quality must be 'low', 'medium' or 'auto'" >&2; exit 1 ;;
  esac
fi

if [[ -z "$MODE" || -z "$PROMPT" || -z "$OUTPUT" ]]; then
  echo "Error: --mode, --prompt, and --output are required" >&2
  usage
fi

if [[ "$MODE" == "edit" && ${#INPUT_IMAGES[@]} -eq 0 ]]; then
  echo "Error: --input-image is required for edit mode" >&2
  usage
fi

if [[ ${#INPUT_IMAGES[@]} -gt 5 ]]; then
  echo "Error: at most 5 input images supported for xai" >&2
  exit 1
fi

XAI_API_KEY="${XAI_API_KEY:-${GROK_API_KEY:-}}"
if [[ -z "$XAI_API_KEY" ]]; then
  echo "Error: XAI_API_KEY or GROK_API_KEY environment variable is not set" >&2
  exit 1
fi

refuse_existing_output "$OUTPUT"
# The gallery needs the original paths before the request takes private copies.
GALLERY_INPUTS=(${INPUT_IMAGES[@]+"${INPUT_IMAGES[@]}"})
snapshot_input_images

OUTPUT_DIR=$(dirname "$OUTPUT")
if [[ ! -d "$OUTPUT_DIR" ]]; then
  mkdir -p "$OUTPUT_DIR"
fi

# check_request_fits <model> — exits 1 naming the ratios <model> draws when it does not draw the
# asked one. Run for the model the request goes to first, and for a fallback before it is sent.
check_request_fits() {
  [[ -z "$ASPECT_RATIO" ]] || check_aspect_ratio "$1" "$ASPECT_RATIO" "$(xai_aspect_ratios "$1")"
}

use_remembered_fallback
check_request_fits "$MODEL"
# xAI draws a single-image edit at the input image's shape, whatever aspect_ratio asks.
if [[ -n "$ASPECT_RATIO" && "$MODE" == edit && ${#INPUT_IMAGES[@]} -eq 1 ]]; then
  echo "xAI keeps the input image's shape on a single-image edit, so it ignores aspect ratio ${ASPECT_RATIO}" >&2
fi
echo "Calling xAI API (model: ${MODEL}, mode: ${MODE})..." >&2
display_pane_begin "$PROVIDER_NAME" "$MODEL" "$PROMPT" "$OUTPUT"

# Build request body. Generation posts to /v1/images/generations; edit mode switches the
# target to /v1/images/edits below and attaches source images as an images[] array. The model
# is added by send_request, so a fallback reuses the body.
REQUEST_BODY=$(jq -n \
  --arg prompt "$PROMPT" \
  '{
    "prompt": $prompt,
    "n": 1,
    "response_format": "b64_json"
  }')

if [[ -n "$ASPECT_RATIO" ]]; then
  REQUEST_BODY=$(echo "$REQUEST_BODY" | jq --arg ar "$ASPECT_RATIO" '. + {"aspect_ratio": $ar}')
fi

if [[ -n "$RESOLUTION" ]]; then
  REQUEST_BODY=$(echo "$REQUEST_BODY" | jq --arg res "$RESOLUTION" '. + {"resolution": $res}')
fi

if [[ -n "$QUALITY" ]]; then
  REQUEST_BODY=$(echo "$REQUEST_BODY" | jq --arg q "$QUALITY" '. + {"quality": $q}')
fi

API_URL="https://api.x.ai/v1/images/generations"

if [[ "$MODE" == "edit" && ${#INPUT_IMAGES[@]} -gt 0 ]]; then
  API_URL="https://api.x.ai/v1/images/edits"
  REQUEST_BODY=$(echo "$REQUEST_BODY" | jq '. + {"images": []}')
  for i in "${!INPUT_IMAGES[@]}"; do
    # A normal image's base64 exceeds ARG_MAX, so it reaches jq through --rawfile
    # instead of an argument. This jq reads REQUEST_BODY on stdin, so the base64 needs
    # its own file; the data: prefix is small enough to stay an argument.
    image_b64_file=$(mktemp -p "$tmpdir")
    base64 < "${INPUT_IMAGES[$i]}" | tr -d '\n' > "$image_b64_file"
    REQUEST_BODY=$(echo "$REQUEST_BODY" \
      | jq --arg prefix "data:${INPUT_MIMES[$i]};base64," --rawfile b64 "$image_b64_file" \
      '.images += [{"type": "image_url", "url": ($prefix + $b64)}]')
  done
fi

# send_request <model> — posts the body with this model first in it and prints curl_with_retry's
# body and status. The body embeds the base64 image in edit mode, so it is streamed to curl on
# stdin (--data-binary @-) instead of passed as -d, which would exceed ARG_MAX.
send_request() {
  printf '%s' "$REQUEST_BODY" | jq --arg model "$1" '{"model": $model} + .' \
    | curl_with_retry -s -w "\n%{http_code}" \
      -X POST "${API_URL}" \
      -H "Content-Type: application/json" \
      -H "Authorization: Bearer ${XAI_API_KEY}" \
      --data-binary @-
}

request_with_model_fallback send_request check_request_fits

HTTP_CODE=$(echo "$RESPONSE" | tail -1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [[ "$HTTP_CODE" != "200" ]]; then
  api_msg=$(echo "$BODY" | jq -r '.error.message // .' 2>/dev/null || echo "$BODY")
  provider_die "xAI API returned HTTP ${HTTP_CODE}: ${api_msg}"
fi

IMAGE_DATA=$(echo "$BODY" | jq -r '.data[0].b64_json')

if [[ -z "$IMAGE_DATA" || "$IMAGE_DATA" == "null" ]]; then
  provider_die "No image data in response: $(echo "$BODY" | jq -c '.' 2>/dev/null || echo "$BODY")"
fi

save_image "$OUTPUT" <<< "$IMAGE_DATA"

REVISED_PROMPT=$(echo "$BODY" | jq -r '.data[0].revised_prompt // empty')

# The API picks the encoding (grok-imagine-image-2.0 answers with JPEG), and the file keeps
# the caller's name, so the format is read from the saved bytes.
SAVED_FORMAT=$(file --mime-type -b "$OUTPUT" 2>/dev/null || echo "unknown")
echo "Image saved to: ${OUTPUT}" >&2
echo "Format: ${SAVED_FORMAT#image/}" >&2
if [[ -n "$REVISED_PROMPT" ]]; then
  echo "Revised prompt: ${REVISED_PROMPT}" >&2
fi

provider_finish "$OUTPUT" "$(echo "$BODY" | jq -c '.usage // null')"

echo "$OUTPUT"
