#!/usr/bin/env bash
# ABOUTME: Generates or edits images using Google Gemini API.
# ABOUTME: Supports text-to-image and image editing via generateContent endpoint.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/display.sh"
source "${SCRIPT_DIR}/retry.sh"
source "${SCRIPT_DIR}/input-images.sh"
source "${SCRIPT_DIR}/output-image.sh"
source "${SCRIPT_DIR}/model-fallback.sh"
source "${SCRIPT_DIR}/aspect-ratios.sh"

readonly PROVIDER_NAME="gemini"

usage() {
  cat <<EOF
Usage: $(basename "$0") --mode <generate|edit> --prompt <text> --output <path> [options]

Options:
  --mode              generate or edit (required)
  --prompt            Text prompt describing the image (required)
  --output            Output file path (required)
  --input-image       Input image path for edit mode (required for edit, repeatable)
  --aspect-ratio      Aspect ratio (default: 1:1); one the model does not draw is refused
                      before the request
                      Standard: 1:1, 16:9, 9:16, 4:3, 3:4, 3:2, 2:3, 4:5, 5:4, 21:9
                      Extreme (Nano Banana 3 and 2 models only): 1:4, 4:1, 1:8, 8:1
  --image-size        Output resolution: 512, 1K, 2K, 4K (UPPERCASE required)
                      512 requires gemini-3.1-flash-image (Pro supports 1K/2K/4K);
                      gemini-2.5-flash-image takes none and is refused one before the request
  --size-tier         Size tier run-all.sh hands every provider: 1K, 2K or 4K; sent as
                      --image-size, which wins when both are given
  --thinking-level    Thinking level: minimal, High (default: minimal)
  --image-only        Return only image, no text description (responseModalities: IMAGE)
  --search-grounding  Enable Google Search grounding (tools: google_search)
  --model             Gemini model (default: gemini-nano-banana-3)
                      For 512px output, use gemini-3.1-flash-image instead.

Environment:
  GEMINI_API_KEY          Google AI API key (required)
  GEMINI_IMAGE_MODEL      Override default model
EOF
  exit 1
}

MODE=""
PROMPT=""
OUTPUT=""
INPUT_IMAGES=()
ASPECT_RATIO=""
IMAGE_SIZE=""
SIZE_TIER=""
THINKING_LEVEL=""
IMAGE_ONLY=""
SEARCH_GROUNDING=""
MODEL="${GEMINI_IMAGE_MODEL:-gemini-nano-banana-3}"
FALLBACK_MODEL=$(model_fallback_for_default "$PROVIDER_NAME")

PROVIDER_EXTRAS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --mode) MODE="$2"; shift 2 ;;
    --prompt) PROMPT="$2"; shift 2 ;;
    --output) OUTPUT="$2"; shift 2 ;;
    --input-image) INPUT_IMAGES+=("$2"); shift 2 ;;
    --aspect-ratio) ASPECT_RATIO="$2"; shift 2 ;;
    --image-size) PROVIDER_EXTRAS+=("$1" "$2"); IMAGE_SIZE="$2"; shift 2 ;;
    --size-tier) SIZE_TIER="$2"; shift 2 ;;
    --thinking-level) PROVIDER_EXTRAS+=("$1" "$2"); THINKING_LEVEL="$2"; shift 2 ;;
    --image-only) PROVIDER_EXTRAS+=("$1"); IMAGE_ONLY=1; shift ;;
    --search-grounding) PROVIDER_EXTRAS+=("$1"); SEARCH_GROUNDING=1; shift ;;
    --model) PROVIDER_EXTRAS+=("$1" "$2"); MODEL="$2"; FALLBACK_MODEL=""; shift 2 ;;
    *) echo "Unknown option: $1" >&2; usage ;;
  esac
done

if [[ -n "$SIZE_TIER" ]]; then
  case "$SIZE_TIER" in
    1K|2K|4K) ;;
    *) echo "Error: --size-tier must be 1K, 2K or 4K, got '${SIZE_TIER}'" >&2; exit 1 ;;
  esac
  IMAGE_SIZE="${IMAGE_SIZE:-$SIZE_TIER}"
fi

if [[ -n "$IMAGE_SIZE" ]]; then
  case "$IMAGE_SIZE" in
    512|1K|2K|4K) ;;
    *) echo "Error: --image-size must be one of 512, 1K, 2K, 4K (uppercase required)" >&2; exit 1 ;;
  esac
fi

if [[ -n "$THINKING_LEVEL" ]]; then
  case "$THINKING_LEVEL" in
    minimal|High) ;;
    *) echo "Error: --thinking-level must be 'minimal' or 'High' (capital H)" >&2; exit 1 ;;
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

if [[ ${#INPUT_IMAGES[@]} -gt 14 ]]; then
  echo "Error: at most 14 input images supported for gemini" >&2
  exit 1
fi

if [[ -z "${GEMINI_API_KEY:-}" ]]; then
  echo "Error: GEMINI_API_KEY environment variable is not set" >&2
  exit 1
fi

refuse_existing_output "$OUTPUT"
# The gallery needs the original paths before the request takes private copies.
GALLERY_INPUTS=(${INPUT_IMAGES[@]+"${INPUT_IMAGES[@]}"})
snapshot_input_images

build_request_body() {
  local parts="[]"

  if [[ ${#INPUT_IMAGES[@]} -gt 0 ]]; then
    local i img_b64_file
    for i in "${!INPUT_IMAGES[@]}"; do
      # The base64 image is streamed into jq via --rawfile rather than passed as an
      # argument: a normal image exceeds ARG_MAX (1 MB on macOS) and jq would die with
      # "argument list too long". The growing parts JSON travels on stdin (as jq's main
      # input) rather than --argjson, for the same reason.
      img_b64_file=$(mktemp -p "$tmpdir")
      base64 < "${INPUT_IMAGES[$i]}" | tr -d '\n' > "$img_b64_file"
      parts=$(echo "$parts" | jq --arg mime "${INPUT_MIMES[$i]}" --rawfile data "$img_b64_file" \
        '. + [{"inlineData": {"mimeType": $mime, "data": $data}}]')
    done
  fi

  parts=$(echo "$parts" | jq --arg prompt "$PROMPT" '. + [{"text": $prompt}]')

  local modalities='["TEXT", "IMAGE"]'
  if [[ -n "$IMAGE_ONLY" ]]; then
    modalities='["IMAGE"]'
  fi

  local image_config
  image_config=$(jq -n --arg aspect "${ASPECT_RATIO:-1:1}" '{"aspectRatio": $aspect}')
  if [[ -n "$IMAGE_SIZE" ]]; then
    image_config=$(echo "$image_config" | jq --arg size "$IMAGE_SIZE" '. + {"imageSize": $size}')
  fi

  local gen_config
  gen_config=$(jq -n \
    --argjson modalities "$modalities" \
    --argjson imageConfig "$image_config" \
    '{"responseModalities": $modalities, "imageConfig": $imageConfig}')

  if [[ -n "$THINKING_LEVEL" ]]; then
    gen_config=$(echo "$gen_config" | jq --arg level "$THINKING_LEVEL" \
      '. + {"thinkingConfig": {"thinkingLevel": $level}}')
  fi

  # parts can hold a multi-megabyte base64 image, so it enters jq on stdin as the main
  # input rather than as --argjson, which would exceed ARG_MAX.
  local request
  request=$(echo "$parts" | jq \
    --argjson gen "$gen_config" \
    '{"contents": [{"parts": .}], "generationConfig": $gen}')

  if [[ -n "$SEARCH_GROUNDING" ]]; then
    request=$(echo "$request" | jq '. + {"tools": [{"google_search": {}}]}')
  fi

  echo "$request"
}

REQUEST_BODY=$(build_request_body)

# check_request_fits <model> — exits 1 naming the ratios <model> draws when it does not draw the
# asked one, or when it takes no image size and one is asked. Run for the model the request goes to
# first, and for a fallback before it is sent.
check_request_fits() {
  [[ -z "$ASPECT_RATIO" ]] || check_aspect_ratio "$1" "$ASPECT_RATIO" "$(gemini_aspect_ratios "$1")"
  [[ -z "$IMAGE_SIZE" ]] || check_gemini_image_size "$1" "$IMAGE_SIZE"
}

use_remembered_fallback
check_request_fits "$MODEL"
echo "Calling Gemini API (model: ${MODEL}, mode: ${MODE})..." >&2
display_pane_begin "$PROVIDER_NAME" "$MODEL" "$PROMPT" "$OUTPUT"

# send_request <model> — posts the body to this model's URL, which is where gemini takes the
# model, and prints curl_with_retry's body and status. The body embeds the base64 image in edit
# mode, so it is streamed to curl on stdin (--data-binary @-) instead of passed as -d, which
# would exceed ARG_MAX.
send_request() {
  printf '%s' "$REQUEST_BODY" | curl_with_retry -s -w "\n%{http_code}" \
    -X POST "https://generativelanguage.googleapis.com/v1beta/models/${1}:generateContent" \
    -H "Content-Type: application/json" \
    -H "x-goog-api-key: ${GEMINI_API_KEY}" \
    --data-binary @-
}

request_with_model_fallback send_request check_request_fits

HTTP_CODE=$(echo "$RESPONSE" | tail -1)
BODY=$(echo "$RESPONSE" | sed '$d')

if [[ "$HTTP_CODE" != "200" ]]; then
  api_msg=$(echo "$BODY" | jq -r '.error.message // .' 2>/dev/null || echo "$BODY")
  provider_die "Gemini API returned HTTP ${HTTP_CODE}: ${api_msg}"
fi

IMAGE_DATA=$(echo "$BODY" | jq -r '
  .candidates[0].content.parts[]
  | select(.inlineData != null)
  | .inlineData.data' | head -1)

if [[ -z "$IMAGE_DATA" || "$IMAGE_DATA" == "null" ]]; then
  TEXT_RESPONSE=$(echo "$BODY" | jq -r '.candidates[0].content.parts[] | select(.text != null) | .text' 2>/dev/null || true)
  if [[ -n "$TEXT_RESPONSE" ]]; then
    provider_die "No image data in response. Model said: ${TEXT_RESPONSE}"
  fi
  provider_die "No image data in response"
fi

MIME_TYPE=$(echo "$BODY" | jq -r '
  .candidates[0].content.parts[]
  | select(.inlineData != null)
  | .inlineData.mimeType' | head -1)

OUTPUT_DIR=$(dirname "$OUTPUT")
if [[ ! -d "$OUTPUT_DIR" ]]; then
  mkdir -p "$OUTPUT_DIR"
fi

save_image "$OUTPUT" <<< "$IMAGE_DATA"

TEXT_RESPONSE=$(echo "$BODY" | jq -r '
  .candidates[0].content.parts[]
  | select(.text != null)
  | .text' 2>/dev/null | head -1 || true)

echo "Image saved to: ${OUTPUT}" >&2
echo "Format: ${MIME_TYPE}" >&2
if [[ -n "$TEXT_RESPONSE" && "$TEXT_RESPONSE" != "null" ]]; then
  echo "Description: ${TEXT_RESPONSE}" >&2
fi

provider_finish "$OUTPUT" "$(echo "$BODY" | jq -c '.usageMetadata // null')"

echo "$OUTPUT"
