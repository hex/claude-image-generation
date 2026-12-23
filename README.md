![claude-image-generation](assets/banner.svg)

A Claude Code plugin that generates and edits images with Google Gemini, OpenAI,
xAI and OpenRouter. You ask once, the providers draw at the same time, and you
compare the results side by side, on a board in [Tack](https://github.com/hex/Tack) or
on one page in your browser.

![The browser gallery: Gemini, OpenAI and xAI draw the same prompt, each frame fills in as its picture arrives, and a retry fills the one that failed](assets/gallery-run.svg)

This is the real gallery page, replaying a run with saved pictures, staged times and a
staged xAI failure.

## Install

You need `curl`, `jq`, `base64` and an API key from at least one provider. The
browser gallery also needs `python3` 3.9 or later.

```text
/plugin marketplace add hex/claude-marketplace
/plugin install claude-image-generation
```

Export a key in the shell you start Claude Code from:

```bash
export GEMINI_API_KEY="..."
# Or OPENAI_API_KEY, XAI_API_KEY, OPENROUTER_API_KEY
```

| Provider | Key | Default model | Pick it for |
| --- | --- | --- | --- |
| Gemini | `GEMINI_API_KEY` ([get one](https://aistudio.google.com/apikey)) | `gemini-nano-banana-3` | Up to 14 reference images, 4K, Google Search grounding |
| OpenAI | `OPENAI_API_KEY` ([get one](https://platform.openai.com/api-keys)) | `gpt-image-2.6-sunburst` | Text in the image, transparent backgrounds |
| xAI | `XAI_API_KEY` or `GROK_API_KEY` ([get one](https://console.x.ai)) | `grok-imagine-image-2.0` | A price per image, set by resolution and quality |
| OpenRouter | `OPENROUTER_API_KEY` ([get one](https://openrouter.ai/keys)) | `google/gemini-nano-banana-3` | Any OpenRouter image model through one key |

The [provider comparison](docs/REFERENCE.md#provider-comparison) has the limits
of each one. [Model selection](docs/REFERENCE.md#model-selection) lists the other
models and how to change the default.

## First run

Check your keys first. The check bills nothing. After that, each image is a paid
request to its provider.

```text
/claude-image-generation:status
/claude-image-generation:generate-image a golden retriever in a field of sunflowers
/claude-image-generation:generate-image --edit ./photo.png add snow to the peaks
```

You can also ask in plain words, such as "I need a hero image for the landing
page". Claude then starts the image agent on its own.

On Claude Code builds with function hooks, Claude calls the plugin's
[generate tool](docs/USAGE.md#generate-tool-function-hooks-early-access), and Gemini,
OpenAI and xAI all draw by default. If you have one key only, choose that provider in
the **Default providers** row of `/config`. On other builds, the command asks you for
a provider and a path.

A run on more than one provider saves a file for each, such as `hero-gemini.png` and
`hero-openai.png`. The scripts never overwrite a file.

## Where images show

The `IMAGE_DISPLAY` environment variable sets this. The generate tool also reads the
**Image display** row in `/config`, and the variable wins over the row.

| Value | Where images show |
| --- | --- |
| `auto` (default) | `tack` when you have Tack's command, else `gallery`. Over SSH, always `gallery` |
| `tack` | A board in [Tack](https://github.com/hex/Tack), one per Claude Code session |
| `gallery` | One browser page that every Claude Code session shares |
| `pane` | A tmux pane beside the chat, or inline in the terminal outside tmux |
| `none` | Nowhere. The images are only saved |

Tack is a Mac app for macOS 27 and Apple silicon. Install its command with **Tack >
Install tack command**, and [your runs go on a board](docs/REFERENCE.md#tack-boards).

## The gallery

The page opens in your default browser on the first run that shows there, and later
runs reuse it. `/claude-image-generation:gallery` opens it at any time, and it has the
runs from your Tack boards too. From there you can:

- Retry a failed provider, or edit the prompt and send it again.
- Zoom, copy an image, or drag it into another app.
- See what each image cost, or an estimate for Gemini and OpenAI.
- Filter the runs by project and by provider.
- Delete an image, a run or a whole project, files included.

The page runs on 127.0.0.1 and its address holds a secret token. Don't share the
address. Anyone on your machine who has it can delete the images the gallery
lists and spend money on your API keys. The [gallery guide](docs/GALLERY.md)
covers every control, the keyboard shortcuts and the
[security limits](docs/GALLERY.md#security).

## Features

| Capability | Guide |
| --- | --- |
| Generate or edit from a slash command | [Slash command](docs/USAGE.md#slash-command) |
| Let Claude call one typed tool, with your defaults from `/config` | [Generate tool](docs/USAGE.md#generate-tool-function-hooks-early-access) |
| Combine reference images | [Reference images](docs/USAGE.md#reference-images-and-multi-image-composition) |
| Ask every provider for the same shape and size | [Aspect ratio and size](docs/REFERENCE.md#aspect-ratio-and-size) |
| Check keys and models without paying | [Provider status](docs/REFERENCE.md#provider-status) |
| Draw with a second model when your key can't reach the default | [Model fallback](docs/REFERENCE.md#model-fallback) |
| Retry a request that failed for a moment | [Retries](docs/REFERENCE.md#retries) |
| See the cost of each image | [Frame cost](docs/GALLERY.md#frame-cost) |
| Show images in iTerm2, Kitty, Ghostty, WezTerm or a Sixel terminal | [Terminal image display](docs/REFERENCE.md#terminal-image-display) |
| Run the scripts without Claude Code | [Direct script usage](docs/REFERENCE.md#direct-script-usage) |

## Troubleshooting

| Problem | Fix |
| --- | --- |
| A provider fails on every run | Run `/claude-image-generation:status`. It shows whether you set the key, whether the provider accepts it and whether it lists the model. |
| `/status` shows something else | Claude Code has a `/status` of its own. Type the full name. |
| No gallery page opens | With Tack's command, runs go on a Tack board. `/claude-image-generation:gallery` opens the page. Without Tack, install `python3` 3.9 or later. Over SSH the run prints the page's address instead. See [starting the gallery](docs/GALLERY.md#starting-the-gallery). |
| The run says the file already exists | The scripts never overwrite. Choose another name or move the old file. |
| A different model drew the image | Your key can't reach the default model, so the [fallback](docs/REFERENCE.md#model-fallback) drew it. |
| Updating | Run `/plugin update claude-image-generation`, then restart Claude Code. |

## More

[Usage](docs/USAGE.md), [gallery](docs/GALLERY.md), [reference](docs/REFERENCE.md)
and [architecture](docs/ARCHITECTURE.md) hold the detail. [TESTING.md](TESTING.md)
covers the tests. To run the plugin from a clone:

```bash
git clone https://github.com/hex/claude-image-generation.git
claude --plugin-dir /path/to/claude-image-generation
```

## License

[MIT](LICENSE). The gallery's icons are others' work, credited in
[THIRD-PARTY-NOTICES](THIRD-PARTY-NOTICES).
