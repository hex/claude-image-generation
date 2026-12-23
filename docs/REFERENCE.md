# Reference

Every model, flag and default, and the variables you set, except the gallery's own, which are in [GALLERY.md](GALLERY.md#settings). The [README](../README.md) covers install and the first run, [USAGE.md](USAGE.md) the workflows and [GALLERY.md](GALLERY.md) the browser gallery.

- [Requirements](#requirements), [provider status](#provider-status) and [provider comparison](#provider-comparison)
- [Model selection](#model-selection) and [model fallback](#model-fallback)
- [Image display](#image-display) and [Tack boards](#tack-boards)
- [Aspect ratio and size](#aspect-ratio-and-size)
- [Direct script usage](#direct-script-usage) and [retries](#retries)

## Requirements

- `curl` -- HTTP requests to provider APIs
- `jq` -- JSON construction and parsing
- `base64` -- Image data encoding/decoding (included in macOS and most Linux distributions)
- `python3` 3.9 or later -- the browser gallery (without it, images show as with `IMAGE_DISPLAY=pane`) and the costs on a Tack board
- At least one API key: `GEMINI_API_KEY`, `OPENAI_API_KEY`, `XAI_API_KEY`, `GROK_API_KEY`, or `OPENROUTER_API_KEY`

**Optional (for [Tack boards](#tack-boards)):**
- [Tack](https://github.com/hex/Tack) with its `tack` command -- needs macOS 27 and Apple silicon

**Optional (for Sixel image display):**
- `img2sixel` (from libsixel), `chafa`, or `magick` (ImageMagick 7) -- any one of these enables Sixel terminal display
- Install via: `brew install libsixel`, `brew install chafa`, or `brew install imagemagick`

## Provider status

```
/claude-image-generation:status
```

Shows one row per provider: whether the environment holds its API key, whether the provider accepts the key, and whether the model the plugin would use is in the provider's live model list:

```
provider    key                           model listed  model
gemini      accepted                      yes           gemini-3.1-flash-image (GEMINI_IMAGE_MODEL)
openai      rejected (HTTP 401)           not checked   gpt-image-2.6-sunburst
xai         accepted                      yes           grok-imagine-image-2.0
openrouter  not set (OPENROUTER_API_KEY)  not checked   google/gemini-nano-banana-3
```

Claude Code has a `/status` command of its own, so type the full name. The command runs `scripts/check-status.sh`, which you can also run yourself with `bash scripts/check-status.sh`. It sends GET requests only, which bill nothing, and passes each key to curl on stdin, never in its arguments.

| Column | Values |
|--------|--------|
| `key` | `not set (<variable>)`, `accepted`, `rejected (HTTP <code>)`, `no answer (curl exit <code>)`, `unexpected HTTP <code>` |
| `model listed` | `yes`, `no`, `not checked` (no accepted key), `unknown (list has more pages)`, `unreadable model list`, `no answer (curl exit <code>)`, `unexpected HTTP <code>` |
| `model` | The provider script's default model, or the `*_IMAGE_MODEL` override followed by the variable's name |

What the script asks each provider:

- **Gemini**: `GET /v1beta/models?pageSize=1000`. Gemini answers a bad key with HTTP 400, and other faults too, so a 400 counts as a rejected key only when `error.details[].reason` is `API_KEY_INVALID`.
- **OpenAI**: `GET /v1/models`.
- **xAI**: `GET /v1/image-generation-models`. The model may match an id or one of its aliases. xAI also answers a bad key with HTTP 400, which counts as rejected only when the error text names the API key.
- **OpenRouter**: `GET /api/v1/key` proves the key, since the model list answers without one, then `GET /api/v1/models?output_modalities=image`, the list that also holds the models that output only images. The model has to list `image` among its output modalities.

The script reads each default model and its override variable from the provider script's own `MODEL="${VAR:-default}"` line, so the two can't disagree. When that line is missing, or jq is not installed, it stops with an error and exits 1; otherwise it exits 0, whatever the rows say.

## Provider comparison

| Feature | Gemini | OpenAI | xAI | OpenRouter |
|---------|--------|--------|-----|------------|
| Default model | gemini-nano-banana-3 | gpt-image-2.6-sunburst | grok-imagine-image-2.0 | google/gemini-nano-banana-3 |
| Max resolution | 4K (via `--image-size`) | 3840 px long edge on gpt-image-2 and the 2.5 and 2.6 models (via `--size`) | 2K (via `--resolution`) | Model-dependent |
| Text rendering | Very good (under 25 chars) | Excellent | Good | Model-dependent |
| Transparent BG | No | Yes (png or webp only; preview on gpt-image-2) | No | Not exposed by `openrouter.sh` |
| Aspect ratios | 14 on Nano Banana 3 (default) and the Nano Banana 2 models / 10 on Pro | Any `WxH` up to 3:1 on gpt-image-2 and the 2.5 and 2.6 models | 16 options (incl. 21:9, 5:2, auto) | Model-dependent (`--aspect-ratio`) |
| Image editing | Up to 14 refs (generate + edit) | Up to 16 input images | `/v1/images/edits`, up to 5 images | Chat image parts or images-endpoint `input_references` (generate + edit) |
| Quality tiers | N/A | auto / low / medium / high, plus xhigh / max on the 2.5 and 2.6 models | low / medium / auto (2.0 only) | Not exposed by `openrouter.sh` |
| Thinking mode | Yes (`--thinking-level`) | No | No | Not exposed by `openrouter.sh` |
| Search grounding | Yes (Google Search) | No | No | Not exposed by `openrouter.sh` |
| Pricing | Token-based | Token-based | Per image (by resolution and quality on 2.0) | Per OpenRouter model |
| Cost in the gallery | Estimated | Estimated | Reported | Reported |
| Prompt revision | No | No | Yes (by chat model) | No |

## Model selection

Override the default model per provider via environment variables:

| Variable | Default | Purpose |
|----------|---------|---------|
| `GEMINI_IMAGE_MODEL` | `gemini-nano-banana-3` | Gemini model used for generation and editing |
| `OPENAI_IMAGE_MODEL` | `gpt-image-2.6-sunburst` | OpenAI model used for generation and editing |
| `XAI_IMAGE_MODEL` | `grok-imagine-image-2.0` | xAI model used for generation and editing |
| `OPENROUTER_IMAGE_MODEL` | `google/gemini-nano-banana-3` | OpenRouter model slug used for generation and editing |

Command-line `--model` flag on the scripts takes precedence over environment variables.

### Available Gemini models

| Model | Characteristics |
|-------|-----------------|
| `gemini-nano-banana-3` | Google's flagship image model, 14 aspect ratios (incl. extreme 1:4, 8:1), 1K-4K resolution, up to 14 reference images (default, "Nano Banana 3", GA since 2026-12-08) |
| `gemini-3-pro-image` | Pro tier, premium quality, 10 aspect ratios, up to 14 reference images ("Nano Banana Pro", GA since 2026-05-28) |
| `gemini-3.1-flash-image` | 14 aspect ratios (incl. extreme 1:4, 8:1), 512-4K resolution, thinking, Google Search grounding ("Nano Banana 2", GA since 2026-05-28) |
| `gemini-nano-banana-2.1` | Flash tier ("Nano Banana 2.1", released 2026-10-06), Google's replacement for `gemini-3.1-flash-image`; the model the plugin falls back to when the default is unavailable to the key |
| `gemini-3.1-flash-lite-image` | Cheapest tier ("Nano Banana 2 Lite") |
| `gemini-2.5-flash-image` | Previous generation, 1K only (earliest shutdown 2027-03-15; Google's replacement is `gemini-3.1-flash-lite-image`) |

The `-preview` IDs of the two GA models still answer as of 2026-09-02 but passed Google's earliest shutdown date (2026-06-25) and are gone from its model tables; pass the GA IDs.

### Available OpenAI models

| Model | Characteristics |
|-------|-----------------|
| `gpt-image-2.6-sunburst` | Built for detailed work and precise edits (default) |
| `gpt-image-2.6-flare` | The faster 2.6 model |
| `gpt-image-2.5-sunburst` | The model the plugin falls back to when the default is unavailable to the key |
| `gpt-image-2.5-flare` | The faster 2.5 model |
| `gpt-image-2` | Snapshot `gpt-image-2-2026-04-21` |

`gpt-image-1.5` and `gpt-image-1-mini` shut down on 2026-12-01 and are gone from `/v1/models` (checked 2026-12-09); OpenAI names `gpt-image-2.5-sunburst` or `gpt-image-2.5-flare` as their replacement. `gpt-image-1` shut down on 2026-10-23.

### Available xAI models

| Model | Characteristics |
|-------|-----------------|
| `grok-imagine-image-2.0` | Flagship since 2026-08-07: `--quality` low/medium/auto, up to 5 reference images, `21:9` and `5:2` ratios (default) |
| `grok-imagine-image` | Standard tier, 1K/2K resolution, 300 RPM, same endpoint; no `--quality` and no 21:9 or 5:2 |

xAI has also retired `grok-imagine-image-quality`, the quality mode launched 2026-05-06 that `grok-imagine-image-pro` redirected to after its own 2026-05-15 retirement: the API answered HTTP 404 for it on 2026-11-26.

### Available OpenRouter models

OpenRouter is a gateway, so `--model` (or `OPENROUTER_IMAGE_MODEL`) accepts any OpenRouter slug that supports image output. The Gemini models draw through chat completions. Chat completions answers `openai/gpt-image-2` and `x-ai/grok-imagine-image-2.0` with HTTP 404, and the script sends them on to OpenRouter's images endpoint (see [openrouter.sh](#openroutersh)). A few:

| Model | Characteristics |
|-------|-----------------|
| `google/gemini-nano-banana-3` | Gemini's "Nano Banana 3", which OpenRouter lists as the successor to Nano Banana 2.1, generation + editing (default) |
| `google/gemini-nano-banana-2.1` | Flash-tier Gemini image model ("Nano Banana 2.1"), generation + editing |
| `google/gemini-3.1-flash-image` | Fast Gemini image model, generation + editing |
| `google/gemini-3-pro-image` | Pro-tier Gemini image model, premium quality |
| `x-ai/grok-imagine-image-2.0` | xAI's flagship image model via OpenRouter |
| `openai/gpt-image-2` | OpenAI's `gpt-image-2` via OpenRouter; OpenRouter also lists `openai/gpt-image-2.6-sunburst`, `openai/gpt-image-2.6-flare` and the 2.5 models (`openai/gpt-5-image` and `openai/gpt-5-image-mini` are the older chat-image models) |

Browse the full list at [openrouter.ai/models](https://openrouter.ai/models?fmt=cards&output_modalities=image).

## Model fallback

When a provider's default model is unavailable to your key (unknown, retired, or not enabled for it), the script sends the same request once more with that provider's fallback model:

| Provider | Default | Fallback |
|----------|---------|----------|
| Gemini | `gemini-nano-banana-3` | `gemini-nano-banana-2.1` |
| OpenAI | `gpt-image-2.6-sunburst` | `gpt-image-2.5-sunburst` |
| xAI | `grok-imagine-image-2.0` | `grok-imagine-image` |
| OpenRouter | `google/gemini-nano-banana-3` | `google/gemini-3.1-flash-image` |

The script sends a model you name with `--model` or a `*_IMAGE_MODEL` variable as named and never falls back from it, so the error names the model to change.

The fallback runs only when the answer blames the model. That means HTTP 404, HTTP 403 (except on OpenRouter, where 403 means its moderation flagged the prompt), or HTTP 400 with a message saying the model does not exist or is not a valid model ID. A bad key, a bad parameter or a refused prompt fails the same way on any model, so it ends the run.

The script retries a 429 or 5xx on the same model (see [Retries](#retries)). A run sends at most two models; if the fallback fails too, the script reports the fallback's error.

On OpenRouter, when the fallback gets one of the two HTTP 404 messages that send a request on to the images endpoint (see [openrouter.sh](#openroutersh)), the run sends a third request, to `/api/v1/images` with the fallback model, and saves the image that request returns or reports its error.

The switch shows in stderr, for example `gpt-image-2.6-sunburst is unavailable to this key (openai, HTTP 400); drawing with fallback gpt-image-2.5-sunburst`. The line leaves out the API's own message, since xAI's names your account's team ID and stderr reaches pane logs and the tool result. In a streaming pane the provider's banner names the fallback model that drew the image.

Once the fallback answers HTTP 200, the script records that the default is unavailable to that key, even when that answer holds no image. The default's own unavailable answer is the evidence, and the fallback's 200 shows the account and endpoint work. Later runs send the fallback first, printing `gpt-image-2.6-sunburst is remembered as unavailable to this key; drawing with fallback gpt-image-2.5-sunburst`.

Verdicts live in `${XDG_CACHE_HOME:-~/.cache}/claude-image-generation/model-verdicts/`, one file per provider, default model and key digest; the key itself never touches disk. A fallback that answers with any other status leaves no verdict, since a refusal that covers the whole account would fail both models.

| Variable | Default | Purpose |
|----------|---------|---------|
| `IMAGE_AVAILABILITY_TTL` | `86400` | Seconds a verdict holds. `0` makes every run try the default first. |

Delete the verdict directory to try the default again before the verdict expires.

## Image display

`IMAGE_DISPLAY` chooses where images show. The generate tool takes it from the **Image display** row in `/config`. An `IMAGE_DISPLAY` already set in Claude Code's environment wins over that row, and the scripts read the variable directly.

| Value | Where images show |
|-------|-------------------|
| `auto` (default) | `tack` when you have Tack's command, else `gallery`. Over SSH, always `gallery`, because a board opens on the Mac's own screen |
| `tack` | A board in the Tack app, one per Claude Code session (see [Tack boards](#tack-boards)). Nothing draws in the terminal |
| `gallery` | One browser page that every Claude Code session shares. Nothing draws in the terminal |
| `pane` | The tmux pane beside the chat, or inline in the terminal outside tmux (see [Terminal Image Display](#terminal-image-display)) |
| `none` | Nowhere; the images are only saved. `SKIP_DISPLAY=1` means the same |

Any other value stops the run before it calls any provider, with `IMAGE_DISPLAY must be auto, tack, gallery, pane or none, got '<value>'`.

When a display can't work on your machine, the run uses another one and says so on stderr. `tack` without Tack's command becomes `gallery`, and `gallery` without `python3` 3.9 or later becomes `pane`. Both become `pane` when other users can write to [the gallery folder](GALLERY.md#the-gallery-folder).

The [gallery guide](GALLERY.md) covers the browser page.

### Tack boards

[Tack](https://github.com/hex/Tack) is a Mac app that shows images on boards. It needs macOS 27 and Apple silicon. The plugin uses only commands that Tack 2026.12.2 already has.

Install the app, then choose **Tack > Install tack command**. That makes the link `~/.local/bin/tack`, so `~/.local/bin` has to be on your `PATH`. The plugin checks that `tack` leads into Tack.app, because ncurses has a command with the same name.

When a run ends, its images go on the session's board side by side, as one round, and the board opens in Tack. Nothing shows until the slowest provider finishes. If you stop `run-all.sh` early, the images it saved by then still go on the board. A provider script you run on its own adds a round of one image.

A running Tack opens the board in the background. If Tack isn't running, macOS can bring it to the front as it starts.

#### Labels and output

Each image has a label such as `2B xAI $0.022`: the run's number on the board, a letter, the provider and the cost. If a run's images never reach the board, its number goes unused. The cost is [the one the gallery shows](GALLERY.md#frame-cost), and `≈` marks an estimate, which Gemini and OpenAI costs always are. When the cost isn't known, or without `python3` 3.9 or later, the label ends at the provider.

The run prints the labels and the board's path on stderr:

```text
image display: 2A Gemini ≈ $0.0336, 2B xAI $0.022 on the Tack board <path>
```

`tack mark` finds an image by its label, so you can ask Claude to circle something on `2B xAI $0.022`.

A board holds only saved images. An image Tack can't show, such as an SVG, stays off the board, and stderr names it. A failed provider's error stays in the run's output, and the run offers no [retry](#retries). If Tack can't take the images, they are still saved, the run keeps its exit status, and stderr gives Tack's reason.

#### Where the boards are

A board is `boards/<session id>/<folder>.tack` in [the gallery folder](GALLERY.md#the-gallery-folder), named after the folder the session's first run started in. Later runs of the session go on it from any folder. If you move or delete the board, the next run makes a new one and opens it. Outside a Claude Code session, runs from the same folder share one board per day, `boards/day-<YYYYMMDD>/<folder>.tack`.

The plugin opens a board once each time Tack starts. If you close its window, later runs still add to the board, but it opens again only after Tack restarts. If you add sheets to a board, later runs go on its first sheet.

A board holds copies of the images, and the plugin never deletes a board. To free the space, delete the session's folder under `boards/`.

#### The same runs in the gallery

A run on a board starts no gallery server, but the gallery has a record of it. `/claude-image-generation:gallery` [opens the gallery](GALLERY.md#open-the-gallery-yourself), where **Retry**, **Edit prompt** and the delete buttons work on that run too. The images a retry or a resend draws show in the gallery only. A delete there leaves the copy on the board.

### Display size

Control the terminal image display dimensions (in pixels):

| Variable | Default | Purpose |
|----------|---------|---------|
| `DISPLAY_IMAGE_WIDTH` | `512` | Max image width in pixels for terminal display |
| `DISPLAY_IMAGE_HEIGHT` | `512` | Max image height in pixels for iTerm2 display |
| `DISPLAY_PANE_IMAGE_PCT` | `30` | Image width in the streaming pane under iTerm2, as a percent of the pane width |
| `DISPLAY_PANE_IMAGE_PX` | `240` | Longest edge, in pixels, of the preview copy the streaming pane draws; sets sharpness, not on-screen size |

`DISPLAY_IMAGE_WIDTH` applies to inline display (iTerm2, Sixel), to the tmux panes a direct `display_image` or `display_images` call opens, and to Sixel in the streaming pane. `DISPLAY_IMAGE_HEIGHT` applies to inline iTerm2 display only. Kitty graphics use neither. Under iTerm2 the streaming pane sizes images with `DISPLAY_PANE_IMAGE_PCT` instead.

### Terminal image display

This section describes `IMAGE_DISPLAY=pane`.

| Terminal | Protocol | Detection |
|----------|----------|-----------|
| iTerm2 | OSC 1337 | `TERM_PROGRAM`, `LC_TERMINAL` |
| Kitty | Kitty graphics | `TERM=xterm-kitty` |
| Ghostty | Kitty graphics | `TERM_PROGRAM=ghostty` |
| WezTerm | Kitty graphics | `TERM_PROGRAM=WezTerm` |
| Sixel terminals | Sixel (via img2sixel/chafa/magick) | Tool + terminal detection |

Inside tmux the plugin detects only iTerm2 (`LC_TERMINAL`, `ITERM_SESSION_ID`) and Kitty (`KITTY_WINDOW_ID`). Ghostty, WezTerm and any other terminal use a Sixel tool there, or a line of text when there is none.

When running inside **tmux** (including Claude Code sessions), provider images stream into a shared pane taking 30% of the terminal's longer axis, targeting the originating pane (via `$TMUX_PANE`). Every provider generating at that moment renders into that one pane.

Direct calls to `display_image` / `display_images` outside a provider run still open a pane of their own: a bottom pane (`-v` split) for a single image, a vertical side pane (`-h` split, 30% width) for several. Panes use `imgcat` (iTerm2), `kitten icat` (Kitty), or a Sixel tool depending on the outer terminal.

Press **f** to reveal in Finder, **p** to open in Preview, or **Esc**/**Ctrl+D** to close.

## Aspect ratio and size

The generate tool's `aspectRatio` and `size`, and `run-all.sh`'s `--aspect-ratio` and `--size`, ask every provider for the same shape. `run-all.sh` hands each provider script `--aspect-ratio <W:H>` and `--size-tier <1K|2K|4K>`, ahead of that provider's `--<provider>-extra` arguments, and records both values in the gallery run's `meta.json` (as `arguments.aspect_ratio` and `arguments.size`, only when given). It refuses a `--size` other than `1K`, `2K` or `4K`, and an `--aspect-ratio` that is not `W:H`, before any provider runs.

| Provider | Aspect ratio becomes | Size tier becomes |
|----------|----------------------|-------------------|
| gemini | `imageConfig.aspectRatio` | `imageConfig.imageSize` (`1K`, `2K`, `4K`); `gemini-2.5-flash-image` takes none, so the script refuses a tier for it before the request |
| openai | one `size` in `WxH` from the table below | the same `size` |
| xai | `aspect_ratio`; a single-image edit keeps the input image's shape, and the script prints a line that says so | `resolution` `1k` or `2k`; `4K` draws at `2k`, and the script prints `xAI draws at most 2k; drawing 2k for the 4K size tier` |
| openrouter | `image_config.aspect_ratio` on chat completions, `aspect_ratio` on the images endpoint | `image_config.image_size` on chat completions, `resolution` on the images endpoint; `x-ai/` models draw `2K` for `4K` and say so; `google/gemini-2.5-flash-image` takes none, so the script refuses a tier for it before the request |

Each provider script checks the ratio against the model it sends the request to, after a remembered fallback, and exits 1 before it calls the API when the model does not draw it. The error names the ratios that model draws, for example `Error: gemini-3-pro-image does not take aspect ratio 4:1; it takes 1:1, 2:3, ...`.

When the default model answers that the key cannot reach it, the script checks its fallback the same way before sending the request again, and ends the provider unpaid when the fallback does not draw the ratio. The other providers still run.

gemini checks its own models, xai each `grok-imagine-image` model (`21:9` and `5:2` only on `grok-imagine-image-2.0`, so its fallback `grok-imagine-image` refuses them), openai the ratios in the table below, and openrouter its `google/` and `x-ai/` models with the gemini and xai lists. A model none of these lists knows gets the ratio unchecked, and the script prints a line that says so.

A provider's own flag in its `--<provider>-extra` arguments wins over the shared values for that provider: `--image-size` for gemini, `--resolution` for xai, `--size` for openai. With neither value given, every provider sends what it sent before: gemini `1:1` at the API's default size, openai `1024x1024`, xai and openrouter no ratio or size.

OpenAI takes no ratio parameter, so `openai.sh` asks for the size this table gives. Each size is the ratio at about `1024x1024` pixels (1K), about `2048x2048` (2K), or the largest OpenAI allows (4K), with both edges multiples of 16, no edge over 3840 and at most 8,294,400 pixels. A ratio with no tier uses 1K, and a tier with no ratio uses `1:1`. Every 2K and 4K size holds more pixels than `2560x1440`, which OpenAI calls experimental on the 2.5 models, so a run that falls back to `gpt-image-2.5-sunburst` draws them as experimental sizes. `openai.sh` refuses ratios past 3:1, such as `4:1`.

| Ratio | 1K | 2K | 4K |
|-------|----|----|----|
| `1:1` | `1024x1024` | `2048x2048` | `2880x2880` |
| `2:3` | `832x1248` | `1680x2528` | `2336x3504` |
| `3:2` | `1248x832` | `2528x1680` | `3504x2336` |
| `3:4` | `880x1168` | `1776x2368` | `2480x3312` |
| `4:3` | `1168x880` | `2368x1776` | `3312x2480` |
| `4:5` | `912x1136` | `1824x2288` | `2576x3216` |
| `5:4` | `1136x912` | `2288x1824` | `3216x2576` |
| `9:16` | `768x1360` | `1536x2736` | `2160x3840` |
| `16:9` | `1360x768` | `2736x1536` | `3840x2160` |
| `21:9` | `1568x672` | `3136x1344` | `3840x1648` |
| `2:1` | `1440x720` | `2912x1456` | `3840x1920` |
| `1:2` | `720x1440` | `1456x2912` | `1920x3840` |
| `19.5:9` | `1488x688` | `3024x1392` | `3840x1776` |
| `9:19.5` | `688x1488` | `1392x3024` | `1776x3840` |
| `20:9` | `1536x688` | `3056x1376` | `3840x1728` |
| `9:20` | `688x1536` | `1376x3056` | `1728x3840` |
| `5:2` | `1600x640` | `3248x1296` | `3840x1536` |

## Direct script usage

Scripts are located in `scripts/` and can be invoked directly.

A provider script never overwrites a file. It refuses an `--output` that already exists, as a file or as a symlink (a dangling one too), before it calls the API.

The script decodes the image into a hidden temp file in the output's folder, then gives that file the output's name with a hard link. The link fails on anything that appeared at the path during the request, and never follows it: a file, a folder, a device, a named pipe, or a symlink to any of them. Such a run exits 1 with `Could not save the image to <path>: File exists`, and a failed save removes only its own temp file.

A filesystem without hard links, such as FAT, cannot take the image: the save fails naming the path and the system's error (`Operation not supported` on macOS).

`run-all.sh` gives each provider its own `<base>-<provider>.png`, so a provider whose file exists fails with that refusal while the others still run.

### gemini.sh

```bash
# Generate
bash scripts/gemini.sh \
  --mode generate \
  --prompt "a mountain at sunset" \
  --output ./mountain.png

# Generate with aspect ratio
bash scripts/gemini.sh \
  --mode generate \
  --prompt "a wide landscape" \
  --output ./landscape.png \
  --aspect-ratio 16:9

# Edit
bash scripts/gemini.sh \
  --mode edit \
  --prompt "add snow to the peaks" \
  --input-image ./mountain.png \
  --output ./snowy.png

# Generate at 4K with thinking mode
bash scripts/gemini.sh \
  --mode generate \
  --prompt "a detailed sci-fi cityscape" \
  --output ./city.png \
  --image-size 4K \
  --thinking-level High

# Generate with Google Search grounding
bash scripts/gemini.sh \
  --mode generate \
  --prompt "Search for the latest SpaceX Starship and draw it at sunset on the launch pad" \
  --output ./starship.png \
  --search-grounding

# Use a specific model
bash scripts/gemini.sh \
  --mode generate \
  --prompt "quick sketch" \
  --output ./sketch.png \
  --model gemini-3-pro-image
```

**Flags:**

| Flag | Values | Default | Required |
|------|--------|---------|----------|
| `--mode` | `generate`, `edit` | -- | Yes |
| `--prompt` | text | -- | Yes |
| `--output` | file path | -- | Yes |
| `--input-image` | file path, repeatable (max 14) | -- | Edit mode; optional in generate mode as references |
| `--aspect-ratio` | `1:1`, `16:9`, `9:16`, `4:3`, `3:4`, `3:2`, `2:3`, `4:5`, `5:4`, `21:9` on Pro; add `1:4`, `4:1`, `1:8`, `8:1` on Nano Banana 3 (default) and the Nano Banana 2 models (`gemini-3.1-flash-image`, `gemini-3.1-flash-lite-image`, `gemini-nano-banana-2.1`). The script refuses any other before the request | `1:1` | No |
| `--image-size` | `512`, `1K`, `2K`, `4K` (UPPERCASE); `512` requires `gemini-3.1-flash-image` | (API default `1K`) | No |
| `--size-tier` | `1K`, `2K`, `4K`; sent as `--image-size`; an `--image-size` given beside it wins | (none) | No |
| `--thinking-level` | `minimal`, `High` | unset (API default `minimal`) | No |
| `--image-only` | (flag, no value) | off | No |
| `--search-grounding` | (flag, no value) | off | No |
| `--model` | Gemini model name | `gemini-nano-banana-3` | No |

### openai.sh

```bash
# Generate
bash scripts/openai.sh \
  --mode generate \
  --prompt "a mountain at sunset" \
  --output ./mountain.png

# Generate with options
bash scripts/openai.sh \
  --mode generate \
  --prompt "company logo on transparent background" \
  --output ./logo.png \
  --size 1024x1024 \
  --quality high \
  --background transparent

# Edit
bash scripts/openai.sh \
  --mode edit \
  --prompt "add snow to the peaks" \
  --input-image ./mountain.png \
  --output ./snowy.png
```

**Flags:**

| Flag | Values | Default | Required |
|------|--------|---------|----------|
| `--mode` | `generate`, `edit` | -- | Yes |
| `--prompt` | text | -- | Yes |
| `--output` | file path | -- | Yes |
| `--input-image` | file path, repeatable (max 16) | -- | Edit mode only |
| `--size` | `auto` or `WxH`. On `gpt-image-2` and the `gpt-image-2.5` models, any size with both edges multiples of 16, longest edge up to 3840, ratio at most 3:1 and 655,360 to 8,294,400 total pixels (such as `2048x1152`, `3840x2160`). OpenAI's guide gives the 2.6 models (Sunburst and Flare) the same rules, and calls sizes above `2560x1440` experimental on the 2.5 models | `1024x1024` | No |
| `--aspect-ratio` | a ratio from the table in [Aspect Ratio and Size](#aspect-ratio-and-size), drawn as its `WxH`; `--size` wins | (none) | No |
| `--size-tier` | `1K`, `2K`, `4K`, drawn as the table's `WxH`; `--size` wins | (none) | No |
| `--quality` | `auto`, `low`, `medium`, `high`; also `xhigh` and `max` on the `gpt-image-2.5` and `2.6` models | `high` | No |
| `--background` | `auto`, `transparent`, `opaque`; `transparent` needs `--output-format` `png` or `webp` | `auto` | No |
| `--output-format` | `png`, `jpeg`, `webp` | `png` | No |
| `--output-compression` | integer 0-100 (jpeg/webp only) | -- | No |
| `--moderation` | `auto`, `low` | `auto` | No |
| `--input-fidelity` | `low`, `high` (edit only); every model of the `gpt-image-2` family (`gpt-image-2` and the 2.5 and 2.6 models, the default included) rejects it, and `openai.sh` refuses the flag for them before the request | unset (API default `low`) | No |
| `--model` | OpenAI model name | `gpt-image-2.6-sunburst` | No |

### xai.sh

```bash
# Generate
bash scripts/xai.sh \
  --mode generate \
  --prompt "a mountain at sunset" \
  --output ./mountain.png

# Generate with aspect ratio
bash scripts/xai.sh \
  --mode generate \
  --prompt "a wide landscape" \
  --output ./landscape.png \
  --aspect-ratio 16:9

# Edit
bash scripts/xai.sh \
  --mode edit \
  --prompt "add snow to the peaks" \
  --input-image ./mountain.png \
  --output ./snowy.png

# Generate at 2K resolution
bash scripts/xai.sh \
  --mode generate \
  --prompt "a cat in a tree" \
  --output ./cat.png \
  --resolution 2k

# Use the standard tier instead of the 2.0 default
bash scripts/xai.sh \
  --mode generate \
  --prompt "a cat in a tree" \
  --output ./cat.png \
  --model grok-imagine-image
```

**Flags:**

| Flag | Values | Default | Required |
|------|--------|---------|----------|
| `--mode` | `generate`, `edit` | -- | Yes |
| `--prompt` | text | -- | Yes |
| `--output` | file path | -- | Yes |
| `--input-image` | file path, repeatable (max 5; older models than `grok-imagine-image-2.0` take 3, which the API enforces, not the script) | -- | Edit mode only |
| `--aspect-ratio` | `1:1`, `16:9`, `9:16`, `4:3`, `3:4`, `3:2`, `2:3`, `2:1`, `1:2`, `19.5:9`, `9:19.5`, `20:9`, `9:20`, `auto`; `21:9` and `5:2` on `grok-imagine-image-2.0` only. The script refuses any other before the request | (none) | No |
| `--resolution` | `1k`, `2k` (LOWERCASE) | (API default) | No |
| `--size-tier` | `1K`, `2K`, `4K`; sent as `--resolution`, `4K` as `2k` with a line that says so; `--resolution` wins | (none) | No |
| `--quality` | `low`, `medium`, `auto` (`grok-imagine-image-2.0` only) | unset (API `auto`: low for generation, medium for edits; billed as served) | No |
| `--model` | xAI model name | `grok-imagine-image-2.0` | No |

**Note**: For single-image edits, xAI ignores `--aspect-ratio` and uses the input image's ratio. Multi-image edits allow aspect ratio override (up to 5 images).

### openrouter.sh

OpenRouter is a gateway to many image models through a single key, so `--model` accepts any OpenRouter model slug that supports image output. The script sends each request to `POST /api/v1/chat/completions`. When that answers HTTP 404 with one of the two messages OpenRouter gives a model it serves only on its images endpoint, the script prints a line saying so and sends the same request once to `POST /api/v1/images`, with any input images as `input_references`.

The two messages, seen on 2026-11-26, are `<model> is an image generation model and cannot be used with the chat/completions endpoint. Use the /api/v1/images endpoint instead.` (`openai/gpt-image-2`) and `No endpoints found that support the requested output modalities: image, text` (`x-ai/grok-imagine-image-2.0`). OpenRouter also sends the second one for a model with no image output, and the images request for that model then fails with its own error.

When the default model gets either answer while its fallback is still pending, the script first falls back to `google/gemini-3.1-flash-image` on chat completions, as for any 404 (see [Model fallback](#model-fallback)).

```bash
# Generate (default model: google/gemini-nano-banana-3)
bash scripts/openrouter.sh \
  --mode generate \
  --prompt "a mountain at sunset" \
  --output ./mountain.png

# Generate with a specific model
bash scripts/openrouter.sh \
  --mode generate \
  --prompt "a cat in a tree" \
  --output ./cat.png \
  --model openai/gpt-image-2

# Edit (single or multiple --input-image)
bash scripts/openrouter.sh \
  --mode edit \
  --prompt "add snow to the peaks" \
  --input-image ./mountain.png \
  --output ./snowy.png
```

**Flags:**

| Flag | Values | Default | Required |
|------|--------|---------|----------|
| `--mode` | `generate`, `edit` | -- | Yes |
| `--prompt` | text | -- | Yes |
| `--output` | file path | -- | Yes |
| `--input-image` | file path, repeatable | -- | Edit mode; in generate mode also sent as references |
| `--model` | any OpenRouter image model slug | `google/gemini-nano-banana-3` | No |
| `--aspect-ratio` | `W:H`; checked for `google/` and `x-ai/` models, unchecked for others | (none) | No |
| `--size-tier` | `1K`, `2K`, `4K`; `2K` for `4K` on `x-ai/` models; refused for `google/gemini-2.5-flash-image`, which takes no size | (none) | No |
| `--site-url` | URL | (none) | No (sent as `HTTP-Referer` for OpenRouter attribution) |
| `--site-name` | text | (none) | No (sent as `X-Title` for OpenRouter attribution) |

`--site-url` / `--site-name` also default from `OPENROUTER_SITE_URL` / `OPENROUTER_SITE_NAME`.

### run-all.sh

`run-all.sh` runs the chosen provider scripts in parallel as one run, on a Tack board, on the gallery or in one streaming pane (see [Image Display](#image-display)).

```bash
# Generate with every default provider
bash scripts/run-all.sh \
  --mode generate \
  --prompt "a mountain at sunset" \
  --output-base ./mountain

# Gemini and OpenAI at 16:9 and 2K, with an OpenAI quality
bash scripts/run-all.sh \
  --mode generate \
  --prompt "a wide landscape" \
  --output-base ./landscape \
  --providers gemini,openai \
  --aspect-ratio 16:9 \
  --size 2K \
  --openai-extra "--quality medium"
```

**Flags:**

| Flag | Values | Default | Required |
|------|--------|---------|----------|
| `--mode` | `generate`, `edit` | -- | Yes |
| `--prompt` | text | -- | Yes |
| `--output-base` | path without extension; each provider saves `<base>-<provider>.png` | -- | Yes |
| `--input-image` | file path, repeatable; forwarded to every provider in either mode (see [Reference Images and Multi-Image Composition](USAGE.md#reference-images-and-multi-image-composition)) | -- | Edit mode |
| `--providers` | comma-separated subset of `gemini`, `openai`, `xai`, `openrouter`; the script warns about an unknown name and skips it, and the exit code stays the same | `gemini,openai,xai` | No |
| `--aspect-ratio` | `W:H` with both sides above zero, for every provider (see [Aspect Ratio and Size](#aspect-ratio-and-size)) | (none) | No |
| `--size` | `1K`, `2K`, `4K`, for every provider, handed on as `--size-tier` | (none) | No |
| `--gemini-extra` | one string of extra arguments for `gemini.sh`, split on spaces and tabs | (none) | No |
| `--openai-extra` | one string of extra arguments for `openai.sh`, split on spaces and tabs | (none) | No |
| `--xai-extra` | one string of extra arguments for `xai.sh`, split on spaces and tabs | (none) | No |
| `--openrouter-extra` | one string of extra arguments for `openrouter.sh`, split on spaces and tabs | (none) | No |
| `--gallery-run` | the id of a gallery run that has ended; the providers run again in it. Set by the gallery server for a failed frame's **Retry**, not for people; needs the gallery display | (none) | No |
| `--extra-words` | a JSON object of argument lists by provider, such as `{"openrouter": ["--site-name", "My Studio"]}`, each word handed on as one argument after that provider's extra arguments. Set by the gallery server to resend or retry a run that a provider script started on its own, not for people | (none) | No |

A provider's own flag in its extra arguments, such as `--image-size` for gemini or `--size` for openai, wins over `--aspect-ratio` and `--size`.

## Retries

Each provider script retries a transient API error (HTTP 429, 500, 502, 503 or 504, or a network failure) up to three times, with a delay that doubles each attempt (1 second, 2 seconds, 4 seconds). `IMAGE_MAX_RETRIES` and `IMAGE_RETRY_DELAY` tune the count and the starting delay.

Inside a streaming pane, a retry shows on the `waiting on` line as `(retry 2/3)`; once an image is on the pane that line is only written when the next block lands, so a retry that starts between blocks shows only in the final banner or error text.

When a provider run through `run-all.sh` fails outright, its error shows under a red heading with its name, such as `✗ xai error`, and if any provider failed the pane offers `[r] retry failed (xai) · [esc/ctrl-d] close 45s`. The offer counts down until the first image is on the pane; after that it shows the time budget once, as `[r] retry failed (xai) · [esc/ctrl-d] close (up to 45s)`, because a rewritten line erases the pane's images.

Pressing `r` re-runs only the failed providers inside the same run; Esc closes the pane and the run returns with what it has. `DISPLAY_PANE_RETRY_WAIT` sets how long the offer stays open (default 45 seconds; 0 disables it), and a run with a failure can take that much longer plus one more provider round.

In the gallery the offer is the run's **Retry failed** button, made only while a page is open, and once the run has ended each failed frame has its own **Retry** (see [Retry](GALLERY.md#retry)).

A run on a [Tack board](#tack-boards) makes no offer. To retry it, open the gallery with `/claude-image-generation:gallery` and use the failed frame's **Retry**.
