# Changelog

This file lists every notable change to claude-image-generation. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project uses calendar
versioning in `YYYY.M.PATCH` format. [GitHub releases](https://github.com/hex/claude-image-generation/releases)
cover the versions up to 2026.9.1.

## Unreleased

### Added
- **Image size** on the gallery's top line: a slider that sets the size of every frame, from 96 pixels up to the width of the runs, one frame across. A run's frames wrap onto another line when they do not fit across. Ctrl+wheel or a trackpad pinch over the runs, Cmd+wheel on macOS, and the - and = keys change it too, and the page itself does not zoom. The browser remembers the size across reloads; one that blocks site data, or a saved value that is not a whole number of pixels from 96 to 8192, starts at 288 pixels. Frames smaller than 200 pixels show less: a failed frame its status and **Retry**, a frame at work no usual time, and no caption a model.

- **Copy image** in the gallery's loupe, and ⌘C (Ctrl+C off macOS) in the loupe, put the image on the clipboard as a PNG, a JPEG, WebP or GIF converted first; text selected in the loupe's prompt still copies as text. A note under the image says `Copied`, or why the browser would not copy it.

### Removed
- The gallery's age rule: runs that started over 24 hours ago, other than the newest, no longer shrink to a row of small frames with a one-line prompt, and a run under 980 pixels wide no longer shows its frames two by two. The **Image size** slider sets the size of every run's frames, and every prompt keeps its two lines.

## 2026.12.0 - 2026-12-09

### Added
- A **Providers** filter in the gallery's rail, under the projects: a toggle per provider, all on at first, that hides that provider's frames and any run left with no frame to show. It works together with the project choice, the rail's counts follow it, and the browser remembers it across reloads (one that blocks site data starts with every provider on). With every provider off the page says so. It only hides: deletes and **Clear N gone runs…** act on whole runs and count as before, and the **Delete project…** dialog says when it includes the images of a provider that is off, as the **Clear** dialog does for frames.
- Provider marks in the gallery: each frame's caption and each toggle under Providers show the provider's own mark before its name, a one-color icon in the text's color. Gemini's and OpenRouter's are path data from Simple Icons (CC0). OpenAI's is the Blossom from OpenAI's brand page, and xAI's is the SpaceX symbol from the brand page of SpaceX Super Intelligence, which xAI is now part of. `THIRD-PARTY-NOTICES` names each source.
- **Clear N gone runs…** on the gallery's top line, for the runs of the rail's project choice whose images are all gone: runs that have ended, that nothing holds, that saved at least one image, and each of whose frames lost its image, failed or shows Deleted. An image the server cannot tell is gone, as one with a relative path or in a folder it cannot read, keeps its run off the count while its frame shows it; a deleted frame counts even when its delete kept the file. Its dialog lists the runs by prompt and says it deletes no image file, and **Clear** removes them from the gallery through the run delete with no file listed, so the server deletes no image file, even one that came back since. A run whose frames all failed never saved an image and stays Failed with its **Retry**.
- **Copy prompt** on each run's top line copies the whole prompt, and a note under the line says it did or why it could not.
- A run's prompt opens in full in place on a click, Enter or Space, and again cuts it back to two lines.
- The gallery snapshot gives each frame `gone`, true when the image it shows is not a file on disk (the rule `/img` refuses to serve it by, so a dangling symlink counts), each file a run names `on_disk`, true when a file or symlink is at its path, and each run `gone`, the rule **Clear N gone runs…** counts by. A frame's `gone` and a file's `on_disk` are null when the server cannot tell: for a relative path or one holding a null character, which no delete removes, and for a path it cannot look at, such as one in a folder it cannot read, which a delete keeps with the error as its reason (`gone` also for a symlink whose target it cannot look at). The server checks the files on every scan, so a file deleted or moved by hand reaches the page within a second.

### Changed
- Default Gemini model is now `gemini-nano-banana-3` (was `gemini-3-pro-image`), and default OpenRouter model is now `google/gemini-nano-banana-3` (was `google/gemini-nano-banana-2.1`). Nano Banana 3 draws the extreme ratios `1:4`, `4:1`, `1:8` and `8:1`, so a Gemini run with no `--model` now takes them; `gemini-3-pro-image` still refuses them. The fallbacks stay `gemini-nano-banana-2.1` and `google/gemini-3.1-flash-image`.
- `openai.sh` refuses `--input-fidelity` on every `gpt-image-2` model, the 2.5 and 2.6 models included, since the API answers HTTP 400 for each, and no longer points to `gpt-image-1.5`.
- A gallery run shows only its own providers' frames, packed from the left in the order Gemini, OpenAI, xAI, OpenRouter, in place of a fixed column per provider that left a run of xAI or OpenRouter alone across an empty row. Frames keep their size, and a full-size run under 980 pixels wide still shows them two by two.
- A frame whose image is gone draws as a short bar saying `moved or deleted`, with its trash button, in place of a full-size square, straight from the snapshot, without asking the server for the image first. A frame whose image the server cannot tell is there draws as the same bar saying `can’t be shown`, and its delete dialog lists the file as kept with the reason, or a symlink as the link it removes.
- The delete dialogs of a run, a frame and a project count only the files still on disk in "deletes N images from disk", list the files already gone apart as already gone (never a file the server cannot look at, which they list as kept with the reason), and say the delete only removes the gallery entry when no file is on disk. The page sends only the files on disk, so a file that comes back after the dialog opened stays. The server still answers a listed file that is already gone as missing.
- The prompt editor grows with its text up to 16 lines, then scrolls, and opens at the prompt's start, not scrolled to its end.

### Removed
- OpenAI's retired image models, `gpt-image-1.5`, `gpt-image-1-mini`, `chatgpt-image-latest`, `dall-e-2` and `dall-e-3`, shut down on 2026-12-01, and the docs no longer offer them. `openai.sh` drops the rules it kept for them: the one-image cap for `dall-e-2` and the refusal of an aspect ratio or size tier on the fixed-size models.

### Fixed
- A finished run with a deleted image frame and a failed frame read Failed; a deleted frame did save an image, so the run reads Done.

## 2026.11.3 - 2026-11-27

### Added
- One aspect ratio and size for every provider: the generate tool takes `aspectRatio` (`W:H`, `19.5:9` included) and `size` (`1K`, `2K` or `4K`), and `run-all.sh` takes `--aspect-ratio` and `--size`. Gemini gets `aspectRatio` and `imageSize`, xAI `aspect_ratio` and `resolution` (`2k` for `4K`, with a line that says so), OpenAI one `WxH` from a table (16:9 at 2K is `2736x1536`), and OpenRouter `image_config` on chat completions or `aspect_ratio` and `resolution` on the images endpoint. A provider whose model does not draw the ratio fails before its request, naming the ratios it draws, and so does one whose fallback, after the default model answers that the key cannot reach it, does not draw it. `openrouter.sh` checks only `google/` and `x-ai/` models. `gemini-2.5-flash-image` takes no size, so its scripts refuse one for it. xAI keeps the input image's shape on a single-image edit, and its scripts say so. A provider's own flag in its extra arguments wins. With neither given, every provider sends what it sent before. A gallery run records both in its `meta.json` arguments. The gallery's prompt editor has an **Aspect ratio** and a **Size** menu, set to the run's own, or for a run that recorded none to the shape its extra arguments agree on, which **Resend** passes to `run-all.sh` in place of the extras' own shape flags; the server refuses any value the generate tool refuses with HTTP 400 before it starts anything. A failed frame's **Retry** asks for the run's own.
- Each provider script takes `--size-tier`, and `openai.sh` and `openrouter.sh` take `--aspect-ratio`.
- Retrying one failed frame from the gallery: once a run that `run-all.sh` started has ended, each failed frame has a **Retry** button under its error. It runs that provider again in the same run, with the run's own prompt and arguments, and saves to the file the run first meant to, `<output base>-<provider>.png`, readable by you only. The frame shows the retry as it runs and then its image or new error. The server refuses, and starts nothing, when that file exists, while the run is still working or stopped with a provider at work, and on a second click while the first retry starts, even when a run of a newer version replaced the server that started it: the server holds the run for the retry the moment it starts `run-all.sh`, with the token `run-all.sh` itself writes, which every server reads. The server starts `run-all.sh` behind a gate that lets it go on only once the server has written that token, and `run-all.sh` keeps the token when its own `ps` cannot say when it started. When the server cannot write the token, `run-all.sh` stops before it calls the provider and the frame says why. The server keeps a run while a retry starts in it, and **Delete run** deletes the retried image with the run. `run-all.sh` gains `--gallery-run <id>` for this, which continues a gallery run that has ended and makes no **Retry failed** offer. The server starts it as it starts a resend, so anyone with the page's address could already spend this money through **Resend**.
- Deleting one image from the gallery: each image frame of a finished run has a trash button that deletes that frame's image file by the rules a run's delete keeps, after the same dialog lists the file or says why it stays. The frame then shows Deleted, and a `deleted` record in the run's status log keeps it so after a restart. The run no longer names the file, so **Delete run** leaves it alone.

### Changed
- The generate tool's `aspectRatio` reaches `run-all.sh` as `--aspect-ratio` for every provider, instead of as `--gemini-extra` and `--xai-extra` arguments, and accepts decimal sides such as `19.5:9`.
- `gemini.sh` and `xai.sh` refuse an `--aspect-ratio` their model does not draw before the request, instead of leaving the API to reject it.
- The newest gallery server wins. A run replaces a server older than its own plugin and uses one of the same version or newer, comparing `YYYY.M.PATCH` part by part as numbers; a version not of that form counts as older. A run used to replace a server of any other version, so a session not yet restarted after an update put its older server back. A session still running 2026.11.2 does that still, because the replacing code ships in 2026.11.2: each run it starts while a newer server runs swaps in its 2026.11.2 server, until a run from an updated session swaps the newer one back. The 2026.11.2 server cannot read a run with a deleted frame, so while it runs it flags that run's status log as unreadable, serves none of its images and refuses every delete. Restart sessions after updating.
- An open gallery page reloads itself when the server it reconnects to names a version other than the one that served the page, so it never draws a newer server's snapshots with an older script. It reloads once per version; a page still out of step after that says so on its top line. A server that names no version, 2026.11.2 or older, sends snapshots the page can read, so the page stays. Tabs opened from a 2026.11.2 server have no such check: after updating, reload them by hand, or a deleted frame makes them stop updating.

### Fixed
- `openrouter.sh` draws with OpenRouter's models that output only images, such as `openai/gpt-image-2` and `x-ai/grok-imagine-image-2.0`, which chat completions answers with HTTP 404. Every request still goes to chat completions first. When that answer is HTTP 404 with either of the two messages OpenRouter gives such a model, the script sends the same request once to `/api/v1/images`, with any input images as `input_references`. The default model's fallback to `google/gemini-3.1-flash-image` runs before that step, so a run with the default model that drew before sends the same requests.
- `/claude-image-generation:status` reads OpenRouter's image output list (`/api/v1/models?output_modalities=image`). The unfiltered list leaves out the models that output only images, so the status row called `openai/gpt-image-2` unlisted.

## 2026.11.2 - 2026-11-26

### Added
- Browser gallery, the new default display: every image run from every Claude Code session shows on one local page served from 127.0.0.1, newest first, as a section with one frame per provider in that provider's own column. A rail filters the runs by project, a run with a failed provider gets a Retry failed button that counts down the time left, a loupe shows each image large, and a switch picks Auto, Light or Dark. Nothing splits the chat's tmux pane. It needs `python3` 3.9 or later and falls back to the pane without it.
- Deleting from the gallery: a finished run's trash button, a project's trash button in the rail and **Delete project…** remove runs from the page and delete the image files they saved, after a dialog that lists each file. The server deletes only files that the dialog listed and a run's own records name as its images, and only when the name ends in `-<provider>` and an image extension. A file with another name, such as `generated.png` from a single provider script, stays on disk, and the dialog says so and why. It removes a symlink, not its target. It keeps a file that another run in the gallery also names or used as an input image, by any path, and the dialog marks it as kept. It deletes nothing while a run's status log or `meta.json` does not parse, and names that run. It never deletes a run that is still generating. Anyone who has the page's address can now delete those files.
- Resending from the gallery: a run that `run-all.sh` started has **Edit prompt**, which opens its prompt in an editor with a button per provider. **Resend** has the server start `run-all.sh` again with the edited prompt and the chosen providers, keeping the run's mode, input images and extra arguments, and saving as `image-<stamp>-<provider>.png` in the folder of the run's output base, so a run whose providers all failed can be resent too. It refuses, and starts nothing, when one of those files exists. The images are readable by you only. A resend still starting after 15 seconds closes the editor with a note, and its run shows once it begins. The results show only in the gallery. `run-all.sh` now records its arguments in the run's `meta.json` for this; runs from before, or from a single provider script, have no Edit prompt. Anyone who has the page's address can now spend API money on any provider whose key the server holds.
- `IMAGE_DISPLAY` (`gallery`, `pane` or `none`) and the matching **Image display** row in `/config` choose where images show. `pane` keeps the tmux pane and inline drawing as they were.

### Changed
- `run-all.sh` refuses a `--mode` other than `generate` or `edit` before any provider runs, instead of leaving each provider to fail on it.
- `SKIP_DISPLAY=1` also keeps `run-all.sh` and the providers from opening the tmux pane, not only from drawing inline.
- In the gallery, provider output stays on `run-all.sh`'s own stderr instead of going to `$DISPLAY_PANE_DIR/logs/`, so the generate tool's result includes it.

### Fixed
- The record of an image saved under a relative `outputBase` names it under the run's working directory, even with `CDPATH` in the environment. With a `CDPATH` folder of the same name, the run's status record named a file in that other folder, with a newline in its path.
- The record of an image saved under a relative `outputBase` names the folder the file is really in, symlinks resolved. A base such as `out/../hero` behind a symlinked `out/` named the working directory in its record while the file went where the symlink leads.

### Documentation
- `grok-imagine-image-quality` is out of the model lists and examples: the xAI API answered HTTP 404 for it on 2026-11-26. The docs keep its history and say xAI retired it.
- The Gemini model lists name `gemini-nano-banana-2.1`, the plugin's Gemini fallback. The docs date the `gpt-image-1.5` and `gpt-image-1-mini` shutdown (2026-12-01) and suggest `gpt-image-2.6-flare` for drafts and as the model-override example.
- OpenRouter attaches input images in generate mode too, and the docs and `openrouter.sh` help now say so.
- The README names the `/claude-image-generation:generate-image` command correctly and no longer calls `openai/gpt-image-2` OpenAI's flagship. The gallery server's row says it deletes runs and their image files.
- The agent and command describe a run as a section of the gallery page, not a card. The agent reports only the files its own call saved, since the gallery can delete runs and resend prompts without it.
- `TESTING.md` gives the real result of `openai.sh` with an unknown `--mode`, sets `IMAGE_DISPLAY=pane` for the streaming-pane tests, and adds manual tests for the browser gallery (section 3.7).
- `run-all.sh` help lists OpenRouter's indigo banner and its output file. `openrouter.sh` help gives current example models.

## 2026.11.1 - 2026-11-05

### Added
- Model fallback: when a provider says its default model is unknown, retired or not enabled for your key, the script retries once with a named fallback and remembers that for 24 hours (`IMAGE_AVAILABILITY_TTL`). Fallbacks: gemini `gemini-nano-banana-2.1`, openai `gpt-image-2.5-sunburst`, xai `grok-imagine-image`, openrouter `google/gemini-3.1-flash-image`. A model you name with `--model` or a `*_IMAGE_MODEL` variable never falls back.
- `/claude-image-generation:status` shows one row per provider: whether the environment holds its API key, whether the provider accepts it, and whether the model the plugin would use is in the provider's live model list. The model is the script's default, or the `*_IMAGE_MODEL` variable when you set one, and the row names that variable. Gemini and xAI answer a bad key with HTTP 400, which they also send for other faults, so a 400 reads as a rejected key only when the body names the key. On OpenRouter the model has to be one that outputs images. The check sends GET requests only, so it bills nothing, and passes each key to curl on stdin rather than in its arguments. `scripts/check-status.sh` reads each default from its provider script, so the two can't disagree.

### Changed
- Every provider refuses an `--input-image` whose first bytes are not PNG, JPEG, WebP or GIF, or a path that is not a readable file, and exits 1 before any request. A key file passed as an input image used to go out to the API, and Gemini and OpenRouter sent an empty image for a missing path.
- Each input image's type comes from its bytes, not its extension, so a GIF named `.png` goes as `image/gif`.
- Each provider sends a private copy of every input image, taken under `$TMPDIR` when the check runs, and removes the copies on exit. Replacing the file after the check no longer changes what gets sent.
- Default openai model is now gpt-image-2.6-sunburst (was gpt-image-2).
- Default openrouter model is now google/gemini-nano-banana-2.1 (was google/gemini-3.1-flash-image); its fallback is now google/gemini-3.1-flash-image.

### Fixed
- Nothing gets overwritten. The `generate` tool refuses a call when any `<outputBase>-<provider>.png` already exists, before it pays any provider, and the scripts refuse an existing `--output` too. Each script saves the image with `link` from a private temp file, so a save never follows a symlink, never writes into a device or FIFO, and never deletes what someone else put at the path. The tool no longer reports an old file as `saved` after a failed run.
- The `generate` tool refuses a provider named twice, a blank `outputBase` or one ending in `/`, a `0:N` aspect ratio, control characters in paths, and prompts with NUL or over 100,000 bytes.
- Paths with newlines, tabs, quotes, `$` or a trailing `;` display and open correctly in the panes, and the `f`/`p` keys open every image in a shared pane.
- The fallback notice no longer echoes the API's message, which for xAI included the team id.
- Docs: `gpt-image-1` is out of the model lists (shut down 2026-10-23); the gpt-image-1.x replacement is `gpt-image-2.5-sunburst` or `-flare`; Google's earliest shutdown for `gemini-2.5-flash-image` is 2027-03-15, replacement `gemini-3.1-flash-lite-image`; the docs cover sizes, `xhigh`/`max` quality and transparency for the 2.5 and 2.6 models.
- Provider tests no longer call the real APIs with dummy keys, and a curl stub no longer waits on an open stdin and stalls the suite.

### Security
- OpenAI edit mode sends the prompt and every other text field with `--form-string`. Through `-F`, a value starting with `@` or `<` made curl read that local file and upload its contents in place of the text.
- openai.sh quotes image paths for curl, so a comma or semicolon in a file name no longer splits the path: a comma made curl exit 26, and `x.png;headers=@notes.txt` read `notes.txt` into the part headers.
- openai.sh reads an input image named `-` as a file. curl read stdin for it and sent whatever stdin held.
