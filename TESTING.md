<!-- ABOUTME: Testing guide for the claude-image-generation plugin. -->
<!-- ABOUTME: Covers automated bats tests, script-level tests, feature tests, and edge cases. -->

# Testing Guide

This document describes how to test the claude-image-generation plugin at every level: automated unit tests, direct script validation, feature-level manual tests through the slash command and agent, and edge case handling.

## 1. Automated Tests (bats)

### Installing bats

bats (Bash Automated Testing System) is required for the automated test suite.

**macOS (Homebrew):**

```bash
brew install bats-core
```

**Linux (apt):**

```bash
sudo apt install bats
```

**From source:**

```bash
git clone https://github.com/bats-core/bats-core.git
cd bats-core
sudo ./install.sh /usr/local
```

### Running Tests

```bash
# Run the full suite via wrapper script
./tests/run_tests.sh

# Run bats directly
bats tests/

# Run a single test file
bats tests/gemini.bats
bats tests/openai.bats
```

The hooks module has its own checks. Run `/plugin-types` in a Claude Code session in this directory once, to write `.claude/types`, then:

```bash
tsc -p .                 # type-check hooks/ and tests/argv.test.ts
claude plugin test .     # run tests/argv.test.ts
claude plugin validate . # what the engine sees: the module's hooks and the calls it makes
```

### Test Coverage

| Test file | Script under test | What it covers |
|-----------|-------------------|----------------|
| `tests/gemini.bats` | `scripts/gemini.sh` | Argument validation, missing API key, required flags, model override, edit mode requires `--input-image`, more than 14 input images rejected; an aspect ratio and size tier reaching imageConfig, --image-size winning over a tier, a ratio the model does not draw and a size for gemini-2.5-flash-image refused before any request, 1:1 with no size without either flag |
| `tests/openai.bats` | `scripts/openai.sh` | Argument validation, missing API key, required flags, model override, edit mode requires `--input-image`, more than 16 input images rejected, a prompt starting with `@` passed to curl with `--form-string`; a ratio and tier drawn as the table's WxH, every table size valid at its ratio, a ratio past 3:1 refused before any request, --size winning, `1024x1024` without either flag |
| `tests/xai.bats` | `scripts/xai.sh` | Argument validation, missing API key (XAI_API_KEY + GROK_API_KEY fallback), model override, edit mode, more than 5 input images rejected and five sent in one edit request, `--quality` validation; ratio and tier sent as aspect_ratio and resolution, 4K drawn as 2k with a notice, a ratio the model does not draw refused, --resolution winning, the single-image edit notice |
| `tests/openrouter.bats` | `scripts/openrouter.sh` | Argument validation including an invalid `--mode`, missing API key, model override, usage text, a choice-level error on an HTTP 200 response reported by message; a chat completions 404 with either message OpenRouter gives a model it serves only on its images endpoint (`openai/gpt-image-2`'s and `x-ai/grok-imagine-image-2.0`'s) resent once to `/api/v1/images` with `model`, `prompt` and `response_format` and its decoded image saved, an edit sending the input image's own bytes there as an `input_references` data URL, a 404 with any other message, or the images-endpoint message under HTTP 400, reported with no second request, the default model's 404 falling back on chat completions instead of going to the images endpoint, the fallback's own such 404 sending a third request, to the images endpoint with the fallback model, and reporting its answer, an images answer without `b64_json` and an images HTTP error each reported with the answer or as `OpenRouter API returned HTTP NNN: message`, and the default model's single chat completions request; ratio and tier as image_config on chat completions and as aspect_ratio/resolution on the images endpoint (2K for 4K on x-ai/), a google/ model's undrawn ratio or a tier for gemini-2.5-flash-image refused, another vendor's ratio sent unchecked, the x-ai/ single-image edit notice. These tests use a curl stub of their own that answers each request in turn and records every address |
| `tests/cost.bats` | `scripts/gallery-server.py`, `scripts/image-prices.json`, `scripts/display.sh`, provider scripts | Pricing with the repo's table, checked against the pricing pages' own figures: a gemini-nano-banana-3 image at 1K, 2K and 4K and an image of each other Gemini image model, a Gemini answer's prompt, text and thought tokens added in, an OpenAI generate and edit, OpenAI output tokens with no breakdown priced as image output, and rounding to the millionth of a dollar with a half rounding up; xAI's ticks and OpenRouter's dollars as reported costs, OpenRouter's `-0.0` as a charge of zero, and none, with its reason, for a reported cost too large to hold as dollars or below zero, `-1e-400` included; no estimate, with its reason, for a model missing from the table, an answer without usage, OpenAI usage without `input_tokens_details` or with text output tokens, Gemini candidate tokens not split by modality or of a modality with no price, and a Gemini count given as null, where an absent one counts as zero; every table entry has rates, an https source and a read date, and each provider's default and fallback model has a price; `read_run` giving a complete frame the cost its record gives for the image it shows, and none to a frame whose record names another image, a failed frame and a frame without a record, and a record that does not parse, holds a number whose exponent is past what Python's Decimal reads, or whose usage holds a count past any an answer gives, a Gemini modality that is a list or an OpenRouter cost given as text, leaving no cost and one stderr line, and a cost record and a failed frame's error text that are FIFOs never opened, the run read without them; each provider script writing its answer's usage object beside the image it saved, `null` replacing an earlier record when the answer has none, and a record the script cannot write leaving the image saved and the frame complete with a warning. No server runs: the Python tests load `scripts/gallery-server.py` as a module (needs `python3`) |
| `tests/check_status.bats` | `scripts/check-status.sh` | A stub curl that answers per URL: a missing key sends no request; each provider's rejected-key answer (Gemini and xAI 400, OpenAI and OpenRouter 401) reads rejected, and a Gemini or xAI 400 that does not name the key does not; a model in the list reads `yes`, through an xAI alias too, and a missing one `no`, as does an OpenRouter model without image output; a Gemini list with more pages reads `unknown`; a request with no answer names curl's exit code, and a non-JSON list, or a 200 with an empty body from any provider, reads unreadable; keys reach curl as a header on stdin, never in its arguments; xAI falls back to `GROK_API_KEY`; each row's model matches the model its provider script sends; a provider script without its `MODEL="${VAR:-default}"` line, or a missing jq, stops the check with exit 1; the check leaves no response body in `$TMPDIR`. Runs under `/bin/bash` (3.2) |
| `tests/model_fallback.bats` | `scripts/model-fallback.sh`, provider scripts | Runtime model fallback under `/bin/bash`: every provider retrying an unavailable default once with its fallback (model read from the gemini URL, the openai edit form field, or the JSON body); the fallback notice naming provider, model and status but none of the API's message (xAI's carries the team ID); the verdict recorded once the fallback answers HTTP 200, an OpenRouter 200 whose choice holds an error and no image included (that run still exits 1 naming the error), honoured by the next run, ignored past `IMAGE_AVAILABILITY_TTL` or with `0`, kept per key, stale when unreadable, its timestamp and the TTL read as decimal despite leading zeros, written through a temp file `mktemp` creates so a symlink planted at a temp path named after the process ID is never followed; a fallback that is unavailable too ending the run after two requests; no fallback for a bad key, a bad parameter, or a model named by `--model` or `*_IMAGE_MODEL`; a 503 retried on the default before a 404 moves to the fallback; the pane's status rows naming the fallback; the classifier over every captured answer in `tests/fixtures/model-fallback/` (`unavailable/` must classify unavailable, `other/` must not) |
| `tests/retry.bats` | `scripts/retry.sh` | `curl_with_retry` on 429/5xx/network failures, delay doubling, `IMAGE_MAX_RETRIES` / `IMAGE_RETRY_DELAY`, attempt count handoff |
| `tests/display.bats` | `scripts/display.sh` | iTerm2/Kitty/Sixel detection, escape sequence format, tmux detection, outer terminal detection, protocol priority, error handling, the single-image and multi-image panes showing and opening a path with quotes, `$` and `\` whole |
| `tests/tmux_pane.bats` | `scripts/display.sh` | The single-image and multi-image panes opened on a private, detached tmux server (`tmux -L`, killed in teardown along with its socket file): a path ending in `;` or `\;`, or a lone `;`, reaches the pane's drawing command byte for byte, and a `;` path first in a multi-image pane leaves the next path intact. Skips when tmux is not installed. Runs under `/bin/bash` (3.2) |
| `tests/gallery.bats` | `scripts/gallery-server.py`, `scripts/display.sh`, `scripts/run-all.sh` | The browser gallery against its real server, started under the test's temp dir with `IMAGE_GALLERY_NO_OPEN=1` and stopped in teardown; providers answered by `tests/one_request_server.py` through a curl first on `PATH` (needs `python3`): a run's image in `/events` and served by `/img` as `image/png`, its path holding a carriage return; provider stderr staying on run-all's output; 403 for a wrong Host, a missing or wrong token, a token sent as a cookie and a `POST` from another Origin, a `POST` body never read and 413 for one that declares a body, by its length or as chunked; the page and its files served under the token's path with no cookie and with the Content-Security-Policy header; 404 for an unknown run, provider or image and for a moved file, 409 for a retry with no offer; a killed run shown as interrupted; concurrent starts sharing one server and opening one page, the browser slow to open, from a gallery folder too deep for its socket's path to fit a socket address; a browser that never finishes opening, each of two runs started together then printing the address, and `server.log` staying empty when the server answers a run that stopped waiting; a server of an older version replaced, a version not of the form `YYYY.M.PATCH` counting as older, even one that exits the moment a run asks it to stop, and a run that found the old server before another run replaced it keeping the replacement (`tests/gallery_race.py` runs both with that timing fixed), with the browser opened again only when the old server had no page; a server of a newer version kept and an older one replaced, each part of a version compared as a number; the page's script and each snapshot naming the version of the server that serves them; the browser opened at a one-time address without the token that redirects once; the address with the token printed over SSH; the token never sent to a listener on the port the gallery folder records, the client commands asking the server over `server.sock` instead; a file named `server.sock` that is not a socket left in place, the run and `server.log` each naming it; a token whose pid now belongs to another process not keeping its run live; an entry in `active/` that is not a file, or names a pid too large for the system, neither holding a run nor stopping the server; a private file the server fails to rename into place (`write_private`, run from the module) leaving no temp file beside it; a run folder that does not parse left out with one `server.log` line while the server serves the rest; a retry offer with a wait too long to count shown with no countdown; under a quarter CPU second in five idle seconds with 200 finished runs; each frame's `gone` and each file's `on_disk` in the snapshot for a file on disk, a missing one and a dangling symlink (gone, yet on disk), a relative path (both null, kept as not absolute), a file in a folder the server cannot read (both null, kept with `Permission denied`) and a symlink into that folder (on disk, `gone` null), and for a file deleted by hand after the server read the run and then put back, each turning without a change to the run's own files; each run's `gone` true for a run that ended with every frame's image gone, deleted or failed and one stopped once its frames had ended, and false for a failed-only run, a run with an image on disk, a live run, a done run a process still holds, one stopped while a frame was at work, one whose frame completed without naming a file, and runs whose only image has a relative path, lies in a folder the server cannot read, or is a symlink into it, turning true once the test deletes its last image by hand; a delete listing no files for a gone run removing it from the gallery and leaving every file it names on disk, a file that came back after the snapshot and a dangling symlink included; the browser stubbed by an `open` and `xdg-open` first on `PATH`; `POST /retry` re-running the failed provider; a failed frame's Retry offered and allowed by one rule, refused for a run whose status log does not parse, finishing its run though killed processes left their tokens in `active/`, holding its run while it starts even after a run of this version replaces the server that started it, also when `run-all.sh`'s own `ps` fails (a `ps` first on `PATH` that fails only for `run-all.sh`), stopping before it pays the provider and saying why when the server cannot hold its run (a failing `ps` first on the server's `PATH`) and then running when clicked again, refusing a second click and a delete by the server's claim on the output base when the run's token is gone, and keeping the run then though a newer run pushes it past the newest 200, and offered again after the server answers 502 for a run-all that exits before it continues the run; a frame's delete, and a frame's Retry, dropping a record cut off at the end of the status log before it appends its own, so a frame delete still works after the retry, and a Retry refused for a file at its image's path, or because the server cannot hold its run, leaving the log byte for byte; readying a log that ends in a whole record keeping a record a provider appends as the server reads it, and one that ends in a cut-off record dropping only the bytes the server read (`tests/gallery_race.py` lands the record at that moment); `POST /delete` removing exactly the image files a run's records name and then its folder, a symlink but not its target, and counting a file already gone as missing, while a `POST` without the page's Origin deletes nothing; a run whose records name a file without the `-<provider>` image suffix, a directory, a relative path or a path holding a null character deleted, each such file staying on disk and the answer naming it as kept with its reason, the snapshot giving the page the same files and reasons first; a run still held kept, answered 409; three runs in one request, each one not live deleted and the live one kept and named; a file another run also names kept and reported with that run, and removed with the last run that names it, alone or in one request with the others; a file another run names through a symlinked folder or with a doubled slash kept as shared, the snapshot giving both runs' files the same `entry`; only the paths the request lists for a run deleted, a file the run names but the request does not list kept, as when another tab deleted the run that shared it after the dialog opened, a listed path the run's records do not name left on disk, and a body that is not JSON, lists no run or gives a run something other than a list of paths answered 400; a delete refused with 500 when the server cannot read another run's status log, and with 409 naming a run whose status log or `meta.json` does not parse; a file another run uses as an input image, named with a doubled slash, kept with that run named, the snapshot giving the same reason first; `POST /resend` on a server that a gallery-mode run-all started in another folder starting a new run in the resent run's project, its folder spelled through the same symlink, with the edited prompt, only the chosen providers and the run's own extra arguments, saving `image-<stamp>-<provider>.png` beside the run's first image and leaving the first run unchanged, with no API key in the gallery folder or the answer; a run that recorded no arguments not resendable in the snapshot and its resend refused with 409, and refused with 403 without the page's Origin; a resend whose output path already exists, as a dangling symlink too, refused with 409 and nothing started; a resend refused for an unknown provider, none or a blank prompt (400) and for a working folder or input image that no longer exists (409); a run whose providers all failed resendable, its resend saving in the folder of its recorded output base; a resent run-all that exits before it starts a run (a failing `bash` first on the server's `PATH`) answered 502 with its exit status and last lines, the key replaced by its name; a resent run-all still starting after 15 s (a `bash` first on the server's `PATH` holding `run-all.sh` back) answered 202 with its launch id, its run showing with that id once it starts; a resend answered with the run it started though newer runs record the output base it saves to, and a run the server did not start recording no launch id; a resent image saved with mode 600; exactly the newest 50 resend logs kept, the new one among them; a closed page no longer counted within two seconds; no retry offer with no page connected; a provider that exits before it starts shown as failed, with a line saying so; an existing `IMAGE_GALLERY_DIR` keeping its mode, and one other users can write not used, with one line saying so; a bad `IMAGE_DISPLAY` stopping run-all before any provider; `display_mode` defaults without Tack and the fallback to `pane` without python3; nothing drawn in the terminal, on a private tmux server and inline; a run's recorded aspect ratio and size shown to the page and sent by a resend, a run whose extras agree on a shape showing it and the editor's choice replacing it for every provider, a failed frame's Retry asking for the run's recorded ratio and size; a provider script run on its own recording the arguments a resend needs and its input images' original paths, a resend of such a run keeping its `--model` and a `--site-name` with spaces, `run-all.sh` forwarding input images in generate mode, and a Retry of such a run refusing a file at its target and then saving `<output>-<provider>.png` beside the requested output. Every other suite but `tests/tack.bats` runs with `IMAGE_DISPLAY=pane`, which `tests/test_helper.bash` sets |
| `tests/tack.bats` | `scripts/display.sh`, `scripts/run-all.sh`, `scripts/gallery-server.py` | Runs on a Tack board, with Tack, the provider APIs and `pgrep` stubbed so no test opens a socket or a window: `display_mode` picking `tack` only for the command inside a Tack.app with Tack's bundle id, not for another app of that name or the `tack` ncurses ships, `gallery` over SSH unless `IMAGE_DISPLAY=tack` asks for the board, `tack` without python3, and `pane` for a gallery folder other users can write; a run's images added as one round in the run's provider order with their labels and costs, a failed provider left out, no server started, no retry offer and the providers' paths alone on stdout; one board per session from any folder, opened once for each Tack process and again after someone moves the board away, its run numbers going on; an SVG left off the board without the run's other images, and an output path with `=` adding its own image though a file has the name before the `=`; a board Tack refuses leaving the images and the exit status as they were, with one line saying why; a terminated `run-all.sh` still putting the images it saved on the board. The last test runs the real `tack` command for `new`, `add` and `list`, and skips when Tack is not installed. The suite skips off macOS and without python3 |
| `tests/pane_layout.bats` | `scripts/display.sh`, `scripts/run-all.sh` | Pane orientation (wide/tall split), image normalization to the display box + DPI pinning, empty-timing parse, the `waiting on` line (animated until the first image, then written once per block, clipped to the pane width), resize redraw and its replay order, retry labels on the waiting line, the retry offer (countdown, `r`, expiry, Esc, reprint after a resize), a model or path with tabs and newlines staying one status or manifest record, the close prompt's `f` and `p` keys opening each image whole, and every image a provider completed in a pane two batches share, each path once in the order it arrived |
| `tests/shared_pane.bats` | `scripts/display.sh`, `scripts/run-all.sh` | One pane per batch: registry attach, create-race wait, abandoned-claim takeover, stale/dismissed entries, token refcount, run-all attach + ownership |
| `tests/edit_payload.bats` | provider scripts | base64 / `--rawfile` edit-payload construction; multi-image payload shape (gemini inlineData part count in edit and generate modes, openai repeated `image[]` multipart fields, xai `images` array length, openrouter `image_url` content parts); xai `--quality` in the request body and the reported format; every provider retrying a 503 and reporting it to the pane; every provider refusing an input that is not an image, a missing path and `/dev/zero` before any request; gemini, xai and openrouter sending two different images as their own bytes, each typed by its content (a GIF named `.png` goes as `image/gif`); the openai request sent by the real curl to `tests/one_request_server.py` (needs `python3`): every free-text field set to `@<file>` arrives as typed, and images named with `,` `;` `"` `\` or `-` arrive as their own bytes; an input file replaced after the check still uploads the checked bytes; every provider removing its copies of the input images on exit, refused or not. The multi-megabyte tests skip unless a large PNG named `test-input.png` sits at the repository root (gitignored) |
| `tests/output_image.bats` | `scripts/output-image.sh` through every provider | Never overwriting: each provider refuses an `--output` that is a file, a symlink or a dangling symlink before calling curl, shows the refusal in the pane and leaves the old file and the link's target unchanged; refuses a symlink (to a file, `/dev/null` or a named pipe) or a folder that appears at the path while the request runs, and leaves it unchanged; leaves no file behind, temp file included, when the image data does not decode; keeps a file another process put at the path while the decode ran when the decode fails; saves the image with the mode the umask gives a new file (640 under `027`), under `/bin/bash` |
| `tests/run-all.bats` | `scripts/run-all.sh` | The retry offer: names only the failed providers, re-forks exactly those when the pane answers `.retry`, even as the offer closes, treats a pane closed mid-offer as no retry, writes no offer with `DISPLAY_PANE_RETRY_WAIT=0`, records a provider that exits without a result as failed, before it began or after, even when an earlier batch in the pane left a result under its name, guards the pane release after a retry succeeds; records an image under a relative `--output-base` under the working directory, with an exported `CDPATH` holding a folder of the same name, and in the folder the file is really in when the base reaches `..` through a symlinked folder; `--input-image` forwarding (every repeated flag reaches each provider; provider scripts stubbed); a `--mode` other than `generate` or `edit` refused before any provider runs; --aspect-ratio and --size handed to every provider ahead of its extras, neither when not given, a bad size or zero-sided ratio refused before any provider runs, both recorded in a gallery run's arguments |
| `tests/bash32_compat.bats` | provider + display scripts | bash 3.2 array / associative-array safety |
| `tests/frontmatter.bats` | skill / agent / command | YAML frontmatter validation |
| `tests/argv.test.ts` | `hooks/argv.ts`, `hooks/index.ts` | The generate tool's input rules: blank prompt, a null character in the prompt, a prompt over 100,000 bytes (and one at the limit), unknown or repeated provider, wrong field types, `outputBase` that is blank, names a folder or has an extension, a control character in `outputBase` or an `inputImages` path, malformed or zero-sided aspect ratio, a decimal-sided ratio such as 19.5:9 accepted, a size other than 1K, 2K or 4K refused, ratio and size handed to run-all once, config defaults vs. call overrides, edit mode, prompt kept as one argv element. The `tool.call` hook: an existing file or dangling symlink at an output path refuses the call before `run-all.sh` runs; free paths run once and the answer lists what the run saved; the run gets an `IMAGE_DISPLAY` from the environment ahead of the `/config` display, and the session id and project folder that name its Tack board, with no other session variable |

Tests do not make real API calls. They validate argument parsing, error messages, exit codes, and terminal protocol output. The four provider test files call `stub_provider_api` (in `tests/test_helper.bash`) from `setup()`, so a test that runs a script as far as the API call gets an HTTP 401 from a local curl stub instead of sending a request.

`tests/argv.test.ts` runs under `claude plugin test .`, not bats. `tsc -p .` type-checks the hooks module once `/plugin-types` has written `.claude/types`. To try the tool itself, start `claude --plugin-dir .` with `CLAUDE_CODE_ENABLE_FUNCTION_HOOKS=1`. Saving a hooks file reloads the module, but the tool is registered at `session.start`, so a change to its name, description or schema needs a fresh session.

## 2. Script-Level Tests

These are manual tests you can run directly in a terminal to verify script behavior without the plugin framework.

### Argument Validation

Each script should exit with code 1 and print a usage message when required arguments are missing.

```bash
# Missing all required flags
bash scripts/gemini.sh
# Expected: exits 1, prints usage

# Missing --prompt
bash scripts/gemini.sh --mode generate --output /tmp/test.png
# Expected: exits 1, "Error: --mode, --prompt, and --output are required"

# Edit mode without --input-image
bash scripts/gemini.sh --mode edit --prompt "test" --output /tmp/test.png
# Expected: exits 1, "Error: --input-image is required for edit mode"

# Unknown flag
bash scripts/gemini.sh --nonexistent value
# Expected: exits 1, "Unknown option: --nonexistent"
```

Repeat the same checks for `scripts/openai.sh`, `scripts/xai.sh` and `scripts/openrouter.sh`.

### Environment Variable Checks

```bash
# Gemini without key
unset GEMINI_API_KEY
bash scripts/gemini.sh --mode generate --prompt "test" --output /tmp/test.png
# Expected: exits 1, "Error: GEMINI_API_KEY environment variable is not set"

# OpenAI without key
unset OPENAI_API_KEY
bash scripts/openai.sh --mode generate --prompt "test" --output /tmp/test.png
# Expected: exits 1, "Error: OPENAI_API_KEY environment variable is not set"
```

### Model Override via Environment Variable

Each script prints its model line only with its API key set, and the checks above unset two of them, so set the keys again first. Any value works, and an invalid key fails at the API call after the model line.

The scripts never overwrite an output. With a valid key the first command saves `/tmp/test.png` and the next one refuses it before printing its model line, so delete `/tmp/test.png` between runs.

```bash
# Gemini model override
export GEMINI_IMAGE_MODEL="gemini-3.1-flash-image"
bash scripts/gemini.sh --mode generate --prompt "test" --output /tmp/test.png
# Expected: stderr includes "model: gemini-3.1-flash-image" (will fail at API call with an invalid key, but model name is visible in the log)

# OpenAI model override (forcing the faster 2.6 model)
export OPENAI_IMAGE_MODEL="gpt-image-2.6-flare"
bash scripts/openai.sh --mode generate --prompt "test" --output /tmp/test.png
# Expected: stderr includes "model: gpt-image-2.6-flare" (not the default gpt-image-2.6-sunburst)

# xAI model override
export XAI_IMAGE_MODEL="grok-imagine-image"
bash scripts/xai.sh --mode generate --prompt "test" --output /tmp/test.png
# Expected: stderr includes "model: grok-imagine-image"
```

### Multi-Image Input Validation

`--input-image` is repeatable. Over-cap runs exit with code 1 before any API call, so no API key is needed.

```bash
# Gemini: 15 images (cap 14)
args=(); for i in $(seq 1 15); do args+=(--input-image /tmp/x.png); done
bash scripts/gemini.sh --mode edit --prompt "test" --output /tmp/test.png "${args[@]}"
# Expected: exits 1, "Error: at most 14 input images supported for gemini"

# OpenAI: 17 images (cap 16)
args=(); for i in $(seq 1 17); do args+=(--input-image /tmp/x.png); done
bash scripts/openai.sh --mode edit --prompt "test" --output /tmp/test.png "${args[@]}"
# Expected: exits 1, "Error: at most 16 input images supported for openai"

# xAI: 6 images (cap 5)
bash scripts/xai.sh --mode edit --prompt "test" --output /tmp/test.png \
  --input-image /tmp/x.png --input-image /tmp/x.png --input-image /tmp/x.png \
  --input-image /tmp/x.png --input-image /tmp/x.png --input-image /tmp/x.png
# Expected: exits 1, "Error: at most 5 input images supported for xai"
```

### Multi-Image Smoke Tests (Real API Calls)

**Setup:** Two existing image files (e.g., `./ref-a.png`, `./ref-b.png`) and API keys for the providers under test. Mirrors the single-image editing test in section 3.2, with repeated `--input-image` flags.

```bash
# Multi-image edit on each provider
bash scripts/gemini.sh --mode edit \
  --prompt "put the subject of the first image into the scene of the second" \
  --input-image ./ref-a.png --input-image ./ref-b.png --output /tmp/multi-gemini.png
bash scripts/openai.sh --mode edit \
  --prompt "put the subject of the first image into the scene of the second" \
  --input-image ./ref-a.png --input-image ./ref-b.png --output /tmp/multi-openai.png
bash scripts/xai.sh --mode edit \
  --prompt "put the subject of the first image into the scene of the second" \
  --input-image ./ref-a.png --input-image ./ref-b.png --output /tmp/multi-xai.png

# Gemini reference-based generation (generate mode with input images)
bash scripts/gemini.sh --mode generate \
  --prompt "a fresh composition in the style of the second image featuring the object from the first" \
  --input-image ./ref-a.png --input-image ./ref-b.png --output /tmp/refs-gemini.png

# Parallel multi-image edit
bash scripts/run-all.sh --mode edit --prompt "combine these" \
  --input-image ./ref-a.png --input-image ./ref-b.png --output-base /tmp/multi
```

**Expected:**

- Each output file exists and draws on both input images
- The Gemini generate-mode run produces a fresh composition, not an edit of either input
- run-all.sh forwards both `--input-image` flags to every provider and produces three output files. It forwards them in `--mode generate` too, where Gemini and OpenRouter use them as references and OpenAI and xAI send none
- xAI edit output is commonly JPEG data even when saved with a `.png` extension (verify with `file /tmp/multi-xai.png`)

### Model Fallback Smoke Test (Real API Calls)

**Setup:** API keys for the providers under test. Costs one image per provider. A model named by `*_IMAGE_MODEL` never falls back, so the test pins a model id that does not exist as the default in a copy of the scripts, which is what a retired default looks like to the script.

```bash
work=$(mktemp -d "${TMPDIR:-/tmp}/fallback.XXXXXX")
cp -R scripts "$work/"
sed -i '' 's/:-gemini-nano-banana-3}/:-no-such-image-model-x9}/' "$work/scripts/gemini.sh"
sed -i '' 's/:-gpt-image-2.6-sunburst}/:-no-such-image-model-x9}/' "$work/scripts/openai.sh"
sed -i '' 's/:-grok-imagine-image-2.0}/:-no-such-image-model-x9}/' "$work/scripts/xai.sh"
sed -i '' 's#:-google/gemini-nano-banana-3}#:-google/no-such-image-model-x9}#' "$work/scripts/openrouter.sh"
export XDG_CACHE_HOME="$work/cache"
unset GEMINI_IMAGE_MODEL OPENAI_IMAGE_MODEL XAI_IMAGE_MODEL OPENROUTER_IMAGE_MODEL
for p in gemini openai xai openrouter; do
  extra=(); [[ $p == openai ]] && extra=(--quality low)
  env -u TMUX -u TMUX_PANE bash "$work/scripts/$p.sh" --mode generate \
    --prompt "a small red paper boat on calm blue water" --output "$work/$p.png" "${extra[@]}"
done
ls "$work/cache/claude-image-generation/model-verdicts/"
```

**Expected:**

- Each run prints `no-such-image-model-x9 is unavailable to this key (<provider>, HTTP <code>); drawing with fallback <fallback>`, with none of the API's message, and saves an image
- The verdict directory holds one file per provider; running a provider again prints `... is remembered as unavailable to this key; drawing with fallback ...` and sends one request

### Frame Cost Check (Real API Calls)

**Setup:** API keys for every provider and the gallery or Tack display. Costs one image per provider. The answers' usage fields below come from each provider's API reference, not from a recorded answer, so this check is the one that confirms them.

```bash
scripts/run-all.sh --mode generate --prompt "a small red paper boat on calm blue water" \
  --output-base /tmp/cost-check --providers gemini,openai,xai,openrouter --size 1K
run=$(ls -d "${IMAGE_GALLERY_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/claude-image-generation/gallery}"/runs/2* | tail -n 1)
for f in "$run"/costs/*.json; do echo "== $f"; jq . "$f"; done
python3 -c 'import importlib.util, json, pathlib, sys
spec = importlib.util.spec_from_file_location("gallery", "scripts/gallery-server.py")
gallery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gallery)
for card in gallery.read_run(pathlib.Path(sys.argv[1]), False)["providers"]:
    print(card["name"], json.dumps(card["cost"]))' "$run"
```

**Expected:**
- `costs/openai.json`'s usage has `input_tokens_details`, and the frame's cost has basis `estimated`
- `costs/gemini.json`'s usage has `candidatesTokensDetails` with an `IMAGE` entry, and the frame's cost has basis `estimated`
- `costs/xai.json`'s usage has `cost_in_usd_ticks` for the `b64_json` answer the script asks for, and the frame's cost has basis `reported`
- `costs/openrouter.json`'s usage has `cost`, and the frame's cost has basis `reported`
- A day later, each provider's billing page shows a charge within a cent of the frame's cost; an estimate further off than that means the table's rates or the usage reading are wrong

## 3. Feature Tests (Via Slash Command)

These tests require a running Claude Code session with the plugin loaded. They verify end-to-end behavior.

With the generate tool loaded (a Claude Code build with function hooks), the command skips the provider and path questions and uses the `/config` defaults (Default providers `all`, Output directory `.`). Run the steps below that answer those questions on a build without function hooks, or change the `/config` defaults first.

When a session loads both the marketplace copy and a `--plugin-dir` copy of the plugin, the short name `/generate-image` is ambiguous; use `/claude-image-generation:generate-image`.

### 3.0 Generate Tool

**Setup:** A build with function hooks (see section 1), at least one API key set.

1. Ask for an image that names providers, an output path, an aspect ratio and a size (for example "draw a lighthouse at dusk with gemini and xai, save it as ./out/lighthouse, 16:9 at 2K"), and check the call carries `providers`, `outputBase`, `aspectRatio` and `size`
2. Check the result lists `saved ./out/lighthouse-gemini.png` and `saved ./out/lighthouse-xai.png`, or a `missing` line for any provider that failed, followed by `run-all.sh exited <code>`
3. Trigger each refusal and check the tool refuses before anything runs: a blank prompt, a field of the wrong type (such as `providers` as a string), an unknown provider, a provider named twice, an `outputBase` that is blank, ends in `/`, or ends in `.png`, `.jpg`, `.jpeg` or `.webp`, an `outputBase` holding a newline, an aspect ratio that is not `W:H` with whole or decimal sides above zero (such as `auto`, `16x9` or `0:9`; `19.5:9` runs), and a `size` other than `1K`, `2K` or `4K`
4. Ask for the image from step 1 again with the same output path, and check the tool refuses with `./out/lighthouse-gemini.png already exists` and `./out/lighthouse-xai.png already exists`, runs no provider, and leaves both files as they were. Replace one of them with a symlink to another file (`printf canary > ./out/canary.txt && ln -sf canary.txt ./out/lighthouse-xai.png`), ask again, and check the refusal still names it and `./out/canary.txt` still reads `canary`

### 3.1 Basic Generation

**Setup:** At least one API key set.

**Steps:**

1. Run `/generate-image a red fox sitting in snow`
2. When prompted, select a single provider (e.g., Gemini)
3. When prompted for output path, accept the default or specify a path
4. Wait for generation to complete

**Expected:**

- A task is created and marked in_progress
- The script runs and the task is marked completed
- An image file exists at the output path
- The file is a valid PNG (verify with `file <path>`)

### 3.2 Image Editing

**Setup:** An existing image file (e.g., `./test-input.png`).

**Steps:**

1. Run `/generate-image --edit ./test-input.png change the background to a beach`
2. Select a provider
3. Confirm or set the output path

**Expected:**

- Mode is detected as "edit"
- The `--input-image` flag is passed to the script
- Output image reflects the edit instruction
- Original image is not modified

### 3.3 Provider Selection

**Single provider:**

1. Run `/generate-image a simple blue circle`
2. Select "Gemini" only
3. Verify one image is generated

**All providers in parallel:**

**Setup:** Start Claude Code inside tmux with `IMAGE_DISPLAY=pane` in its environment. With the default display, `auto`, the run shows on a Tack board (section 3.8) or in the browser (section 3.7) instead.

1. Run `/generate-image a simple blue circle`
2. Select "All in parallel"
3. Verify a single task is created tracking the parallel run (`run-all.sh` owns parallelism; the agent does not orchestrate per-provider Task subagents)
4. Verify a streaming pane opens (30% of the terminal's longer axis — a right-hand column on a wide terminal, a bottom band on a tall/narrow one) showing a colored banner + rendered image as each provider completes, plus a bottom `waiting on` line naming the pending providers. It animates until the first image renders; after that the watcher writes it once more under each new block, naming the providers still pending, and never rewrites it
5. Verify three output files are generated with provider-suffixed filenames (e.g., `image-gemini.png`, `image-openai.png`, `image-xai.png`)

### 3.4 Output Location

1. Run `/generate-image a test pattern`
2. When asked for output location, specify a custom path (e.g., `/tmp/custom-dir/output.png`)
3. Verify the directory is created if it did not exist
4. Verify the file is written to the specified path

### 3.5 Parallel Generation via run-all.sh

**Setup:** Start Claude Code inside tmux with `IMAGE_DISPLAY=pane` in its environment. With the default display, `auto`, the run shows on a Tack board (section 3.8) or in the browser (section 3.7) instead.

1. Run `/generate-image a sunset over the ocean` and select "All in parallel"
2. Observe that a single task tracking the parallel run is created and marked in_progress
3. A streaming pane opens, taking 30% of the terminal's longer axis (a right-hand column when the terminal is wide, a bottom band when it is tall/narrow). As each provider finishes, a colored banner appears (gemini blue / openai gray / xai red) with the model name and elapsed timing, followed by the rendered image
4. Until the first image renders, the bottom of the pane shows an animated `waiting on` line with the names of pending providers in their accent colors. Once the first image appears the line stops animating: the watcher writes it once more under each new block, naming the providers still pending, and never rewrites it, because a repeated redraw would erase the accumulated inline images in tmux control mode
5. When all providers complete, the pane shows interactive controls (`[f]inder [p]review [esc/ctrl-d]`)
6. The task is marked completed and all output paths are reported. If any provider failed, run-all.sh exits with status 1 and the error appears inline in the pane as a red banner. The per-provider logs under `$DISPLAY_PANE_DIR/logs/` exist only while the pane is open; the pane deletes them when it closes, and `DISPLAY_PANE_DIR` never reaches the caller

### 3.6 One Pane Across Concurrently-Launched Providers

Run inside tmux with `IMAGE_DISPLAY=pane` exported. With the default display, `auto`, each provider shows as a run of its own on a Tack board or in the browser instead. Launch two providers directly, at the same time, without run-all.sh:

```bash
bash scripts/gemini.sh --mode generate --prompt "a blue circle" --output /tmp/pane-gemini.png &
bash scripts/xai.sh    --mode generate --prompt "a red square"  --output /tmp/pane-xai.png &
wait
```

1. Verify exactly one pane opens, not one per provider
2. Verify both providers render into it, each under its own colored banner
3. Verify the pane stays open until the slower provider finishes, then shows `[f]inder [p]review [esc/ctrl-d]`
4. Delete `/tmp/pane-gemini.png` and `/tmp/pane-xai.png` (the scripts never overwrite an output), run the same two commands again after you dismiss the pane, and verify a fresh pane opens rather than the images landing in the dismissed one
5. Start a provider in the background, then run `run-all.sh` while it is still generating, and verify both stream into the same pane and that run-all does not dismiss it while the background provider is still working

### 3.7 Browser Gallery

**Setup:** `IMAGE_DISPLAY=gallery` in Claude Code's environment (the default, `auto`, shows runs on a Tack board on a Mac with Tack's command), `python3` 3.9 or later, and two finished runs from `/generate-image` in one project, the second an edit of an image the first saved (`/generate-image --edit ./<base>-gemini.png add a red scarf`). Open the gallery page the first run opened.

**Delete run:**

1. Select a frame of a finished run and click **Delete run…** in the inspector
2. Check the dialog: the title `Delete this run?`, a body such as `Removes it from the gallery and deletes 3 images from disk. This can’t be undone.`, each image file's path listed under it, and the focus on **Cancel**
3. Click **Cancel**, check the run and its files are still there, then open the dialog again and click **Delete**

**Expected:** The dialog closes, the run leaves the page, the frame that takes its place in the wall takes the selection, and the listed files no longer exist on disk. A run still generating has no **Delete run…**.

**Kept files:**

1. Run a provider script with an output name that has no `-<provider>` suffix: `bash scripts/gemini.sh --mode generate --prompt "a green leaf" --output "$PWD/generated.png"`
2. Select that run's frame and click **Delete run…**
3. Click **Delete run…** for the first run from the setup, whose image the edit run used

**Expected:**

- Step 2's body reads `Removes it from the gallery. It deletes no images. 1 file stays on disk. This can’t be undone.`, and the list shows `<path>/generated.png: kept, its name does not end in -gemini and .png, .jpg, .jpeg, .webp or .gif`. After **Delete** the run leaves the page and `generated.png` stays on disk
- Step 3's list shows the edited image as `<path>: kept, run <id> uses it as an input image`, and the count of images it deletes leaves that file out

**Delete a frame:**

1. Select a Gemini image of a finished run and click **Delete image…** in the inspector
2. Check the dialog: the title `Delete the Gemini image?`, the body `Removes it from this run and deletes 1 image from disk. This can’t be undone.`, the file's path listed under it, and the focus on **Cancel**
3. Click **Delete**
4. Quit Claude Code and stop the gallery server (`LC_ALL=C pkill -f 'gallery-server.py serve'`), then start a new run so the page opens again

**Expected:** After step 3 the frame leaves the wall and the filmstrip, the frame that took its place in the wall's order takes the selection, the run's other frames keep their images, and the file no longer exists on disk. After step 4 the frame is still not on the page. The run's **Delete run…** dialog no longer lists that file. A frame of a run still generating has no **Delete image…**.

**Delete project…:**

1. Click a project in the rail, then **Delete project…** on the top line. Hovering over a project's row in the rail, or tabbing to it, shows a trash button (tooltip `Delete project`) that opens the same dialog
2. Check the title reads `Delete <project> from the gallery?` and the body starts `Removes its <n> runs from the gallery`
3. Start a run in that project and, while it generates, open **Delete project…** again

**Expected:** Step 3's body includes `1 run still generating stays.`. After **Delete** the finished runs leave the page with their listed files and the generating run stays.

**Gone images and Clear gone runs:**

1. Run `/generate-image a tin robot, with Gemini and OpenAI only` in a project and wait for it to finish, then move its Gemini image out of its folder: `mkdir -p /tmp/away && mv <output base>-gemini.png /tmp/away/`
2. Select one of the run's frames, click **Delete run…**, check the dialog, and click **Cancel**
3. Move the run's other images out too: `mv <output base>-*.png /tmp/away/`
4. Click **Clear 1 gone run…** on the top line and check the dialog
5. With the dialog open, move one image back (`mv /tmp/away/<file> <folder>/`), then click **Clear**

**Expected:**

- Within a second of step 1, the Gemini frame leaves the wall and the filmstrip and the OpenAI frame moves into its place; the run still reads Done
- Step 2's body reads `Removes it from the gallery and deletes 1 image from disk. 1 image is already gone. This can’t be undone.`, and the list shows the Gemini image's path as `<path>: already gone`
- Within a second of step 3, the run leaves the wall and the filmstrip, the counts in the rail and on the top line drop by one, and the top line shows **Clear 1 gone run…**. With a project picked in the rail, the button counts only that project's gone runs, and in a project with no other run the page reads `The images of every run from <project path> are gone: moved or deleted.`
- Step 4's title reads `Clear 1 gone run?`, the body `Removes it from the gallery and deletes no image file. This can’t be undone.`, the list shows the run's prompt, the focus is on **Cancel**, and the other button reads **Clear**
- In step 5 the run shows again behind the dialog with the image moved back. After **Clear** the run leaves the page and the image moved back stays in its folder. A run whose providers all failed never counts toward the button and keeps its **Retry**
- With `chmod 0` on the folder of another finished run's images, within a second each of its frames reads `can’t be shown`, the run does not count toward **Clear gone runs…**, and its **Delete run…** dialog lists each file as `<path>: kept, Permission denied`, none as already gone. Put the folder's mode back afterwards

**Gone images, focus and loupe:**

1. With All projects picked in the rail, runs from another project on the page and the window wider than 720 pixels, run `/generate-image a clay owl, with Gemini and OpenAI only` and then `/generate-image a glass bird, with Gemini only` in one project, and wait for both to finish. Run each `mv` below in a terminal and come back to the browser with ⌘Tab (Alt+Tab off macOS), not with a click on the page, which would move the focus
2. Click the glass bird's frame, then move its image out of its folder: `mkdir -p /tmp/away && mv <output base>-gemini.png /tmp/away/`. Once the run has left the wall, press Enter, close the loupe with Esc, and press Right
3. Move the image back (`mv /tmp/away/<file> <folder>/`) and wait for the glass bird to show again. Click its button in the filmstrip, move the image away again, and press Right once the run has left the wall
4. Move the image back and wait for the glass bird to show. Double-click its frame to open the loupe, move the image away again, and press Right once the loupe has closed
5. Move the image back and wait for the glass bird to show. In the rail, pick the other project, then the glass bird's project. Double-click the glass bird's frame to open the loupe, and click the browser's Back button

**Expected:**

- In step 2, within a second the glass bird's run leaves the wall and the filmstrip, and the clay owl's Gemini frame takes the selection and the focus. Enter opens the loupe on it, which it does only while the focus is on a frame. After Esc, Right selects the owl's OpenAI frame
- In step 3, within a second the glass bird's run leaves again, and the focus goes to the clay owl's button, which the filmstrip outlines. Right selects the first frame of the run after the owl, not the owl's OpenAI frame, and the focus stays on that run's button in the filmstrip
- In step 4, within a second the loupe closes and the inspector shows the clay owl's Gemini frame. Right selects the owl's OpenAI frame
- In step 5 the loupe closes, and the wall shows the other project's runs from the top, its first frame in the inspector

**Prompt and editor:**

1. Run `/generate-image` with a prompt of three lines or more, and select one of its frames
2. Select a few words of the prompt in the inspector with the mouse and press ⌘C (Ctrl+C off macOS)
3. Click **Copy prompt** and paste into a text editor
4. Click **Edit prompt**, type a few words, select a frame of another run, then a frame of the first run again

**Expected:**

- After step 1 the inspector shows the whole prompt with its line breaks, and the run's spine shows its first words
- After step 2 the clipboard holds the selected words
- After step 3 a toast at the bottom right of the wall names the run by the start of its prompt, reads `Copied the prompt.` and fades after 4 seconds, and the paste is the whole prompt
- In step 4 the editor opens in the prompt's place in the inspector, showing the prompt from its first line, grown to fit it up to 16 lines, scrolling past that, and grows or shrinks as you type. Selecting the other run takes the editor away, and selecting the first run again brings it back with what you typed

**Standalone provider:**

1. With the gallery page open (so its server already runs with your real keys), run from the plugin root `GEMINI_API_KEY=invalid IMAGE_DISPLAY=gallery bash scripts/gemini.sh --mode generate --prompt bird --output bird.png`, with `bird.png` and `bird.png-gemini.png` both free. The request fails on the bad key and the run shows a failed Gemini frame.
2. Select the failed frame and use **Edit prompt** to resend with a different prompt. Check that the new run saves beside the requested output.
3. Return to the original frame and click **Retry**. Check that the same run saves `bird.png-gemini.png` with the original prompt.

**Edit prompt and Resend:**

1. Select a frame of a run that `/generate-image` made and click **Edit prompt** in the inspector. The prompt opens in an editor, with an **Aspect ratio** and a **Size** menu set to the run's own (**Provider default** when it recorded none), and a button per provider with the run's own providers pressed
2. Clear the prompt, then turn every provider off, and check that each disables **Resend**
3. Change the prompt, pick `16:9` and `2K`, leave one provider on, and click **Resend** (or press ⌘↩, Ctrl+↩ off macOS)
4. Make a run whose providers all fail, so it never counts as gone and still offers **Edit prompt**, with its output in a scratch folder. From the plugin root, run `mkdir -p /tmp/resend-check && GEMINI_API_KEY=invalid IMAGE_DISPLAY=gallery bash scripts/gemini.sh --mode generate --prompt bird --output /tmp/resend-check/bird.png`. Select its failed Gemini frame, rename the folder (`mv /tmp/resend-check /tmp/resend-check-away`), click **Edit prompt** and **Resend**, then rename the folder back

**Expected:**

- After step 3 the editor closes and a new run of the same project shows at the top with the edited prompt and only the chosen provider. Its image is in the first run's image folder as `image-<YYYYMMDD-HHMMSS>-<provider>.png`, and `stat -f %Lp <file>` (`stat -c %a <file>` on Linux) prints `600`. Claude gets no result from the resend. The new run's `meta.json` holds `"aspect_ratio": "16:9"` and `"size": "2K"` under `arguments`
- When the resent run has not started within 15 seconds, the editor closes and a toast naming the run reads `The resend started and will appear in the gallery.` and fades after 10 seconds; the run shows once it starts
- Step 4 starts nothing: the editor stays open, and an error toast naming the run reads `run <id>'s image folder /tmp/resend-check is gone`. It stays until you close it, click **Resend** again, close the editor or delete the run

**Retry a failed frame:**

1. Unset one provider's API key in the shell that starts Claude Code (`unset XAI_API_KEY`), start it, and run `/generate-image a paper boat`. Close the gallery page while it runs, so the run makes no **Retry failed** offer
2. Open the page again and select the run's xAI frame: it reads `xai exited 1 before reporting a result; its error output says why`, and the inspector shows that text with a **Retry** button. Tab to the button: a screen reader reads `Retry xAI, button`
3. Create the file the frame would save, `touch <output base>-xai.png`, and click **Retry**
4. Run `rm <output base>-xai.png`. Give the gallery server the key: stop it (`LC_ALL=C pkill -f 'gallery-server.py serve'`), start Claude Code with the key set, and run `/generate-image a paper cup`, which starts the server again. Then select the first run's xAI frame and click **Retry** in the inspector twice in quick succession
5. Click **Delete run…** in the inspector

**Expected:**

- Step 3 starts nothing: an error toast reads `xAI · “a paper boat”` over `<output base>-xai.png already exists, and nothing is overwritten`, and stays until you close it or click **Retry** again
- After step 4 the frame shows Generating, then the image, in the same run, and `<output base>-xai.png` exists with mode `600`. The second click either finds no button or shows an error toast, naming the frame, that the run is still generating and that stays until you close it, and `resend-logs/` gains one log, not two
- Step 5's dialog lists `<output base>-xai.png` with the run's other images, and **Delete** deletes it
- A run whose process died while a provider was generating, a run still working, and an older run without recorded arguments show no **Retry** in the inspector for their failed frames

**A server of another version:**

1. With the page open, stop the gallery server (`LC_ALL=C pkill -f 'gallery-server.py serve'`) and start one that reports another version from the plugin's folder: `python3 -I scripts/gallery-server.py serve --root ~/.local/state/claude-image-generation/gallery --version 9999.1.1` (the folder `IMAGE_GALLERY_DIR` names, when set)
2. In the page's developer console, run `sessionStorage.setItem('gallery-reloaded-for', '9999.1.2')`
3. Stop the server again and start it with `--version 9999.1.2`
4. Stop it, then start a run from Claude Code

**Expected:**

- After step 1 the page reloads once, by itself, and shows the runs as before
- After step 3 the page does not reload: a toast with no close button reads `The gallery server is now version 9999.1.2: reload the page` and stays until you reload, and the runs stay as they were
- After step 4 the run starts a server of the plugin's own version, and the page reloads once and shows the run

**Toasts:**

1. Open the page while the gallery server runs, with runs on it, and reload it
2. Stop the server (`LC_ALL=C pkill -f 'gallery-server.py serve'`) and wait 10 seconds. Close the toast at the bottom right, wait 10 seconds more, then start a run from Claude Code
3. Stop the server again. Select a frame and click **Reveal in Finder** in the inspector twice, then do the same for four other frames. Then click **Delete run…** for a finished run
4. Cancel the dialog, open the loupe, click a toast's text, press Tab until the focus reaches a toast's close button, press Enter, then press Esc
5. Click **Light**, then **Dark**, and look at the toasts each time
6. Turn on System Settings > Accessibility > Display > Reduce motion, start the server with a run, and click **Copy prompt**
7. With VoiceOver on, click **Copy prompt**, then stop the server and click **Reveal in Finder**, then open the loupe and press R

**Expected:**

- After step 1 no toast shows, and the top line has no word for the connection
- In step 2 a toast reads `Reconnecting…` and stays; once closed it does not come back while the page keeps trying. When the run starts the server again, a toast reads `Live` and fades after 3 seconds, and the run shows
- In step 3 `Reconnecting…` shows again, and each frame's toast names its provider and the start of its run's prompt over `Could not reach the gallery server.` in red. The second click on the first frame leaves one toast for that frame, not two. The fifth frame's toast takes the place of the first frame's, so four frames' toasts show, and `Reconnecting…` stays with them; each stays until closed. With the delete dialog open, the toasts show above its dimmed backdrop, not dimmed themselves, and their close buttons work
- In step 4 the click on the toast leaves the loupe open. Tab reaches the toasts' close buttons and cycles back into the loupe; Enter closes that toast and the focus goes back to the loupe, and Esc closes the loupe
- In step 5 the toasts follow the theme, their text readable in both
- In step 6 the toast shows and goes at once, without sliding or fading
- In step 7 VoiceOver reads `Copied the prompt.` once it finishes what it is reading, and each error at once, the one over the loupe too

**Layout:**

1. Run `/generate-image a glass bird, with xAI only`, then `/generate-image a clay bowl, with OpenAI and OpenRouter only`, then `/generate-image a wide banner, aspect ratio 21:9`
2. Reload the page
3. Narrow the window to 900 pixels or narrower, then to 720 pixels or narrower, then widen it again

**Expected:**

- The page shows the wall with the filmstrip along its foot, and two panels that float over the wall: the rail at its top left and the inspector at its top right, each as tall as what it holds. The wall keeps clear of both. The wall's rows hold the frames of several runs, newest run first, and each row fills the wall's width edge to edge
- Each frame has its image's shape: the 21:9 run's frames are wide and short, and a square image is square. A slim spine stands at the left of each run's first frame, with the run's state mark, its start time and the first words of its prompt; pointing at a frame lights its run's spine. The xAI run shows one frame, and the second run shows OpenAI then OpenRouter
- Before an image loads, its frame takes the shape the run asked for, and once it loads, its own. After step 2 the wall lays out at once at the images' shapes, with no frame changing shape as its image loads
- A frame with an image shows nothing but the image; pointing at it shows the caption over its foot. Each caption, and each toggle under Providers, shows the provider's mark before its name in the text's color, in light and in dark: the four-pointed star for Gemini, the Blossom for OpenAI, the SpaceX X with its swoosh for xAI, and the arrows for OpenRouter
- In step 3, at 900 pixels or narrower the inspector docks along the window's foot, the filmstrip stands over it, and the rail still floats at the top left; at 720 pixels or narrower the filmstrip hides and the rail turns into rows of chips

**Panels:**

1. In a window about 1600 pixels wide, scroll to the top and select the first frame. Click the button at the right of the rail's title row, then click the rail's pill. Do the same with the inspector's button and its pill
2. Click a frame, then press [ twice and ] twice. Tab to the inspector's collapse button and press Enter, then press ] with the focus on its pill
3. Press [ to collapse the rail, then press \ with the focus still on the inspector's collapse button. Wait for the toast to go and press \ again. Press \ once more, then ]
4. Collapse the inspector too, then press Tab from the rail's pill until the focus comes back round
5. Open both panels. At the top of the page, select the first frame, press [, and start a run from another session. Then press [ to open the rail, select a frame in the lowest row that shows whole, and press [ again
6. Scroll down, select a frame in the middle of the window, and press [ twice. Then, with the rail collapsed, press Up until a run's first frame scrolls in from the top
7. Drag the inspector by its title bar to the middle of the window and let go. Then drag it as far as it goes past the window's left edge, then past its top. Reload the page, with the rail still collapsed, then double-click the inspector's title bar
8. Drag the inspector to the middle of the window again, then narrow the window to 899 pixels. Try to drag the inspector by its title bar, click **Copy prompt** and press ] before the toast fades. Scroll to the end of the wall, select a frame in the lowest row that shows whole, then click the inspector's pill. Narrow the window to 719 pixels and press [, then widen it to 1600 pixels again
9. Block site data for the page's address in the browser's site settings and reload the page. Collapse the rail and reload again, then allow site data again

**Expected:**

- In step 1 the rail fades to a pill at the window's top left with the wall's mark, Gallery and the project in view. The wall widens into the rail's room, its top line moves down below the pill, and the page stays at its top. A click on the pill opens the rail and puts the focus on its collapse button. The inspector does the same at the top right, and its pill shows a thumbnail of the selected frame's image and Inspector
- In step 2 [ collapses the rail and opens it again, and ] does the same for the inspector, and the focus does not move. Enter on the collapse button collapses the inspector and the focus goes to its pill; ] on the pill opens the inspector and the focus goes to its collapse button
- In step 3 \ hides the rail's pill and the inspector, the wall takes the window's whole width, the focus goes to the wall, and a toast reads `Panels hidden. Press \ to bring them back.` and fades after 4 seconds. \ again brings back the rail's pill and the open inspector. After the third \, ] brings them back too, with the inspector open
- In step 4 Tab reaches both pills and never a project, a toggle, a switch or a button of a collapsed panel
- In step 5 the page stays at its top after the first [, with the top line in full below the rail's pill, and the new run shows at the top of the wall with no `N new` chip. After the last [, the page scrolls only when the rows pushed the selected frame off screen, and then just far enough to show it whole
- In step 6 the selected frame keeps its place on screen each time while the rows around it reflow. Up stops with the run's first frame below the rail's pill, its spine's mark in full view
- In step 7 the inspector follows the pointer and stays where you let it go, and the wall takes the room it had at the top right. Past the left edge at least 120 pixels of its width stay in the window, and past the top its whole title bar does. After the reload the rail is still collapsed and the inspector stands where you last dropped it. The double-click puts it back at the top right, and the wall makes room for it again
- In step 8 at 899 pixels the inspector docks along the window's foot with the filmstrip over it, its title bar does not drag, and the rail's pill stays at the top left. ] collapses the inspector to a pill at the window's bottom right, above the filmstrip, and the wall takes its room along the foot. The toast stands above that pill. At the end of the wall the last row stops above the pill, and the click on the pill opens the inspector and scrolls the page just far enough that the selected frame shows whole above the filmstrip. At 719 pixels the filmstrip hides, the rail shows as rows of chips, and [ does nothing. Back at 1600 pixels the rail's pill shows again and the inspector stands where you dropped it
- In step 9 both panels start open and the inspector at the top right. The rail collapses, and the second reload opens it again

**Group by day:**

1. Select a frame and switch **Group** from **Run** to **Day**. Check the local day headings, the absence of spines and the same selection in the wall and inspector.
2. Scroll to an older frame and start a run from another session. Check that the older frame stays in place and the new run appears under Today with Working on its frames.
3. Reload and check that **Day** stays selected. Switch to **Run** and check that spines return and the current frame stays in view.
4. Switch to **Day** again and select a frame of an older run. With one provider's API key unset, as in **Retry a failed frame**, run `/generate-image a paper kite` with the page open. Check that a slim upright **Retry failed** button stands at the left of the new run's first frame with its time left counting down, while the inspector still shows the older run, and that VoiceOver reads it as Retry failed, the failed provider and the start of the prompt. Start a second run from another session during the offer, so the offering run is no longer first in Today, and drag **Image size** until the offering run's first frame starts a row: the button stands with that frame, never alone at the end of the row above. Press Tab from the rail until the focus reaches that button, then press Enter, and check that the failed provider runs again and the button goes once the offer closes. Switch to **Run** during an offer and check that the button leaves the wall and the spine shows the offer.

**Selection and inspector:**

1. Click a frame of a finished run, then press Right, Left, Down, Up, End and Home
2. Press Tab from the rail until the focus reaches the wall, then press Tab once more
3. Select a frame with an image and check the inspector, then a failed frame, then a frame at work
4. Double-click a frame; close the loupe with Esc. Press Enter on the selected frame, press Right in the loupe, and press Space
5. Click the inspector's preview, then **Open**; close the loupe each time
6. Click a run's spine

**Expected:**

- In step 1 the click selects the frame: a ring in the signal color surrounds it, its run's spine stands out, and the inspector shows it, without the loupe opening. Right and Left move to the next and the previous frame in the wall's order, across runs; Down and Up move to the nearest frame across in the row below and above; End and Home go to the last and the first frame. A frame the keys reach off screen scrolls just into view, clear of the filmstrip
- In step 2 the wall takes one Tab stop, the selected frame, and the next Tab goes to the filmstrip's current run
- In step 3 the inspector shows the frame large at its shape, with the run's **Retry failed** offer above it while the offer lasts, then **Open**, **Reveal in Finder**, **Full size** and **Delete image…**, the run's whole prompt with **Copy prompt** and **Edit prompt**, and **Details** with the provider, model, seconds, cost (`Not recorded` for a run older than the cost feature), pixel size, project and file name. For the failed frame it shows the status, the whole error text, selectable, and **Retry** when the server offers it. For the frame at work its time counts up, and the **Run** heading reads Working and `Updated N s ago`, counting up
- In step 4 the double-click and Enter open the loupe; Esc selects the double-clicked frame again, and Space selects the frame the loupe moved to, with the focus on it
- In step 5 each opens the loupe on the selected frame
- In step 6 the run's first frame takes the selection

**Filmstrip:**

1. With ten runs or more on the page, click a run in the filmstrip
2. Press Right, then Left, then Tab away and back
3. Click a frame, then press J three times, then K
4. Scroll the wall far down, then press K until the first run is selected
5. Turn the mouse wheel over the filmstrip

**Expected:**

- In step 1 the wall scrolls to that run and selects its first frame, and the filmstrip outlines the run's button. Each button shows a small square thumbnail per frame, a dot for a frame at work, a cross for a failed frame, hatching for a stopped one and a dash for an image the page cannot show, over the run's state (none for Done) and its start time
- In step 2 Right and Left select the next and the previous run's first frame and keep the focus in the filmstrip. The filmstrip takes one Tab stop, the current run's button
- In step 3 J selects the first frame of the next run, scrolling the wall to it when off screen, and K the previous run's; the current run's button stays in view in the filmstrip. J and K do nothing while the focus is in the prompt editor, the slider or a radio button
- In step 4 the wall scrolls back up with each step
- In step 5 the filmstrip scrolls sideways when it holds more runs than it shows

**Image size:**

1. With runs that include a failed frame and a frame at work on the page, drag **Image size** at the end of the top line to its left end, then to its right end, then back to the middle
2. Tab to the slider and press Left and Right. Then click an empty part of the page and press - and =, then + (Shift+=)
3. Scroll down so a frame sits partway down the window, point at it, hold Ctrl and turn the scroll wheel, then pinch on the trackpad. On macOS, hold Cmd and turn the wheel too
4. Reload the page
5. Drag the slider to its right end, narrow the window by half, press =, then widen it again
6. Narrow the window to 720 pixels or narrower
7. In the page's developer console, run `localStorage.setItem('gallery-frame-size', '50')` and reload, then the same with `'abc'`

**Expected:**

- After step 1, at the left end the last row of the wall is 96 pixels high and every other row grows to fill the wall's width, up to about 154 pixels (1.6 times 96). Below 200 pixels a failed frame shows its status but no message, a frame at work no usual time, and no caption shows a model; at 200 pixels and up each comes back. At the right end the slider's value is the wall's width: a square image that is not a run's first frame fills the wall's width, and a run's first square image falls short of it by the spine's room
- In step 2 each key press moves the slider's value by 16 pixels and the rows' height follows it, the last one up stopping at the width of the wall, and a screen reader reads the slider as `Image size` with its value in pixels; - and = do the same, and do nothing while the focus is in the prompt editor
- In step 3 the rows grow and shrink with the wheel and the pinch, the page itself does not zoom (the browser shows no zoom level), and the frame under the pointer stays in place on screen
- After step 4 the rows and the slider keep the height from before the reload
- In step 5 the rows follow the window down to the narrower width, = leaves them so, and they come back to the greater height when it widens again
- After step 6 the slider still shows on the top line, under the project chips, and still works
- After step 7 the page starts at 272 pixels both times

**Provider filter:**

1. With the runs from the layout steps and a run of all four providers on the page, click **xAI** under Providers in the rail, or tab to it and press Space
2. Click **Gemini**, **OpenAI** and **OpenRouter** too
3. Turn every provider back on but xAI, pick a project in the rail, and reload the page
4. Open **Delete project…**, then, with a gone run that has an xAI frame in the project, **Clear N gone runs…**, and cancel each. Then pick a project with no xAI run and open **Delete project…** again
5. Narrow the window to 720 pixels or narrower

**Expected:**

- After step 1 the xAI toggle's box empties and its name dims, and a screen reader reads it as a toggle button that is not pressed. Every xAI frame hides, in the wall and in the filmstrip, the rows close up, a run of xAI alone hides, and the counts in the rail and on the top line drop by the runs that hid. Tab shows a focus ring on each toggle
- After step 2 the page reads `Every provider is turned off. Turn one on under Providers to see its runs.`
- After step 3 the page shows the same project with xAI still off
- Step 4's bodies end `It includes the images of xAI, which the provider filter hides. This can’t be undone.` and `It includes the frames of xAI, which the provider filter hides. This can’t be undone.`, and the files the project's dialog lists include the xAI images. **Clear N gone runs…** counts the same as with every provider on. The project with no xAI run gets no such sentence, and with every provider on, neither sentence shows
- After step 5 the toggles show as a row of chips under the project chips, and still work

**Theme switch:**

1. Click **Light**, then **Dark**, then **Auto** at the bottom of the rail, and switch the system between light and dark mode after each
2. Pick **Dark** and reload the page

**Expected:** Light and Dark keep their colors whatever the system's mode, Auto follows it, and the reload keeps Dark.

**Loupe:**

1. Double-click an image, or select it and press Enter
2. Press Left and Right, then Up and Down, then R, then Tab until the focus wraps
3. Press Esc; open the loupe again and press Space; open it again and click outside the image
4. Open the loupe on a PNG, press ⌘C (Ctrl+C off macOS), and in Preview click File > New from Clipboard. Then click the loupe's **Copy image** button (screen readers read `Copy image`) and do the same
5. Open the loupe on a JPEG or WebP image (save one with `--output` ending in `.jpg` or `.webp`), press ⌘C, and paste into Preview the same way
6. Select a few words of the loupe's prompt with the mouse, press ⌘C, and paste into a text editor
7. Point at a detail of the image, turn the scroll wheel both ways, then pinch on the trackpad both ways
8. On an image larger than the loupe at its actual size (a 4K one), press 1 and take a screenshot of the loupe (⌘⇧4, then Space and click the window). Press 0, then 1 again, drag the image to its bottom edge and let go, press ⌘C, then press F
9. Zoom in with the scroll wheel until the image overflows the loupe, press Shift and each arrow key a few times, then Right alone. Press 0, then Shift and Left
10. Press G, then H, then Right and Left. Then press Esc and open the loupe again
11. Turn on System Settings > Accessibility > Display > Reduce motion, and zoom with the wheel and with 1 and 0

**Expected:**

- The loupe shows the image large, a line with its provider, model and seconds, and the run's whole prompt
- Left and Right move across the run's providers that have an image; Up and Down move to the nearest run above or below with an image, the same provider's when it has one
- R reveals the file in Finder (its folder on Linux), and Tab keeps the focus inside the loupe
- Esc, Space and a click outside the image each close it and select the frame the loupe showed
- After step 4, each time a toast names the image's provider and run, reads `Copied the image.` and fades after 4 seconds, and Preview opens a new document with the image at its own pixel size. Nothing else goes on the clipboard: pasting into a text editor pastes nothing
- After step 5 Preview shows the JPEG or WebP image too
- After step 6 the paste is the selected words, and the clipboard holds no image
- In a browser that refuses the clipboard (Safari with the page in the background, or a denied clipboard permission), an error toast reads `The browser did not allow copying the image.` in red and stays until you close it or copy again, the image or a prompt
- In step 7 the image grows and shrinks around the detail under the pointer, which stays under it; the page behind neither scrolls nor zooms. Zooming out stops at the fitted size, or at the actual size when that is smaller, and zooming in stops at 8 times the actual size. The caption and the loupe's buttons stay in view, and the zoomed image never covers them
- In step 8, in the screenshot the image is as many pixels wide as the file (`sips -g pixelWidth <file>`). 0 and F fit the whole image again. While zoomed in, the pointer is a hand, a drag moves the image without leaving a gap at an edge the image overflows, and the loupe stays open when you let go; no ghost copy of the image follows the pointer. The `Copied the image.` toast leaves the image and the caption where they were
- In step 9 each Shift and arrow key moves the view a tenth of the loupe that way, Shift+Right showing more of the image's right side, and stops at the image's edge with no gap. Right alone moves to the next provider's image, opened fitted. Fitted, Shift and Left do nothing
- In step 10, G turns the image gray and H mirrors it, and the **Grayscale** and **Flip horizontally** buttons show filled while on; a screen reader reads each as a toggle button, selected or not. Right and Left keep both on, and each image opens fitted. After Esc and reopening, both are off
- In step 11 the zoom changes at once, as it does with Reduce motion off

**Drag out:**

1. In Chrome or Arc, drag a frame's image from the wall onto the desktop, then the inspector's preview. Then run `xattr -l` and `mdls -name kMDItemWhereFroms` on the new file
2. In Chrome or Arc, drag a frame's image into a TextEdit document, then into a Notes note
3. In Chrome or Arc, select a frame, and drag the inspector's **Full size** button into the TextEdit document. Then open the loupe and do the same with the loupe's **Open full size** button
4. In Chrome or Arc, open the loupe on an image smaller than the loupe on both sides (a 512 px image in a full-screen window), drag it onto the desktop, then zoom in with the scroll wheel a little, with the image still inside the loupe, and drag it onto the desktop again. Then zoom in until the image overflows the loupe and drag it
5. Copy the page's address from Chrome or Arc into Safari, drag a frame's image into a plain-text TextEdit document (**Format > Make Plain Text**), then drag the inspector's **Full size** button into it. Then do the same in Firefox

**Expected:**

- After step 1 each drag puts a file of the image on the desktop, named like `0.jpg`, and `cmp` finds it equal to the file the frame shows (the inspector's **Reveal in Finder** shows it). `xattr -l` shows `com.apple.quarantine` as `0081;<hex time>;Chrome;`, its last field (the id of a quarantine event, under which macOS keeps a download's address) empty, and `mdls` prints `kMDItemWhereFroms = (null)`
- In step 2 no address and no text goes in; a rich-text document may take the image itself
- In step 3 nothing goes in, and no copy of the button follows the pointer
- In step 4 the first two drags each put a file of the image on the desktop, and the loupe stays open. With the image overflowing, the drag moves the image, and no copy of it follows the pointer
- In step 5, in Safari and in Firefox, no address and no text goes into the plain-text TextEdit document. Nobody has checked these two browsers yet: an address there means a drag hands the page's token to other apps in that browser, and the drag sentence in `docs/GALLERY.md` must say so

### 3.8 Tack Board

**Setup:** A new Claude Code session on a Mac with Tack open and its command on `PATH`, `IMAGE_DISPLAY` unset, **Image display** in `/config` on `auto`, `python3` 3.9 or later, and keys for Gemini and xAI. Costs three images.

1. Run `/claude-image-generation:generate-image a red kite over a beach, with Gemini and xAI only`, and stay in the terminal while it draws
2. Close the board's window, then run `/claude-image-generation:generate-image a blue kite over a beach, with xAI only`
3. Run `tack list <board>` with the path the run printed
4. Run `/claude-image-generation:gallery`, select the blue kite and delete it with **Delete image…**

**Expected:**

- In step 1 nothing shows until both providers finish. Then the board opens in Tack behind the terminal, with the two images side by side, labelled such as `1A Gemini ≈ $0.0336` and `1B xAI $0.022`. Claude calls the images by those labels, and no gallery page opens
- In step 2 the window stays closed
- Step 3 lists two rounds, the second with one image, `2A xAI` and its cost
- In step 4 the gallery opens with both runs. After the delete, `tack list <board>` still lists `2A`

## 4. Edge Cases

### Missing API Key at Runtime

1. Unset the API key for the selected provider
2. Run `/generate-image a test`
3. Select the provider whose key is missing

**Expected:** The script exits with code 1 and prints "Error: <VAR> environment variable is not set". The task should reflect the error.

### Invalid Arguments

1. Run the script with an unsupported `--mode` value:
   ```bash
   bash scripts/gemini.sh --mode transform --prompt "test" --output /tmp/test.png
   ```
   The scripts handle an unsupported mode differently:
   - `gemini.sh` and `xai.sh` do not check `--mode`; any value other than `edit` runs a normal generation.
   - `openai.sh` sends no request and exits 1 with `OpenAI API returned HTTP :`, since neither its generate nor its edit branch runs.
   - `openrouter.sh` exits 1 with "Error: --mode must be 'generate' or 'edit'".

2. Run with an unreachable output path:
   ```bash
   bash scripts/gemini.sh --mode generate --prompt "test" --output /root/noperm/test.png
   ```
   **Expected:** mkdir fails or write fails, script exits with error.

### API Errors

1. Set an invalid API key (e.g., `export GEMINI_API_KEY="invalid"`)
2. Run a generation
3. **Expected:** Script prints `Gemini API returned HTTP 4xx: <error message from the API>`

### Rate Limiting

1. Trigger many requests rapidly (or simulate HTTP 429)
2. **Expected:** The script retries a 429 up to three times first; if it still fails, it prints the HTTP 429 error and the API error message. Try again later or use another provider.

### Large Input Image (Gemini)

1. Provide an image larger than 7 MB as `--input-image`
2. **Expected:** The API may reject it. The script reports the HTTP error and API message.

### Nonexistent or Non-Image Input

1. Run edit mode with a path that does not exist, then with a text file named like an image:
   ```bash
   bash scripts/gemini.sh --mode edit --prompt "test" --input-image ./nonexistent.png --output /tmp/test.png
   printf 'not an image\n' > /tmp/notes.png
   bash scripts/gemini.sh --mode edit --prompt "test" --input-image /tmp/notes.png --output /tmp/test.png
   ```
2. **Expected:** both exit 1 before any API call, with `Error: --input-image is not a readable file: ./nonexistent.png` and then `Error: --input-image is not a PNG, JPEG, WebP or GIF image: /tmp/notes.png`. The API key check runs first, so set `GEMINI_API_KEY` to any value. The output check runs next, so make sure `/tmp/test.png` does not exist.

### Existing Output Path

1. Put a file and a dangling symlink where the scripts would save:
   ```bash
   printf 'OLD IMAGE' > /tmp/taken.png
   ln -sf /tmp/nowhere.txt /tmp/dangling.png
   GEMINI_API_KEY=any bash scripts/gemini.sh --mode generate --prompt "test" --output /tmp/taken.png
   GEMINI_API_KEY=any bash scripts/gemini.sh --mode generate --prompt "test" --output /tmp/dangling.png
   ```
2. **Expected:** both exit 1 before any API call, with `Error: --output already exists, refusing to overwrite it: /tmp/taken.png` and then the same for `/tmp/dangling.png`. `/tmp/taken.png` still reads `OLD IMAGE`, and `/tmp/nowhere.txt` does not exist.

## 5. Checklist Summary

| Test | Type | What to verify |
|------|------|----------------|
| Missing required flags | Automated / Manual | Exit code 1, usage printed |
| Missing API key env var | Automated / Manual | Exit code 1, clear error message |
| Unknown flag | Manual | Exit code 1, "Unknown option" |
| Model env var override | Manual | Correct model name in stderr |
| `--model` flag override | Manual | Flag takes precedence over env var |
| Single-provider generation | Feature | Image file created, valid PNG |
| Single-provider editing | Feature | Edited image created, original untouched |
| Multi-image edit payloads | Automated | gemini inlineData count, openai `image[]` fields, xai `images` array length |
| Gemini generate with references | Automated / Manual | inlineData parts present in generate-mode payload |
| Input-image caps | Automated / Manual | Exit 1 over cap: 14 gemini / 16 openai / 5 xai |
| run-all `--input-image` forwarding | Automated | Every repeated flag reaches each provider (edit mode) |
| All-providers parallel | Feature | One task tracking the parallel run, three output files, all completed |
| Output directory creation | Feature | Nonexistent directory is created |
| Invalid API key | Edge case | HTTP error reported, script exits 1 |
| Nonexistent input image | Edge case | Script exits with error |
| Unreachable output path | Edge case | Script exits with error |
| Existing output path | Automated / Manual | Exit 1 before any API call; the file, the symlink and its target unchanged |
| Rate limit (HTTP 429) | Edge case | Error reported with API message |
