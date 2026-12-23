# Architecture

This page describes the parts of the plugin and how they work together. The [README](../README.md) covers install and the first run, and the [testing guide](../TESTING.md) covers the tests.

## Layout

The plugin is organized into Claude Code extension points:

```
.claude-plugin/plugin.json    -- Plugin identity and metadata
commands/                      -- Slash command definitions
agents/                        -- Autonomous agent definitions
skills/                        -- Skill knowledge and references
scripts/                       -- Provider scripts, run-all.sh, and the display and gallery code
assets/                        -- README banner and animation, and the script that redraws it
docs/                          -- Guides: usage, gallery, reference, architecture
hooks/                         -- Function hooks module registering the generate tool
tests/                         -- Automated tests (bats, argv.test.ts)
```

The scripts (`gemini.sh`, `openai.sh`, `xai.sh`, `openrouter.sh`) are standalone bash programs that handle API communication, base64 encoding/decoding, and error reporting. They are invoked by the command, agent, and skill layers. All of them source `display.sh`, which decides the display mode from `IMAGE_DISPLAY`. For `gallery` and `tack` it writes each run into the gallery folder, and for `tack` it also puts the run's images on a [Tack board](REFERENCE.md#tack-boards) when the run ends. With `IMAGE_DISPLAY=pane` it detects the terminal and draws the images with its protocol (see [Terminal Image Display](REFERENCE.md#terminal-image-display)).

## Plugin components

| Component | File | Purpose |
|-----------|------|---------|
| Plugin manifest | `.claude-plugin/plugin.json` | Plugin metadata, version and the /config rows (defaultProviders, display, outputDir) |
| Skill | `skills/image-generation/SKILL.md` | API knowledge, prompting tips, script reference |
| Command | `commands/generate-image.md` | `/generate-image` slash command |
| Status command | `commands/status.md` | `/claude-image-generation:status` slash command |
| Gallery command | `commands/gallery.md` | `/claude-image-generation:gallery` slash command |
| Gallery opener | `scripts/open-gallery.sh` | Starts the gallery server when none is running and opens its page, for the gallery command |
| Status script | `scripts/check-status.sh` | Per provider: key set, key accepted, model in the live model list |
| Price table | `scripts/image-prices.json` | Gemini and OpenAI token rates the gallery's cost estimates read (see [Frame Cost](GALLERY.md#frame-cost)) |
| Agent | `agents/image-generator.md` | Autonomous image generation |
| Gemini script | `scripts/gemini.sh` | Gemini API call execution |
| OpenAI script | `scripts/openai.sh` | OpenAI API call execution |
| xAI script | `scripts/xai.sh` | xAI API call execution |
| OpenRouter script | `scripts/openrouter.sh` | OpenRouter image call execution, through chat completions or the images endpoint |
| Retry helper | `scripts/retry.sh` | `curl_with_retry` for transient API failures |
| Model fallback | `scripts/model-fallback.sh` | Sends the request once more with the provider's fallback model when the default is unavailable to the key, and remembers that verdict per key |
| Input image check | `scripts/input-images.sh` | Copies each `--input-image` into a private temp folder, reads the copy's type from its bytes and refuses anything that is not a PNG, JPEG, WebP or GIF file |
| Output image save | `scripts/output-image.sh` | Refuses an `--output` that already exists, decodes the image into a temp file beside it and hard-links that to the output's name, so it never replaces or follows anything at the path |
| Aspect ratio tables | `scripts/aspect-ratios.sh` | The ratios each Gemini and xAI model draws, OpenAI's ratio-to-`WxH` table, and the checks that refuse a ratio or size before the script pays for a request |
| Parallel runner | `scripts/run-all.sh` | Forks all providers in parallel as one run, for a Tack board, the gallery or one streaming pane; holds a token for the batch |
| Display utility | `scripts/display.sh` | Decides the display mode, writes gallery runs, puts a finished run's images on the session's Tack board, and does multi-protocol terminal image display (iTerm2, Kitty, Sixel, tmux pane, shared streaming pane with colored banners + pending-provider waiting line) |
| Gallery server | `scripts/gallery-server.py` | Serves the gallery's runs on 127.0.0.1, deletes runs or a single frame with their image files, starts `run-all.sh` again for a resend or a failed frame's Retry, prices each frame from the run's `costs/<provider>.json` (Gemini and OpenAI at the rates in `scripts/image-prices.json`, xAI and OpenRouter at the charge they report), and starts, reuses or replaces that server for `display.sh`. Its `costs` command prints one run's costs for the Tack labels, with no server |
| Gallery page | `scripts/gallery/` | The page, script and stylesheet the gallery server serves |
| API reference | `skills/image-generation/references/api-details.md` | Endpoint and payload documentation |
| Hooks module | `hooks/index.ts` | Registers the `generate` tool and serves its calls through `run-all.sh` |
| Tool input rules | `hooks/argv.ts` | Checks a `generate` call's input and builds `run-all.sh`'s argv |
| Hooks manifest | `hooks/hooks.json` | Points the engine at `hooks/index.ts` |
| Tool input type | `hooks/generate-input.d.ts` | Types the `generate` tool's input for the `tool.call` hook |
| README animation | `assets/capture/gallery-run.mjs` | Redraws `assets/gallery-run.svg` from the real gallery page: starts a gallery server on a scratch folder, replays one run with three saved pictures and copies the page as SVG in light and dark |
| TypeScript config | `tsconfig.json` | Type-checks `hooks/` and `tests/` against `.claude/types` |
| Automated tests | `tests/` | bats test suite for all scripts; `argv.test.ts` for the tool's input rules and its refusal of an existing output file |

## The shared pane

This section describes `IMAGE_DISPLAY=pane`.

For parallel generation, use `scripts/run-all.sh` — a single shell that joins the streaming pane, exports `DISPLAY_PANE_DIR`, forks all providers with `&`, waits, and releases the pane.

Providers find that pane through a registry entry under `$TMPDIR` keyed by tmux session and window, so a provider launched on its own joins whatever is already streaming instead of splitting a pane of its own. The entry is a directory, making `mkdir` the atomic create-once lock: the winner opens the pane and publishes it, and callers that lose the claim wait briefly for that publication. Each participant holds a token under `active/`, and whoever drops the last one retires the entry and writes `.done`, so the pane closes once — after the last provider sharing it has finished. Sequential runs each get a fresh pane; concurrency is what makes providers share one.

The watcher renders per-provider colored banners (blue/gray/red/indigo) with model + timing, plus a bottom `waiting on` line naming the pending providers, clipped to the pane width. It animates until the first image renders; after that it is written once under each new block and never rewritten, since a repeated redraw erases the accumulated inline images in tmux control mode.

A resize wipes those images too, so once a new pane width has held for about half a second the watcher clears the pane and replays every image and error block in the order they were drawn.

Provider scripts emit status events (`querying` / `retrying` / `complete` / `error`) via `display_pane_status` when running under `DISPLAY_PANE_DIR`; otherwise they fall back to `display_image` for direct terminal rendering.

## Versioning

This plugin uses calendar versioning in `YYYY.M.PATCH` format (e.g., `2026.7.1`). The version is tracked in both `.claude-plugin/plugin.json` and `skills/image-generation/SKILL.md`.
