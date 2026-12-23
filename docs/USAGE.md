# Using the plugin

The slash command, the agent, the generate tool and reference images, with examples. The [README](../README.md) covers install and the first run. [REFERENCE.md](REFERENCE.md) lists the flags, variables and defaults, and [GALLERY.md](GALLERY.md#settings) the gallery's variables.

## Slash command

```text
/claude-image-generation:generate-image a golden retriever in a field of sunflowers
/claude-image-generation:generate-image --edit ./photo.png remove the background and make it transparent
```

Without the [generate tool](#generate-tool-function-hooks-early-access), the command prompts you to select a provider (Gemini, OpenAI, xAI, OpenRouter, or all in parallel) and an output path.

`/claude-image-generation:gallery` opens the [browser gallery](GALLERY.md#open-the-gallery-yourself), which has the runs from your Tack boards too.

## Agent (automatic)

The `image-generator` agent triggers automatically when conversation context involves image creation. It handles provider selection, parallel generation, and result delivery without requiring the slash command.

## Generate tool (function hooks, early access)

On Claude Code builds with function hooks, the plugin also registers a tool, `mcp__claude-image-generation__generate`. The model calls it with a typed input instead of writing a `bash scripts/run-all.sh ...` line:

| Field | Required | Meaning |
|-------|----------|---------|
| `prompt` | yes | What to draw, or how to change the input images |
| `providers` | no | Any of `gemini`, `openai`, `xai`, `openrouter`; omitted, the `Default providers` setting |
| `outputBase` | no | Path without extension, anywhere on disk; each provider saves `<outputBase>-<provider>.png`. Omitted, `<Output directory>/image-<timestamp>` |
| `inputImages` | no | Images to edit; any entry switches to edit mode |
| `aspectRatio` | no | `W:H` such as `16:9` or `19.5:9`, for every provider (see [Aspect Ratio and Size](REFERENCE.md#aspect-ratio-and-size)) |
| `size` | no | `1K`, `2K` or `4K`, for every provider (see [Aspect Ratio and Size](REFERENCE.md#aspect-ratio-and-size)) |

The tool runs `scripts/run-all.sh`, so the Tack board, the gallery, the streaming pane and the retry offer work as they do for the slash command. It answers with a `saved` or `missing` line per expected file, the exit code, and whatever the providers printed. For a run on a [Tack board](REFERENCE.md#tack-boards), which makes no retry offer, the answer also has each image's label and the board's path. When no provider saved a file it refuses the call, with the same text.

The tool also refuses a call that fails a field check before anything runs: a blank prompt, a prompt over 100,000 bytes or with a null character (U+0000), a field of the wrong type, an unknown provider or one named twice, an `outputBase` that is blank, ends in `/`, or ends in `.png`, `.jpg`, `.jpeg` or `.webp` (any case), a control character in `outputBase` or an `inputImages` path, an aspect ratio that is not `W:H` with whole or decimal sides above zero (so xAI's `auto` needs the scripts), or a `size` other than `1K`, `2K` or `4K`.

The tool never overwrites a file. When any `<outputBase>-<provider>.png` it would save already exists, as a file or as a symlink (a dangling one too), it refuses the call before any provider runs and names each such path. Choose another `outputBase`, or move the old files away first. The scripts keep the same rule on their own (see [Direct script usage](REFERENCE.md#direct-script-usage)).

A call runs for at most ten minutes, the most the engine allows a process. That covers the slowest provider plus the 45-second retry offer.

With `IMAGE_DISPLAY=pane`, outside tmux the tool shows no inline preview: it sends the providers' terminal image output to `/dev/null` (through `DISPLAY_IMAGE_TARGET`), so the images do not land on Claude Code's own screen. Inside tmux they stream into the pane as usual.

Three rows in `/config` set its defaults:

| Setting | Values | Default |
|---------|--------|---------|
| Default providers | `all` (gemini, openai, xai), `gemini`, `openai`, `xai`, `openrouter` | `all` |
| Image display | `auto`, `tack`, `gallery`, `pane`, `none` (see [Image Display](REFERENCE.md#image-display)) | `auto` |
| Output directory | any path, relative to the session's working directory | `.` |

The slash command, the agent and the skill use the tool whenever the session offers it, and skip the provider and path questions. They fall back to running the scripts through Bash on builds without it, or when a request needs an option the tool does not take (quality, transparent background, a specific model, or another per-provider flag).

## Reference images and multi-image composition

Each `--input-image` must be a PNG, JPEG, WebP or GIF file. The scripts copy each one into a private temp folder, read the type from the copy's first bytes, not the name, and send that copy as that type, so a file changed after the check is not what gets sent. A path that is not a readable file, or a file of any other kind, exits with code 1 before any API call.

`--input-image` is repeatable on all four scripts. Passing more images than a provider supports exits with code 1 before any API call:

| Provider | Max images | Modes |
|----------|------------|-------|
| Gemini | 14 | `generate` (references for a fresh composition) and `edit` |
| OpenAI | 16 | `edit` only (its generation endpoint takes no images) |
| xAI | 5 (older models than `grok-imagine-image-2.0` take 3; the API refuses the rest) | `edit` only |
| OpenRouter | model-dependent | `generate` and `edit` (input images attached as chat image parts, or as `input_references` on the images endpoint) |

```bash
# Gemini: compose a new image from reference images (generate mode)
bash scripts/gemini.sh \
  --mode generate \
  --prompt "a product shot combining the chair from the first image with the fabric of the second" \
  --input-image ./chair.png \
  --input-image ./fabric.png \
  --output ./composite.png

# OpenAI: multi-image edit
bash scripts/openai.sh \
  --mode edit \
  --prompt "place the logo from the second image onto the mug in the first" \
  --input-image ./mug.png \
  --input-image ./logo.png \
  --output ./branded.png

# xAI: multi-image edit
bash scripts/xai.sh \
  --mode edit \
  --prompt "blend both scenes into one panorama" \
  --input-image ./left.png \
  --input-image ./right.png \
  --output ./panorama.png

# All providers in parallel: a multi-image edit
bash scripts/run-all.sh \
  --mode edit \
  --prompt "combine these" \
  --input-image ./ref-a.png \
  --input-image ./ref-b.png \
  --output-base ./combined
```

Gemini's flat 14-image budget is best composed as up to 6 object + 5 character-consistency + 3 style-reference images. There is no API field to tag an image's role — the model infers it from the prompt, so state which images are objects, characters, or style references.

`run-all.sh` forwards every `--input-image` to each selected provider, in either mode. In `--mode generate`, Gemini and OpenRouter use them as references. OpenAI and xAI send no input image in generate mode, but they still check each file and refuse more images than they take (16 and 5) before any API call, so a generate run with more references than that fails for them while the others run.
