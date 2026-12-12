# ABOUTME: Bats tests for a frame's cost: the price table, what the gallery makes of a provider's
# ABOUTME: usage record, and the record each provider script writes. No real API calls are made.

setup() {
  load test_helper
  GALLERY_PY="${PLUGIN_ROOT}/scripts/gallery-server.py"
  PRICES="${PLUGIN_ROOT}/scripts/image-prices.json"
}

# cost_of <provider> <model> <usage json> — what the gallery makes of a cost record holding this
# model and usage, priced with the repo's table, as JSON with sorted keys.
cost_of() {
  command -v python3 >/dev/null 2>&1 || skip "needs python3"
  python3 -c 'import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("gallery", sys.argv[1])
gallery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gallery)
text = json.dumps({"model": sys.argv[3], "image": "/out/picture.png", "usage": json.loads(sys.argv[4])})
print(json.dumps(gallery.frame_cost(sys.argv[2], gallery.parse_cost_record(text), gallery.PRICES), sort_keys=True))' \
    "$GALLERY_PY" "$@"
}

# assert_cost <expected json> <provider> <model> <usage json>
assert_cost() {
  local expected="$1"
  shift
  run cost_of "$@"
  assert_status 0
  [[ "$output" == "$expected" ]] || {
    echo "Expected: $expected"; echo "Actual:   $output"; return 1; }
}

# gemini_image <tokens> — Gemini usageMetadata for an answer that holds one image of this many tokens.
gemini_image() {
  printf '{"candidatesTokenCount":%s,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":%s}]}' "$1" "$1"
}

@test "cost: a gemini-nano-banana-3 image at 1K, 2K and 4K costs what the pricing page gives per image" {
  # The page: 1,120 tokens and $0.0336 at 1K, 1,680 and $0.0504 at 2K, 3,780 and $0.113 at 4K, the
  # last rounded from 3,780 x $30 per million.
  assert_cost '{"basis": "estimated", "usd": 0.0336}' gemini gemini-nano-banana-3 "$(gemini_image 1120)"
  assert_cost '{"basis": "estimated", "usd": 0.0504}' gemini gemini-nano-banana-3 "$(gemini_image 1680)"
  assert_cost '{"basis": "estimated", "usd": 0.1134}' gemini gemini-nano-banana-3 "$(gemini_image 3780)"
}

@test "cost: each other gemini image model's image costs what the pricing page gives per image" {
  # The page's figures, unrounded: 747 tokens at $60 per million is the $0.045 it gives for a 0.5K
  # image, 1,120 at $120 its $0.134, and 1,290 at $30 its $0.039.
  assert_cost '{"basis": "estimated", "usd": 0.0336}' gemini gemini-nano-banana-2.1 "$(gemini_image 1120)"
  assert_cost '{"basis": "estimated", "usd": 0.04482}' gemini gemini-3.1-flash-image "$(gemini_image 747)"
  assert_cost '{"basis": "estimated", "usd": 0.0336}' gemini gemini-3.1-flash-lite-image "$(gemini_image 1120)"
  assert_cost '{"basis": "estimated", "usd": 0.1344}' gemini gemini-3-pro-image "$(gemini_image 1120)"
  assert_cost '{"basis": "estimated", "usd": 0.24}' gemini gemini-3-pro-image "$(gemini_image 2000)"
  assert_cost '{"basis": "estimated", "usd": 0.0387}' gemini gemini-2.5-flash-image "$(gemini_image 1290)"
}

@test "cost: a gemini estimate adds the prompt, the text the model wrote and its thoughts" {
  # 12 x 1.50 + 3,780 x 30 + (30 + 200) x 7.50 = 18 + 113,400 + 1,725 = 115,143 millionths of a dollar.
  assert_cost '{"basis": "estimated", "usd": 0.115143}' gemini gemini-nano-banana-3 \
    '{"promptTokenCount":12,"promptTokensDetails":[{"modality":"TEXT","tokenCount":12}],"candidatesTokenCount":3810,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":3780},{"modality":"TEXT","tokenCount":30}],"thoughtsTokenCount":200,"totalTokenCount":4022}'
}

@test "cost: an estimate rounds to the millionth of a dollar, a half rounding up" {
  # 3 x 1.50 + 1,120 x 30 = 33,604.5 millionths.
  assert_cost '{"basis": "estimated", "usd": 0.033605}' gemini gemini-nano-banana-3 \
    '{"promptTokenCount":3,"candidatesTokenCount":1120,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":1120}]}'
}

@test "cost: an openai generation is priced by its text input and image output tokens" {
  # 50 x 5 + 4,160 x 30 = 125,050 millionths.
  assert_cost '{"basis": "estimated", "usd": 0.12505}' openai gpt-image-2 \
    '{"input_tokens":50,"input_tokens_details":{"text_tokens":50,"image_tokens":0},"output_tokens":4160,"output_tokens_details":{"image_tokens":4160,"text_tokens":0},"total_tokens":4210}'
}

@test "cost: an openai edit adds its input image tokens" {
  # 40 x 5 + 1,000 x 8 + 1,056 x 30 = 39,880 millionths.
  assert_cost '{"basis": "estimated", "usd": 0.03988}' openai gpt-image-2.6-sunburst \
    '{"input_tokens":1040,"input_tokens_details":{"text_tokens":40,"image_tokens":1000},"output_tokens":1056,"output_tokens_details":{"image_tokens":1056,"text_tokens":0},"total_tokens":2096}'
}

@test "cost: openai output tokens with no breakdown are priced as image tokens, the only output these models are priced for" {
  # 50 x 5 + 1,056 x 30 = 31,930 millionths.
  assert_cost '{"basis": "estimated", "usd": 0.03193}' openai gpt-image-2.5-flare \
    '{"input_tokens":50,"input_tokens_details":{"text_tokens":50,"image_tokens":0},"output_tokens":1056,"total_tokens":1106}'
}

@test "cost: a model missing from the price table gets no estimate, saying so" {
  assert_cost '{"basis": "none", "reason": "no price for gemini model gemini-9-image in scripts/image-prices.json", "usd": null}' \
    gemini gemini-9-image "$(gemini_image 1120)"
  assert_cost '{"basis": "none", "reason": "no price for openai model gpt-image-9 in scripts/image-prices.json", "usd": null}' \
    openai gpt-image-9 '{"input_tokens":50,"input_tokens_details":{"text_tokens":50,"image_tokens":0},"output_tokens":1056}'
}

@test "cost: usage the estimate cannot read gets no estimate, saying why" {
  assert_cost '{"basis": "none", "reason": "the response reported no usage", "usd": null}' openai gpt-image-2 'null'
  assert_cost '{"basis": "none", "reason": "the response'"'"'s usage has no input_tokens_details", "usd": null}' openai gpt-image-2 \
    '{"input_tokens":50,"output_tokens":1056}'
  assert_cost '{"basis": "none", "reason": "scripts/image-prices.json has no openai price for gpt-image-2'"'"'s output_text tokens", "usd": null}' \
    openai gpt-image-2 \
    '{"input_tokens":50,"input_tokens_details":{"text_tokens":50,"image_tokens":0},"output_tokens":1068,"output_tokens_details":{"image_tokens":1056,"text_tokens":12}}'
  assert_cost '{"basis": "none", "reason": "the response reported no usageMetadata", "usd": null}' gemini gemini-nano-banana-3 'null'
  assert_cost '{"basis": "none", "reason": "the response'"'"'s usageMetadata does not split its 1150 candidate tokens by modality", "usd": null}' \
    gemini gemini-nano-banana-3 '{"promptTokenCount":12,"candidatesTokenCount":1150}'
  assert_cost '{"basis": "none", "reason": "the response'"'"'s usageMetadata counts AUDIO candidate tokens, which have no price here", "usd": null}' \
    gemini gemini-nano-banana-3 '{"candidatesTokenCount":1150,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":1120},{"modality":"AUDIO","tokenCount":30}]}'
  # Gemini leaves out a count of zero; a count given as null is no count at all.
  assert_cost '{"basis": "none", "reason": "the response'"'"'s usageMetadata gives no count of its input tokens", "usd": null}' \
    gemini gemini-nano-banana-3 '{"promptTokenCount":null,"candidatesTokenCount":1120,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":1120}]}'
  assert_cost '{"basis": "none", "reason": "the response'"'"'s usageMetadata gives no count of its output_image tokens", "usd": null}' \
    gemini gemini-nano-banana-3 '{"promptTokenCount":12,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":null}]}'
  assert_cost '{"basis": "none", "reason": "the response'"'"'s usageMetadata gives no count of its candidate tokens", "usd": null}' \
    gemini gemini-nano-banana-3 '{"promptTokenCount":12,"candidatesTokenCount":null}'
}

@test "cost: xai's reported cost in USD ticks becomes dollars" {
  # xAI's reference: one dollar is 10,000,000,000 ticks. Its edit example reports 220,000,000.
  assert_cost '{"basis": "reported", "usd": 0.022}' xai grok-imagine-image '{"cost_in_usd_ticks":220000000}'
  assert_cost '{"basis": "reported", "usd": 0.04}' xai grok-imagine-image-2.0 \
    '{"input_tokens":null,"input_tokens_details":null,"output_tokens":null,"total_tokens":null,"cost_in_usd_ticks":400000000}'
  assert_cost '{"basis": "none", "reason": "the response reported no cost", "usd": null}' xai grok-imagine-image-2.0 'null'
  assert_cost '{"basis": "none", "reason": "the response reported no cost", "usd": null}' xai grok-imagine-image-2.0 '{"cost_in_usd_ticks":null}'
}

@test "cost: openrouter's reported cost is the frame's cost" {
  assert_cost '{"basis": "reported", "usd": 0.04}' openrouter openai/gpt-image-2 \
    '{"completion_tokens":4175,"cost":0.04,"prompt_tokens":0,"total_tokens":4175}'
  assert_cost '{"basis": "reported", "usd": 0.000484}' openrouter google/gemini-nano-banana-3 \
    '{"prompt_tokens":10,"completion_tokens":1290,"cost":0.000484,"is_byok":false}'
  # A charge of zero, given with a sign, is still zero.
  assert_cost '{"basis": "reported", "usd": 0.0}' openrouter openai/gpt-image-2 '{"cost":-0.0}'
  assert_cost '{"basis": "none", "reason": "the response reported no cost", "usd": null}' openrouter openai/gpt-image-2 \
    '{"completion_tokens":4175,"prompt_tokens":0,"total_tokens":4175}'
  assert_cost '{"basis": "none", "reason": "the response reported no cost", "usd": null}' openrouter openai/gpt-image-2 'null'
}

@test "cost: every price in the table is a rate per million tokens with the page it came from and the day it was read" {
  run jq -r '[to_entries[] | .key as $provider | .value | to_entries[]
    | select((.value.usd_per_million_tokens | type) != "object"
        or ([.value.usd_per_million_tokens[] | select(type != "number" or . < 0)] | length) > 0
        or (.value.source | type) != "string" or (.value.source | startswith("https://") | not)
        or (.value.read | type) != "string" or (.value.read | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$") | not))
    | "\($provider) \(.key)"] | join(", ")' "$PRICES"
  assert_status 0
  [[ "$output" == "" ]] || { echo "Entries without rates, source or date: $output"; return 1; }
}

@test "cost: the default and fallback models of openai and gemini have prices" {
  local provider model
  for provider in openai gemini; do
    for model in "$(sed -n 's/^MODEL="${[A-Z_]*_IMAGE_MODEL:-\(.*\)}"$/\1/p' "${PLUGIN_ROOT}/scripts/${provider}.sh")" \
      "$(sed -n 's/^MODEL_FALLBACKS=.*'"${provider}"':\([^ "]*\).*/\1/p' "${PLUGIN_ROOT}/scripts/model-fallback.sh")"; do
      [[ -n "$model" ]] || { echo "Could not read a ${provider} model from the scripts"; return 1; }
      [[ "$(jq --arg p "$provider" --arg m "$model" '.[$p][$m] != null' "$PRICES")" == true ]] || {
        echo "No price for ${provider} model ${model}"; return 1; }
    done
  done
}

# read_costs <run dir> — each card's provider and cost as the gallery reads the run, as JSON.
read_costs() {
  command -v python3 >/dev/null 2>&1 || skip "needs python3"
  python3 -c 'import importlib.util, json, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("gallery", sys.argv[1])
gallery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gallery)
run = gallery.read_run(Path(sys.argv[2]), False)
print(json.dumps([[card["name"], card["cost"]] for card in run["providers"]], sort_keys=True))' "$GALLERY_PY" "$1"
}

# write_finished_run <dir> — a finished run in which openai and openrouter completed, gemini completed
# with /out/picture-gemini.png and xai failed.
write_finished_run() {
  mkdir -p "$1/costs"
  jq -n '{prompt: "a kettle", cwd: "/work/alpha", started_at: "2026-11-25T10:00:00Z",
    providers: ["openai", "gemini", "xai", "openrouter"]}' > "$1/meta.json"
  printf '%b' 'openai\tquerying\t\tgpt-image-2\t\nopenai\tcomplete\t900\tgpt-image-2\t/out/picture-openai.png\n' \
    'gemini\tquerying\t\tgemini-nano-banana-3\t\ngemini\tcomplete\t800\tgemini-nano-banana-3\t/out/picture-gemini.png\n' \
    'xai\tquerying\t\tgrok-imagine-image-2.0\t\nxai\terror\t\tgrok-imagine-image-2.0\t\n' \
    'openrouter\tquerying\t\topenai/gpt-image-2\t\nopenrouter\tcomplete\t700\topenai/gpt-image-2\t/out/picture-openrouter.png\n' \
    > "$1/status"
  touch "$1/.done"
}

@test "cost: a frame shows the cost its record gives for the image it shows, and a frame with no such record shows none" {
  local dir="${BATS_TEST_TMPDIR}/runs/20261125T100000Z-00000000a1"
  write_finished_run "$dir"
  printf '%s\n' '{"model":"gpt-image-2","image":"/out/picture-openai.png","usage":{"input_tokens":50,"input_tokens_details":{"text_tokens":50,"image_tokens":0},"output_tokens":4160,"output_tokens_details":{"image_tokens":4160,"text_tokens":0}}}' \
    > "$dir/costs/openai.json"
  # A record for an image the frame no longer shows, and one for a frame that failed.
  printf '%s\n' '{"model":"gemini-nano-banana-3","image":"/out/older-gemini.png","usage":{"candidatesTokenCount":1120,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":1120}]}}' \
    > "$dir/costs/gemini.json"
  printf '%s\n' '{"model":"grok-imagine-image-2.0","image":"/out/picture-xai.png","usage":{"cost_in_usd_ticks":400000000}}' \
    > "$dir/costs/xai.json"
  run read_costs "$dir"
  assert_status 0
  [[ "$output" == '[["openai", {"basis": "estimated", "usd": 0.12505}], ["gemini", null], ["xai", null], ["openrouter", null]]' ]] || {
    echo "$output"; return 1; }
}

@test "cost: a cost record that does not parse leaves its frame without a cost, says so on stderr, and the run still shows" {
  local dir="${BATS_TEST_TMPDIR}/runs/20261125T100000Z-00000000a1"
  write_finished_run "$dir"
  printf '%s\n' '{"model":"gpt-image-2","image":"/out/picture-openai.png"}' > "$dir/costs/openai.json"
  printf '%s\n' '[1]' > "$dir/costs/gemini.json"
  # A number whose exponent is past what Python's Decimal reads.
  printf '%s\n' '{"model":"openai/gpt-image-2","image":"/out/picture-openrouter.png","usage":{"cost":1e9999999999999999999}}' \
    > "$dir/costs/openrouter.json"
  read_costs "$dir" > "${BATS_TEST_TMPDIR}/stdout" 2> "${BATS_TEST_TMPDIR}/stderr"
  [[ "$(cat "${BATS_TEST_TMPDIR}/stdout")" == '[["openai", null], ["gemini", null], ["xai", null], ["openrouter", null]]' ]] || {
    cat "${BATS_TEST_TMPDIR}/stdout"; return 1; }
  [[ "$(cat "${BATS_TEST_TMPDIR}/stderr")" == "image gallery: run 20261125T100000Z-00000000a1's cost record for openai does not parse (it has no usage); its frame shows no cost
image gallery: run 20261125T100000Z-00000000a1's cost record for gemini does not parse (it holds [1], not an object); its frame shows no cost
image gallery: run 20261125T100000Z-00000000a1's cost record for openrouter does not parse (it holds a number too large or small to read); its frame shows no cost" ]] || {
    cat "${BATS_TEST_TMPDIR}/stderr"; return 1; }
}

@test "cost: a cost record whose usage holds a value of the wrong kind leaves its frame without a cost, says so on stderr, and the run still shows" {
  local dir="${BATS_TEST_TMPDIR}/runs/20261125T100000Z-00000000a1"
  write_finished_run "$dir"
  # A count past any a response means, a modality that is a list, and a charge given as text.
  printf '%s\n' '{"model":"gpt-image-2","image":"/out/picture-openai.png","usage":{"input_tokens":50,"input_tokens_details":{"text_tokens":50,"image_tokens":0},"output_tokens":10000000000000000000000000000000000000000}}' \
    > "$dir/costs/openai.json"
  printf '%s\n' '{"model":"gemini-nano-banana-3","image":"/out/picture-gemini.png","usage":{"candidatesTokenCount":1120,"candidatesTokensDetails":[{"modality":["IMAGE"],"tokenCount":1120}]}}' \
    > "$dir/costs/gemini.json"
  printf '%s\n' '{"model":"openai/gpt-image-2","image":"/out/picture-openrouter.png","usage":{"cost":"0.04"}}' \
    > "$dir/costs/openrouter.json"
  read_costs "$dir" > "${BATS_TEST_TMPDIR}/stdout" 2> "${BATS_TEST_TMPDIR}/stderr"
  [[ "$(cat "${BATS_TEST_TMPDIR}/stdout")" == '[["openai", null], ["gemini", null], ["xai", null], ["openrouter", null]]' ]] || {
    cat "${BATS_TEST_TMPDIR}/stdout" "${BATS_TEST_TMPDIR}/stderr"; return 1; }
  [[ "$(cat "${BATS_TEST_TMPDIR}/stderr")" == "image gallery: run 20261125T100000Z-00000000a1's cost record for openai does not parse (its usage's output_tokens is 10000000000000000000000000000000000000000, not a whole count); its frame shows no cost
image gallery: run 20261125T100000Z-00000000a1's cost record for gemini does not parse (its usage's candidatesTokensDetails[0].modality is a list, not a string); its frame shows no cost
image gallery: run 20261125T100000Z-00000000a1's cost record for openrouter does not parse (its usage's cost is \"0.04\", not a number of dollars); its frame shows no cost" ]] || {
    cat "${BATS_TEST_TMPDIR}/stderr"; return 1; }
}

@test "cost: a reported cost that is not a finite number of dollars of zero or more gets no cost, saying why" {
  # The snapshot is JSON, which has no Infinity: a cost past what a float holds would stop the page.
  local dir="${BATS_TEST_TMPDIR}/runs/20261125T100000Z-00000000a1" usd reason
  write_finished_run "$dir"
  for usd in 1e400 10000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000 1E+999999999 -0.04 -1e-400; do
    printf '{"model":"openai/gpt-image-2","image":"/out/picture-openrouter.png","usage":{"cost":%s}}\n' "$usd" \
      > "$dir/costs/openrouter.json"
    case "$usd" in
      -0.04) reason="the response reported a negative cost, -0.04 dollars" ;;
      # Below zero by less than any float holds, so its float is -0.0.
      -1e-400) reason="the response reported a negative cost, -1E-400 dollars" ;;
      *) reason="the response reported a cost too large to be a number of dollars" ;;
    esac
    run read_costs "$dir"
    assert_status 0
    [[ "$output" == '[["openai", null], ["gemini", null], ["xai", null], ["openrouter", {"basis": "none", "reason": "'"$reason"'", "usd": null}]]' ]] || {
      echo "cost $usd: $output"; return 1; }
  done
}

@test "cost: a cost record or error text that is not a regular file is never opened, so reading the run cannot block" {
  command -v python3 >/dev/null 2>&1 || skip "needs python3"
  local dir="${BATS_TEST_TMPDIR}/runs/20261125T100000Z-00000000a1"
  write_finished_run "$dir"
  mkdir -p "$dir/errors"
  # Opening a FIFO for reading waits for a writer, which never comes.
  mkfifo "$dir/costs/openai.json" "$dir/errors/xai.txt"
  # The timeout turns a read that blocks into a failure instead of a hung suite.
  timeout 20 python3 -c 'import importlib.util, json, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("gallery", sys.argv[1])
gallery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gallery)
run = gallery.read_run(Path(sys.argv[2]), False)
print(json.dumps([[card["name"], card["cost"], card["error"]] for card in run["providers"]]))' "$GALLERY_PY" "$dir" \
    > "${BATS_TEST_TMPDIR}/stdout" 2> "${BATS_TEST_TMPDIR}/stderr" || { echo "exit $?"; cat "${BATS_TEST_TMPDIR}/stderr"; return 1; }
  [[ "$(cat "${BATS_TEST_TMPDIR}/stdout")" == '[["openai", null, null], ["gemini", null, null], ["xai", null, ""], ["openrouter", null, null]]' ]] || {
    cat "${BATS_TEST_TMPDIR}/stdout"; return 1; }
  [[ "$(cat "${BATS_TEST_TMPDIR}/stderr")" == "image gallery: run 20261125T100000Z-00000000a1's cost record for openai does not parse (it is not a regular file); its frame shows no cost" ]] || {
    cat "${BATS_TEST_TMPDIR}/stderr"; return 1; }
}

# answer_with <json> — puts a curl first on PATH that answers every request HTTP 200 with this body,
# and gives the provider script a pane directory of this test's own to record into.
answer_with() {
  local stub="${BATS_TEST_TMPDIR}/stub"
  mkdir -p "$stub"
  printf '%s\n200\n' "$1" > "$stub/answer"
  cat > "$stub/curl" <<'STUB'
#!/bin/bash
cat "$(dirname "$0")/answer"
STUB
  chmod +x "$stub/curl"
  export PATH="$stub:$PATH"
  disable_display
  export XDG_CACHE_HOME="${BATS_TEST_TMPDIR}/cache"
  export DISPLAY_PANE_DIR="${BATS_TEST_TMPDIR}/pane"
  mkdir -p "$DISPLAY_PANE_DIR"
  OUT="${BATS_TEST_TMPDIR}/out/picture.png"
}

# assert_record <provider> <model> <usage json> — the provider's cost record names the saved image,
# the model and this usage, and no half-written record is left beside it.
assert_record() {
  local expected actual
  expected=$(jq -cnS --arg image "$OUT" --arg model "$2" --argjson usage "$3" '{image: $image, model: $model, usage: $usage}')
  actual=$(jq -cS . "$DISPLAY_PANE_DIR/costs/$1.json") || { ls -la "$DISPLAY_PANE_DIR"; return 1; }
  [[ "$actual" == "$expected" ]] || { echo "Expected: $expected"; echo "Actual:   $actual"; return 1; }
  [[ "$(ls -A "$DISPLAY_PANE_DIR/costs")" == "$1.json" ]] || { ls -la "$DISPLAY_PANE_DIR/costs"; return 1; }
}

@test "cost: openai.sh records its response's usage beside the image it saved" {
  local usage='{"input_tokens":5,"input_tokens_details":{"text_tokens":5,"image_tokens":0},"output_tokens":1056,"total_tokens":1061}'
  answer_with '{"created":1,"data":[{"b64_json":"ZmFrZQ=="}],"usage":'"$usage"'}'
  OPENAI_API_KEY="$DUMMY_OPENAI_KEY" run "${PLUGIN_ROOT}/scripts/openai.sh" --mode generate --prompt "a cat" --output "$OUT" --model gpt-image-2
  assert_status 0
  assert_record openai gpt-image-2 "$usage"
}

@test "cost: gemini.sh records its response's usageMetadata beside the image it saved" {
  local usage='{"promptTokenCount":4,"candidatesTokenCount":1120,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":1120}],"totalTokenCount":1124}'
  answer_with '{"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"image/png","data":"ZmFrZQ=="}}]}}],"usageMetadata":'"$usage"'}'
  GEMINI_API_KEY="$DUMMY_GEMINI_KEY" run "${PLUGIN_ROOT}/scripts/gemini.sh" --mode generate --prompt "a cat" --output "$OUT" --model gemini-nano-banana-3
  assert_status 0
  assert_record gemini gemini-nano-banana-3 "$usage"
}

@test "cost: xai.sh records its response's usage beside the image it saved" {
  local usage='{"cost_in_usd_ticks":400000000}'
  answer_with '{"data":[{"b64_json":"ZmFrZQ==","revised_prompt":""}],"usage":'"$usage"'}'
  XAI_API_KEY="$DUMMY_XAI_KEY" run "${PLUGIN_ROOT}/scripts/xai.sh" --mode generate --prompt "a cat" --output "$OUT" --model grok-imagine-image-2.0
  assert_status 0
  assert_record xai grok-imagine-image-2.0 "$usage"
}

@test "cost: openrouter.sh records its response's usage beside the image it saved" {
  local usage='{"prompt_tokens":4,"completion_tokens":1290,"cost":0.0387}'
  answer_with '{"choices":[{"message":{"content":"","images":[{"image_url":{"url":"data:image/png;base64,ZmFrZQ=="}}]}}],"usage":'"$usage"'}'
  OPENROUTER_API_KEY="$DUMMY_OPENROUTER_KEY" run "${PLUGIN_ROOT}/scripts/openrouter.sh" --mode generate --prompt "a cat" --output "$OUT" --model google/gemini-nano-banana-3
  assert_status 0
  assert_record openrouter google/gemini-nano-banana-3 "$usage"
}

@test "cost: a response without usage is recorded as such, so the frame does not keep an earlier round's cost" {
  answer_with '{"created":1,"data":[{"b64_json":"ZmFrZQ=="}]}'
  mkdir -p "$DISPLAY_PANE_DIR/costs"
  printf '%s\n' '{"model":"gpt-image-2","image":"/out/earlier-openai.png","usage":{"input_tokens":5}}' > "$DISPLAY_PANE_DIR/costs/openai.json"
  OPENAI_API_KEY="$DUMMY_OPENAI_KEY" run "${PLUGIN_ROOT}/scripts/openai.sh" --mode generate --prompt "a cat" --output "$OUT" --model gpt-image-2
  assert_status 0
  assert_record openai gpt-image-2 null
}

@test "cost: a cost that cannot be recorded leaves the image saved and the frame complete, saying so" {
  answer_with '{"created":1,"data":[{"b64_json":"ZmFrZQ=="}],"usage":{"input_tokens":5}}'
  # A file where the costs folder goes, so the record cannot be written.
  touch "$DISPLAY_PANE_DIR/costs"
  OPENAI_API_KEY="$DUMMY_OPENAI_KEY" run "${PLUGIN_ROOT}/scripts/openai.sh" --mode generate --prompt "a cat" --output "$OUT" --model gpt-image-2
  assert_status 0
  assert_output_contains "Could not record this image's cost for the gallery"
  [[ "$(cat "$OUT")" == fake ]] || { echo "Expected the decoded image 'fake' in $OUT"; return 1; }
  [[ "$(tail -n 1 "$DISPLAY_PANE_DIR/status" | cut -f 2,4,5)" == "complete"$'\t'"gpt-image-2"$'\t'"$OUT" ]] || {
    cat "$DISPLAY_PANE_DIR/status"; return 1; }
}
