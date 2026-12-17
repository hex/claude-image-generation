# claude-image-generation

Claude Code plugin for generating and editing images using Google Gemini, OpenAI GPT Image, xAI Grok Image, and OpenRouter APIs.

## Features

- **Text-to-image generation** with Google Gemini, OpenAI GPT Image, xAI Grok Image, or any image model on OpenRouter
- **OpenRouter gateway** — reach any OpenRouter image model (Gemini, GPT Image, Grok Imagine and more) through one key: chat completions, or OpenRouter's images endpoint for a model that chat completions turns away
- **Image editing** with text instructions (all providers)
- **Multi-image input** — repeatable `--input-image` for multi-image edits (all providers) and Gemini reference-based generation
- **Parallel generation** across all providers via `scripts/run-all.sh`, shown as one run: one frame per provider on the browser gallery's wall, or one shared streaming pane with council-style colored banners and a `waiting on` line naming the pending providers (animated until the first image renders, then written once under each block)
- **Interactive provider selection** via AskUserQuestion at runtime
- **Generate tool** on Claude Code builds with function hooks, so the model calls one typed tool instead of writing a script line (see [Generate Tool](#generate-tool-function-hooks-early-access))
- **Provider status** via `/claude-image-generation:status`, which checks each key and default model against the provider's live API without billing anything
- **Model fallback** draws with a configured second model when a provider's default is unavailable to your key (see [Model Fallback](#model-fallback))
- **Browser gallery** (the default display) -- every image run from every Claude Code session shows on one local page laid out as a reference board: a wall of every image at its own shape, newest run first, with one frame per provider that fills in as it finishes, an inspector with the selected image large and everything you can do to it, and a filmstrip of the runs. The rail and the inspector float over the wall and each collapses to a small pill, and the inspector moves by its title bar. A rail filters the runs by project, a run with a failed provider gets a **Retry failed** button, a failed frame of a finished run gets its own **Retry**, a slider sets the height of the wall's rows, an image drags out to other apps as a file, a loupe shows each image large, zooms, pans, grays and flips it, and copies it to the clipboard, **Delete run…**, **Delete image…** and **Delete project…** delete a finished run, one of its images, or a project's finished runs with their image files, **Clear gone runs…** drops the runs whose images are all gone without deleting an image file, the inspector shows a run's whole prompt and **Copy prompt** copies it, **Edit prompt** sends a run's prompt again, edited, to the providers you pick, the inspector gives each finished frame's cost in US dollars (see [Frame Cost](#frame-cost)), **Group** lays the wall out by run or by day, and a switch picks a light or dark page or follows the system. Nothing splits the chat's pane (see [Image Display](#image-display))
- **Inline image preview** -- with `IMAGE_DISPLAY=pane`, generated images display directly in the terminal (iTerm2, Kitty, Ghostty, WezTerm, Sixel terminals)
- **Tmux pane display** -- with `IMAGE_DISPLAY=pane`, opens a split pane for image preview when running inside tmux (works with Claude Code). Providers running at the same time share one pane, however they were launched
- **Streaming display** -- with `IMAGE_DISPLAY=pane`, images appear progressively in a shared pane during parallel generation, accumulating as each provider finishes
- **Open in Finder/Preview** -- with `IMAGE_DISPLAY=pane`, press 'f' for Finder or 'p' for Preview in the display pane

## Installation

### From marketplace (recommended)

```bash
# Add the hex-plugins marketplace (once)
/plugin marketplace add hex/claude-marketplace

# Install the plugin
/plugin install claude-image-generation
```

### From GitHub

```bash
/plugin install hex/claude-image-generation
```

### Manual

```bash
git clone https://github.com/hex/claude-image-generation.git
claude --plugin-dir /path/to/claude-image-generation
```

## Configuration

### API Keys

Set any of these as environment variables:

| Variable | Provider | Get a key |
|----------|----------|-----------|
| `GEMINI_API_KEY` | Google Gemini | [Google AI Studio](https://aistudio.google.com/apikey) |
| `OPENAI_API_KEY` | OpenAI | [OpenAI Platform](https://platform.openai.com/api-keys) |
| `XAI_API_KEY` or `GROK_API_KEY` | xAI | [xAI Console](https://console.x.ai) |
| `OPENROUTER_API_KEY` | OpenRouter | [OpenRouter Keys](https://openrouter.ai/keys) |

At least one key is required.

### Model Selection

Override the default model per provider via environment variables:

| Variable | Default | Purpose |
|----------|---------|---------|
| `GEMINI_IMAGE_MODEL` | `gemini-nano-banana-3` | Gemini model used for generation and editing |
| `OPENAI_IMAGE_MODEL` | `gpt-image-2.6-sunburst` | OpenAI model used for generation and editing |
| `XAI_IMAGE_MODEL` | `grok-imagine-image-2.0` | xAI model used for generation and editing |
| `OPENROUTER_IMAGE_MODEL` | `google/gemini-nano-banana-3` | OpenRouter model slug used for generation and editing |

Command-line `--model` flag on the scripts takes precedence over environment variables.

### Image Display

`IMAGE_DISPLAY` chooses where images show while they generate. The generate tool takes it from the **Image display** row in `/config`. An `IMAGE_DISPLAY` already set in Claude Code's environment wins over that row, and the scripts read the variable directly.

| Value | Where images show |
|-------|-------------------|
| `gallery` (default) | One browser page that every Claude Code session shares. Nothing draws in the terminal |
| `pane` | The tmux pane beside the chat, or inline in the terminal outside tmux (see [Terminal Image Display](#terminal-image-display)) |
| `none` | Nowhere; the images are only saved. `SKIP_DISPLAY=1` means the same |

Any other value stops the run before it calls any provider, with `IMAGE_DISPLAY must be gallery, pane or none, got '<value>'`.

The gallery needs `python3` 3.9 or later. Without it the run uses `pane` and says so on stderr. On macOS, `/usr/bin/python3` counts only after you install the Command Line Tools (`xcode-select -p` names a path), because running it before that opens an install dialog.

The first run starts a small server, `scripts/gallery-server.py`, on 127.0.0.1 and opens the page in the default browser (`open -g` on macOS, so the browser does not take focus; `xdg-open` on Linux). The browser gets a one-time address, `/launch/<code>`, which works once within a minute and sends it on to the page, so the page's token never shows up in a command line. The code does, for a moment. If another user on this machine reads it and uses it first, they get the page and your tab shows an error. Later runs reuse that server, and open the page again only when no page is open, at most once every 10 seconds. Over SSH, or where the run cannot open a browser, it prints the page's address on stderr instead: `image gallery: open http://127.0.0.1:<port>/<token>/ to watch the images`. The generate tool's result carries that line. The address holds the token, so don't share it: anyone on this machine who has it can open the gallery and delete the image files it lists. A server that cannot start costs one line on stderr; the images are still saved.

The page has the four parts of a reference board: a wall of every image, a filmstrip of runs along the wall's foot, and two panels that float over the wall, the rail of projects at its top left and the inspector at its top right. Each panel is as tall as what it holds, up to the window's height, past which it scrolls.

The wall shows the frames of every run, newest run first, in rows that fill its width edge to edge. Two runs that start in the same second can show in either order, on the wall and in the filmstrip. Each image keeps its own shape: a frame takes the shape of its image once the browser has loaded it, before that the aspect ratio its run asked for, else a square, from 1:4 to 4:1. The browser remembers the shapes of the newest 1,000 images it loaded, by the image's address without the page's token, so a reload lays the wall out at once. A failed or stopped frame, or one whose image the server cannot tell is there, is at least square, so its text has room. A run shows only its own providers' frames, in the order Gemini, OpenAI, xAI, OpenRouter. In Run mode, a slim spine stands at the left of each run's first frame. It shows the run's state as a mark that differs by shape as well as color (a ring while Working, a disc when Done, a diamond when Failed, a square when Stopped), the **Retry** offer with its time left while it lasts, when the run started and the first words of its prompt. A click on the spine selects the run's first frame. The spine stands out while its run holds the selection or the pointer is on one of the run's frames. Select the `No frames` square to inspect a run that has no frames.

**Group** beside **Image size** starts on **Run**, with a spine beside each run’s first frame. **Day** removes the spines and groups runs by their local start date, newest day first. Each day fills its own rows under Today, Yesterday or the date, including the year for earlier years. Frames show Working or Failed when their run has that state. While a run's **Retry failed** offer lasts, a slim upright **Retry failed** button with its time left stands at the left of the run's first frame, where the spine stands in Run mode, and stays with that frame when the row wraps. A click or Tab and Enter press it without selecting the run first. A screen reader names it by the failed providers and the start of the run's prompt. Switching keeps the selected frame in view, and the browser remembers the choice across reloads.

A frame says Waiting until its provider starts, then Generating and the median time of that provider and model's recent runs, while its caption counts the time. When earlier runs of that provider and model finished, a line along the frame's bottom edge fills over their usual time and stops short of the end. A retry shows as Retrying, with the request's number, as in `Attempt 3 of 4`, and a dashed line. When the image arrives, the frame shows the image alone; pointing at it shows the caption over the image's foot: the provider, the seconds it took and the model. A frame without an image shows its caption at its top all the time. The provider's name has its own mark before it, here and on its toggle under Providers, in the text's color. xAI's mark is the SpaceX symbol, since xAI is now SpaceX Super Intelligence. `THIRD-PARTY-NOTICES` says where each mark comes from. A failed frame shows the HTTP status in red, with the API's error code when the error text has one (`Error` when the text has no status), then the message; the inspector shows the whole error text. A provider whose process died shows a hatched Stopped frame. A frame whose image file is gone, moved or deleted outside the gallery, leaves the wall and the filmstrip, and a run left with no frame to show leaves with it. A finished run whose other frames all failed leaves too, and its failed frames and their **Retry** go with it. The server checks each image on every scan, so a file you delete or move by hand takes its frame off the page within a second, and one you put back shows again; the page asks for no image the server knows is gone. An image that the server lists but the browser fails to load turns its frame into a tile at the image's own shape, which can be narrower than square, that says `moved or deleted`, with the caption at its foot. A frame whose image the server cannot tell is there, because its path is relative or holds a null character or the server cannot look at it (a folder it cannot read, say), shows a tile at the frame's shape that says `can’t be shown`, with the provider and time at its top. Its **Delete image…** dialog lists the file as kept with the reason, such as `Permission denied`, or, for a symlink whose target the server cannot look at, lists the link, which the delete removes.

**Image size** at the end of the top line sets the height of the wall's rows, from 96 pixels up to the width of the wall, where a square image is as wide as the wall, less the spine's room before a run's first frame; it starts at 272 pixels. Every row but the last grows taller to fill the wall's width, up to 1.6 times that height; the last row keeps it. Holding Ctrl while you turn the scroll wheel over the wall, or pinching on the trackpad, does the same and keeps the frame under the pointer in place on screen; on macOS, holding Cmd works too. The page itself does not zoom. The - and = keys (or +) change the height one step of 16 pixels while the focus is not in a text field; the last step up stops at the width of the wall. The browser remembers the height across reloads; one that blocks site data starts at 272 pixels. A height greater than the width of the wall draws rows as high as the wall is wide, and comes back when the window is wide enough again; the slider's right end, = and zooming in leave it as it is. Rows lower than 200 pixels show less: a failed frame shows its status, not the message, a frame at work leaves out its usual time or attempt, and the caption leaves out the model.

A click on a frame selects it, and the inspector shows it. The arrow keys move the selection. Left and Right go in the wall's order, Up and Down to the nearest frame across in the row above or below on screen, and Home and End to the first and the last frame. The wall is one stop for Tab, the selected frame. Double-click a frame, or press Enter or Space on the selected one, to open it in the loupe. The selection stays on its frame as runs land and change; when its frame leaves the view, through the provider filter, a delete or its image file going away, the frame that takes its place in the wall's order takes the selection. A switch to another project selects its first frame, unless the selected frame belongs to that project. When the focus is on a frame that leaves, it moves to the frame that takes the selection, or to the wall around the frames when no frame shows. The arrow keys also move the selection while the focus is on the wall around the frames, where it goes after a delete or when you close a toast.

The inspector shows the selected frame large. A click on it opens the loupe, and it drags out like any image. Under it are the frame's actions: **Open**, which opens the loupe, **Reveal in Finder** (**Show in folder** off macOS), which shows the file in Finder (its folder on Linux), **Full size**, which opens it in a new tab, **Retry** for a failed frame and **Delete image…**. A failed frame's whole error text follows, selectable. Then come the run's whole prompt with its line breaks, selectable, any problem the server had reading the run, **Copy prompt**, which copies the whole prompt to the clipboard and says in a toast that it did, or why it could not, and **Edit prompt**. The loupe shows the whole prompt too. **Details** gives the provider, the model, the seconds the frame took (counting while it works, `Failed` for a failed frame), a finished frame's cost (see [Frame Cost](#frame-cost)), the image's size in pixels once it has loaded, the aspect ratio and size the run asked for, when the run started, the project (the last folder of its working directory; hover over it for the whole path) and the image file's name (hover over it for its path). **Run** gives the run's state, one of Working, Done, Failed (it finished with no image, not even one deleted since, and at least one error) or Stopped (its process died before it finished), and for a run still working when it last changed, as in `Updated 10 s ago`. Under it comes **Delete run…**. When the selection moves to another frame while the focus is on one of the inspector's buttons, as when the selected run leaves the page, the focus goes to the selected frame on the wall, so Enter or Space never presses another frame's **Retry** or **Delete**. While the run's **Retry failed** offer lasts, it stands at the top of the inspector, above the preview. A run with no frames shows its prompt, its details and the run's actions alone. In a window wider than 900 pixels, the inspector's foot lists the keys the page answers to.

The filmstrip along the foot of the wall holds a button per run, newest first: a small thumbnail per frame, cropped square, or a mark for a frame without an image (a dot while it works, a ring while it retries, a cross when it failed, hatching when it stopped, a dash when the page cannot show its image or the image fails to load), over the run's state, unless Done, and when it started. A click scrolls the wall to the run and selects its first frame. J and K select the first frame of the next and the previous run, while the focus is in no text field, menu, slider, radio button or prompt editor and neither the loupe nor a dialog is open; in the filmstrip, Left and Right do the same and keep the focus there. The filmstrip outlines the current run's button and makes it its one stop for Tab. When the focus is on the button of a run that leaves the view, it moves to the button of the run that now holds the selection, or to the wall around the frames when no run shows. It scrolls the button into view when the current run changes, and once you scroll the filmstrip along, the button keeps its place as runs land. At the filmstrip's start, runs that land show there and can push the button out of view, and a filmstrip that shows again when the window widens past 720 pixels does not scroll to it. A mouse wheel over the filmstrip scrolls it sideways.

In a window 900 pixels wide or narrower the inspector docks along the window's foot, 40% of its height, with the filmstrip over it, and the rail still floats at the top left. At 720 pixels or narrower the filmstrip hides, and the rail becomes rows of project and provider chips over the wall.

The button at the right of a panel's title row, or [ for the rail and ] for the inspector, collapses the panel to a pill in its corner. The page's tooltips and key list call the rail the sidebar. The rail's pill shows the wall's mark, Gallery and the project in view; the inspector's shows a thumbnail of the selected image, when it has one, and Inspector. A click on a pill, or the panel's key again, opens the panel. A panel that collapses with the focus in it hands the focus to its pill, and a click on a pill puts the focus on the panel's collapse button. The wall keeps clear of an open panel in its corner and takes the room of a collapsed one, and a pill at the top moves the wall's top line down below it. As the rows reflow to the new width, a page at its top stays at its top. Further down, the selected frame keeps its place on screen, or the first frame on screen does when the selected one is off screen. Either way, when the selected frame was in full view and the change would leave it off screen or under a pill, the filmstrip or the docked inspector, the page scrolls just far enough to show it again. \ hides both panels and their pills, the docked inspector too, moves the focus from them to the wall, and a toast says so; \ again brings them back as they were, and so do [ and ], with that panel open. The keys work while the focus is in no text field, menu, slider, radio button or prompt editor and neither the loupe nor a dialog is open; holding one down acts once. The docked inspector collapses to a pill at the window's bottom right, and the wall takes its room along the foot. At 720 pixels or narrower the rail's chips always show: [ does nothing there, and a rail collapsed in a wider window comes back collapsed when the window widens again. The browser remembers the panels you collapsed across reloads; one that blocks site data starts with both open. What \ hides comes back on a reload.

In a window wider than 900 pixels, drag the inspector by its title bar to move it over the wall. It stays where you drop it, with at least 120 pixels of its width and the full height of its title bar inside the window, and the wall then takes the room it had at the top right. A double-click on the title bar puts it back at the top right and the wall makes room for it again. When the window gets smaller the inspector stays inside it, and it goes back to where you dropped it once the window is large enough again. In a narrower window it docks along the foot and does not drag, and the place you dropped it comes back when the window widens. The browser remembers that place across reloads; one that blocks site data, or a saved place that is not two numbers, starts the inspector at the top right.

The rail lists the projects, the one with the newest run first, with a dot on the ones generating now. Click one to see only its runs; a reload keeps the choice. Under the projects, **Providers** has a toggle for each of Gemini, OpenAI, xAI and OpenRouter, all on at first. Turning one off hides its frames in every run, and hides a run left with no frame to show. It works together with the project you picked, and the counts in the rail count only the runs still shown, which leaves out runs whose images are all gone. The browser remembers the choice across reloads; one that blocks site data starts with every provider on. A provider outside the four has no toggle and always shows. When nothing shows, the page says why. With every provider off, it says so. When no run of the projects in view would show even with every provider on, because their images are gone or deleted, it says the images are gone. When a provider turned off hides the rest, it says no run has a frame from the providers turned on. The filter only hides; **Delete run…**, **Delete project…** and **Clear N gone runs…** act on whole runs, the hidden providers' frames and images included, and the **Delete project…** dialog says so in one sentence while a provider the project saved images from is off, as does the **Clear** dialog while a provider of the gone runs' frames is off. **Clear N gone runs…** counts a project's gone runs whatever the filter hides. The switch at the bottom of the rail picks Auto (follow the system's light or dark mode), Light or Dark, and the browser remembers the choice. When a `run-all.sh` run has a failed provider and a page is open, the run waits up to `DISPLAY_PANE_RETRY_WAIT` seconds (45) for the run's **Retry failed** button, which re-runs only the failed providers. The button, in the inspector, counts down the time left, and so does the run's spine, or in Day mode the run's own button at the left of its first frame. With no page open it makes no offer and returns at once.

The inspector has **Delete run…** for a finished run. A project's row in the rail shows a trash button when you hover over it or tab to it, and with a project selected the top line has **Delete project…**. Each one first opens a dialog that says how many image files it deletes from disk, counting only those still on disk, lists each by its path, lists each file that is already gone apart as already gone, lists each file that stays with the reason (a file the server cannot look at stays, naming the error, and never counts as gone), and says this can't be undone. When none of the files is on disk any more, the dialog says the delete only removes the gallery entry. Cancel has the focus; **Delete** removes the runs from the gallery and deletes those files. A run still generating, or one with its retry offer open, has no **Delete run…**, and a project's delete leaves those runs where they are and says how many it leaves. The server deletes only the files that the run's own records name as its images, and only if each path is absolute and its file name ends in `-<provider>` and `.png`, `.jpg`, `.jpeg`, `.webp` or `.gif`, as in `hero-gemini.png`. A file that breaks that rule stays on disk while its run leaves the gallery, and so does a path that is relative or holds a null character. The dialog lists each one as kept with the reason before you confirm. A single provider script called with `--output ./generated.png` records such a file. For a symlink it removes the link, not the file the link points to. The page sends only the files still on disk, so a file that comes back after the dialog opened stays; the server answers a listed file that is already gone as missing, not as a failure, and deletes the run all the same. A file that another run in the gallery also names stays, and the dialog marks it as kept: once you delete a file by hand, a newer run can save to the same path, and deleting the older run then leaves the newer image alone. The server compares the files the paths lead to, not the paths' text, so a run that names the file through a symlinked folder, a symlink to it or a doubled slash counts too. When one delete takes every run that names a file, the file goes too. A file that another run used as an input image, as an edit of it does, stays as well, and the dialog marks it as kept by that run. If any run folder under `runs/` has a status log or `meta.json` that does not parse, the server cannot tell which files that run needs. It then deletes nothing, and the dialog says **Could not delete** and names the run. Remove that run's folder to delete again. The page sends the paths its dialog listed for each run, and the server deletes only those that the run's records still name. A file that something made worth keeping after the dialog opened, such as a run that names it since, stays, and the dialog then lists each file it kept and why. If the run is still generating, the server deletes nothing of that run, and the dialog names the run and the reason.

With an image frame of a finished run selected, the inspector has **Delete image…** too. It deletes that one frame by the same rules: the same dialog asks first and lists the image file, or the file that stays and why, and **Delete** deletes the file and leaves the run's other frames as they are. The frame then leaves the wall and the filmstrip, and so does a run left with no frame to show, or with only failed frames, which go with their **Retry**. The server writes a `deleted` record for the frame into the run's status log, so the frame stays deleted after the server restarts and the run no longer names that file: a later **Delete run** leaves it alone, and another run may save to the path. A frame of a run still generating has no **Delete image…**, and while any run folder does not parse, a frame's delete deletes nothing, as a run's does. A frame whose image is gone leaves the wall, so it has no **Delete image…**; it stays in its run's record until **Delete run…** (while another frame of the run still shows), **Delete project…** or **Clear N gone runs…** removes the run.

When runs whose images are all gone are among the project's runs, the top line has **Clear N gone runs…**, whatever the provider filter hides. Those runs leave the wall, the filmstrip and the counts, but the gallery keeps their records until you clear them, so a run whose image you put back shows again. It follows the rail: with All projects it counts every such run, with a project only that project's. A run counts once it has ended, nothing holds it, at least one of its frames saved an image, and each frame's image is gone, you deleted the frame, or the frame failed. An image the server cannot tell is gone, such as one saved with a relative `--output` or in a folder it cannot read, keeps its run off the count while its frame shows it. Once you delete that frame it counts as any deleted frame does, though its file stays on disk. An image on a drive that is not mounted, or one iCloud has removed from the Mac to save space, counts as gone: the server cannot tell it from a deleted one. A run whose frames all failed never saved an image, so it stays Failed with its **Retry**. The button opens the delete dialog, which lists the runs by prompt and says it deletes no image file; Cancel has the focus. **Clear** removes those runs from the gallery: the page sends the delete with no file listed for any of them, so the server deletes no image file, even one that came back since. A run that started generating again since the dialog opened stays, and the dialog names it.

The inspector offers **Edit prompt** under the prompt for runs started by a provider script on its own or by `run-all.sh`, even when every provider failed. The generate tool and `/claude-image-generation:generate-image` both use `run-all.sh`. It opens the prompt in an editor in the prompt's place that grows with the prompt up to 16 lines, then scrolls, and opens at the prompt's start, with an **Aspect ratio** and a **Size** menu set to the run's own, and one button per provider with the run's own providers turned on. **Resend** (or ⌘↩, Ctrl+↩ off macOS) has the server start `run-all.sh` again in the run's working folder, with the edited prompt, the aspect ratio and size you chose as `--aspect-ratio` and `--size`, and the providers you turned on. The run's mode, input images and per-provider extra arguments stay as they were, except the flags that set the shape: a ratio or size you choose replaces the extras' `--aspect-ratio`, or their `--image-size`, `--resolution` and `--size-tier`, for every provider, and either one replaces openai's `--size`. A run that gave no `--aspect-ratio` or `--size` of its own, such as one from version 2026.11.2 or older, whose generate tool passed `aspectRatio` to gemini and xai as extra arguments, shows the ratio and size its extras ask for when they agree, and **Provider default** otherwise. Choosing **Provider default** for a menu that showed a value drops that value's flags from the extras too; a menu that showed **Provider default** leaves them as they were. The images go in the folder of the run's own output base, where its images went, as `image-<YYYYMMDD-HHMMSS>-<provider>.png`, readable by you only (mode 600), and the new run shows on the page as a run of the same project. The editor stays open while you select another run, and comes back with what you typed when you select a frame of its run again. When its run leaves the page, deleted from another tab, say, the editor goes with it, and the keys you type next leave the selection and the image size alone until you move the focus. Its results never reach Claude. The server never overwrites a file: when one of those paths already exists, as a file or a symlink (a dangling one too), it starts nothing, and an error toast names the path. It also refuses a blank prompt, one over 100,000 bytes or with a null character, an aspect ratio other than `W:H` with sides above zero or a size other than `1K`, `2K` or `4K` (the generate tool's rules), no provider, an unknown provider or one named twice, and a run whose working folder, image folder or input image no longer exists, naming it. The editor stays open, with the reason in an error toast. Older runs without recorded arguments have neither **Edit prompt** nor **Retry**. A provider with no API key in the server's environment fails with its usual error frame. The resent `run-all.sh` writes its output to a file in `resend-logs/` in the gallery folder, which keeps the newest 50. If it exits before it starts a run, the error toast shows its exit status and last lines of output, with API keys replaced by their variable names. If it has not started its run within 15 seconds, the editor closes and a toast says the resend started, and its run shows on the page once it begins. The server finds that run by a launch id it passes in `IMAGE_GALLERY_LAUNCH_ID`, which the run records in its `meta.json`.

Once a run with recorded arguments ends, **Retry** runs the failed provider again in the same run with its original prompt, mode, inputs, shape and extra arguments. It saves `<output base>-<provider>.png` with mode 600. A standalone script uses its entire output path as the base, so retrying `hero.png` with Gemini saves `hero.png-gemini.png`. The frame shows Generating, then the image or the new error, and the run says Working until it ends; a failed retry makes no **Retry failed** offer, since the frame's own button is the way back. Its results never reach Claude. The server never overwrites a file: when that path already exists, as a file or a symlink (a dangling one too), it starts nothing and an error toast names the path. The button shows only when the run has ended with no frame still at work, so a run whose process died while a provider was generating has none, and only when the frame's last record is an error. While a retry is starting, the server refuses a second click and a delete of the run, so you pay the provider once. When the server cannot hold the run for the retry, the retry stops before it calls the provider and an error toast says why. **Delete run** then deletes the retried image like any other the run saved, since the run's records name it. The server starts `run-all.sh` for a retry as it does for a resend, with the same environment and its output in `resend-logs/`. If it exits before the retry starts, the error toast shows its exit status and last lines of output. If the retry has not started within 15 seconds, the frame shows it once it begins.

Drag an image, from the wall or the loupe, into another app, such as Finder, PureRef, Figma or Slack, to drop it there as a file named like `0.jpg`, not with the image's own file name. The drag carries the image only, never its address, which holds the page's token, and the page's links, such as **Full size** and the projects in the rail, do not drag at all. This holds in Chromium browsers, such as Chrome and Arc; nobody has checked Safari or Firefox yet. The inspector's preview drags out through the same rule, though nobody has checked that drag yet. In the loupe, Left and Right move across the providers of the run, Up and Down move between runs, R reveals the file, and Esc, Space or a click outside the image closes it and selects the frame it shows. It also closes by itself when its frame leaves the page: its image file goes away, another tab deletes the frame or its run, or the project in view changes, as with the browser's Back button. The selection then stays on the selected frame if that frame still shows, or moves as it does whenever the selected frame leaves the view, and the focus goes to the wall around the frames. ⌘C (Ctrl+C off macOS), or the loupe's **Copy image** button, puts the image on the clipboard as a PNG, the file's own pixels; the page converts a JPEG, WebP or GIF to PNG first. Text you selected in the loupe's prompt copies as text instead. A toast says `Copied the image.`, or why it could not copy, such as `The browser did not allow copying the image.` The scroll wheel or a pinch over the loupe's image zooms around the pointer, out to the fitted size (or the actual size, when that is smaller) and in to 8 times the actual size. 1 shows the actual size, one image pixel to one pixel of the screen, and 0 or F fits the image again. Zoomed in until the image is larger than the loupe, drag it to move it; the drag leaves the loupe open and takes no image out. Shift and an arrow key move it too, a tenth of the loupe at a time, the way scrolling does: Shift+Right shows more of its right side. The arrow keys alone still move to another image. An image that still fits the loupe drags out as a file, zoomed in or not. G shows the image in grayscale and H flips it left to right, as do the loupe's **Grayscale** and **Flip horizontally** buttons. Both stay on as you move between images and turn off when the loupe closes. Each image opens fitted, and the zoom never animates.

The page reports what happens in toasts at the bottom right of the wall, clear of the filmstrip and of the inspector open in its corner, and over the loupe and the delete dialog too. A toast about one run or frame names it first: the provider, for a frame, then the start of the run's prompt. A toast that reports success fades: `Copied the prompt.` and `Copied the image.` after 4 seconds, `The resend started and will appear in the gallery.` after 10. An error stays until you close it with its × button or the action it reports on runs again. **Reveal in Finder** and a frame's **Retry** report in one toast, each taking back the toast the other left, and **Copy prompt** and **Copy image** report in one, so a later copy's result replaces an earlier copy's error. The resend editor's error also goes when the editor closes or its run leaves the page. When the page loses the server, a toast says `Reconnecting…`, or `Turned away: open the address the image tool printed` when the server refuses the page, until the page is back; it then says `Live` and fades after 3 seconds. The first connection shows no toast. A new toast from the same source takes the place of the one before. At most four toasts show at once, the oldest going first, besides the connection's toast, the version's and a resend editor's error, which newer toasts never push out. A screen reader reads errors at once and other toasts politely.

The server binds 127.0.0.1 only. It answers only requests whose Host header is `127.0.0.1:<port>` and whose path starts with its token, as in `/<token>/events`. It sets no cookie, so other servers on 127.0.0.1 never get the token. Buttons must post with the page's own Origin. The page renders run data as text under a `default-src 'self'` Content-Security-Policy. The token stays the same across restarts, so an open page reconnects after one. The server stops after 30 minutes with no image run going, no resend it started still running and no page open. It keeps the newest 200 runs. Removing older runs never removes their image files; only the delete buttons do that. A run folder it cannot read stays off the page, and `server.log` gets one line naming the folder and the reason. After a plugin update, the next run replaces a server of an older version. A run never replaces a server of its own version or a newer one; it uses that server, as a session that has not restarted since an update does. Versions compare part by part as numbers (`YYYY.M.PATCH`, so 2026.11.10 is newer than 2026.11.2), and a version not of that form counts as older. An open page reconnects to the new server on the same port, so the run opens no second tab. When that server's version differs from the one that served the page, the page reloads itself to get the server's own script, once per version; a page still out of step after that reload says so in a toast that asks you to reload it and stays until you do. Runs reach the server through `server.sock`, a socket in the gallery folder, so they never send the token to its port. An open tab does. It keeps reconnecting to the same port with the token in its address. If the server stops and another program on this machine takes that port before the tab reconnects, that program receives the token. Anyone who has the page's address can also delete every image file the gallery lists, as the delete buttons do: the Origin check stops other web pages, not a program that sends the token itself. A leaked token puts those files at risk, not only the view of them. It also spends money: anyone who has the address can resend a prompt as often as they like, to any provider whose API key the server holds. The server holds the keys in the environment of the run that started it, and resends use those keys. A key you add or rotate later reaches resends only after the server restarts, which happens once it stops on its own or you end its process.

| Variable | Default | Purpose |
|----------|---------|---------|
| `IMAGE_DISPLAY` | `gallery` | `gallery`, `pane` or `none` |
| `IMAGE_GALLERY_DIR` | `$XDG_STATE_HOME/claude-image-generation/gallery`, else `~/.local/state/claude-image-generation/gallery` | The server's files (`server.sock`, `server.lock`, `token`, `last-port`, `server.log`), the output of each resend under `resend-logs/`, and one folder per run under `runs/`. If a file of yours in that folder has the name `server.sock`, the gallery leaves it alone. The run then saves its images without the gallery and prints a line asking you to move the file. The run makes the default folder, and a folder you name that does not exist yet, readable by you only. A folder you name that already exists keeps its permissions. The run uses it only if you own it and its permission bits let no other user write to it. Otherwise images show as with `pane`, and stderr says so. For a symlink, the check looks at the folder it points to. The check does not read macOS ACLs. It also happens before the run writes to the folder, so another user who can write to the folder that holds yours, such as `/tmp`, can create or swap your folder or link after the check. Name a folder inside one that only you can write to, such as your home folder |
| `IMAGE_GALLERY_NO_OPEN` | unset | `1` never opens the browser and prints no address |

### Frame Cost

The gallery gives each frame that saved an image a cost in US dollars, taken from the provider's own answer:

| Provider | Cost | Read from the answer |
|----------|------|----------------------|
| Gemini | Estimated | `usageMetadata`: the prompt's tokens, the image and text tokens of the candidates and the thought tokens, at the rates in `scripts/image-prices.json` |
| OpenAI | Estimated | `usage`: the text and image input tokens and the output tokens, at the rates in `scripts/image-prices.json` |
| xAI | Reported | `usage.cost_in_usd_ticks`, xAI's charge for the request at 10,000,000,000 ticks to the dollar |
| OpenRouter | Reported | `usage.cost`, OpenRouter's charge for the request in dollars |

When a provider script saves an image, it writes `costs/<provider>.json` in the run's folder before it marks the frame complete: the model it asked for, the image's path and the answer's usage object as given (`null` when the answer had none). Each image replaces the provider's earlier record. The server prices that record whenever it reads the run, and gives the frame a `cost` in the page's snapshot:

- `{"basis": "reported", "usd": 0.04}`: the provider's own charge.
- `{"basis": "estimated", "usd": 0.0336}`: token counts times the table's rates, rounded to the millionth of a dollar.
- `{"basis": "none", "usd": null, "reason": "no price for gemini model gemini-x in scripts/image-prices.json"}`: the answer came back, but it gives no cost the gallery can read. The reason says why: a model missing from the table, a count the usage lacks, a provider that reported no charge, or a charge that is negative or too large to hold as dollars. The gallery never puts a guessed price or a zero in its place.
- `null`: no record names the image the frame shows. That is the case for a failed frame, for a frame of a run whose provider wrote no record (any run older than the cost feature, for one), and for a record the run could not write or the server could not read, which includes one whose usage holds a value of the wrong kind, such as text where a count or a charge goes, a count larger than any answer gives, or a list where a string goes, and one that holds a number too large or small to read, such as `1e9999999999999999999`. A run prints `Could not record this image's cost for the gallery` on stderr when it cannot write one, and the server writes a line to `server.log` for a record it cannot read.

The inspector's **Details** show a finished frame's cost on its **Cost** row: a reported charge as `$0.022`, an estimate as `≈ $0.0336 (estimate)`, a cost above zero too small to show at four decimal places as `< $0.0001` and a charge of zero as `$0.00`, `Unknown` for basis `none` (the reason shows when the pointer rests on it), and `Not recorded` for `null`. A frame at work or failed has no **Cost** row.

An estimate uses the Standard paid-tier rates, not Batch, and counts only what the answer's usage counts. It leaves out Gemini's Google Search grounding fee (charged per search request beyond the free allowance) and any discount for cached input. The estimate prices OpenAI output tokens the answer does not break down as image output, the only output the pricing page prices for these models. An answer that counts text output tokens from OpenAI, or Gemini candidate tokens of a modality other than text or image, gets no estimate. Requests that failed, retried or went to a fallback model before the one that saved the image are not counted. For a request OpenRouter sends with your own provider key, `usage.cost` is what OpenRouter charges, and no doc confirms whether it includes the provider's own charge.

The prices in `scripts/image-prices.json` go stale: providers change them without notice. Each entry names the pricing page its rates came from and the day someone read them there. To update a price, read that page, then change the entry's rates, `source` and `read` date. The rates are US dollars per million tokens of each kind the estimate reads: `input_text`, `input_image` and `output_image` for OpenAI, and `input`, `output_text` (text and thinking) and `output_image` for Gemini. A new model needs an entry of its own: a model missing from the table gets no estimate. Because the server prices at read time, an edit to the table changes the cost of every frame already in the gallery, older ones included, after the server restarts.

### Display Size

Control the terminal image display dimensions (in pixels):

| Variable | Default | Purpose |
|----------|---------|---------|
| `DISPLAY_IMAGE_WIDTH` | `512` | Max image width in pixels for terminal display |
| `DISPLAY_IMAGE_HEIGHT` | `512` | Max image height in pixels for iTerm2 display |
| `DISPLAY_PANE_IMAGE_PCT` | `30` | Image width in the streaming pane under iTerm2, as a percent of the pane width |
| `DISPLAY_PANE_IMAGE_PX` | `240` | Longest edge, in pixels, of the preview copy the streaming pane draws; sets sharpness, not on-screen size |

The first two apply to inline display (iTerm2, Sixel), to the tmux panes a direct `display_image` or `display_images` call opens, and to Sixel in the streaming pane. Under iTerm2 the streaming pane sizes images with `DISPLAY_PANE_IMAGE_PCT` instead.

### Available Gemini Models

| Model | Characteristics |
|-------|-----------------|
| `gemini-nano-banana-3` | Google's flagship image model, 14 aspect ratios (incl. extreme 1:4, 8:1), 1K-4K resolution, up to 14 reference images (default, "Nano Banana 3", GA since 2026-12-08) |
| `gemini-3-pro-image` | Pro tier, premium quality, 10 aspect ratios, up to 14 reference images ("Nano Banana Pro", GA since 2026-05-28) |
| `gemini-3.1-flash-image` | 14 aspect ratios (incl. extreme 1:4, 8:1), 512-4K resolution, thinking, Google Search grounding ("Nano Banana 2", GA since 2026-05-28) |
| `gemini-nano-banana-2.1` | Flash tier ("Nano Banana 2.1", released 2026-10-06), Google's replacement for `gemini-3.1-flash-image`; the model the plugin falls back to when the default is unavailable to the key |
| `gemini-3.1-flash-lite-image` | Cheapest tier ("Nano Banana 2 Lite") |
| `gemini-2.5-flash-image` | Previous generation, 1K only (earliest shutdown 2027-03-15; Google's replacement is `gemini-3.1-flash-lite-image`) |

The `-preview` IDs of the two GA models still answer as of 2026-09-02 but passed Google's earliest shutdown date (2026-06-25) and are gone from its model tables; pass the GA IDs.

### Available OpenAI Models

| Model | Characteristics |
|-------|-----------------|
| `gpt-image-2.6-sunburst` | Built for detailed work and precise edits (default) |
| `gpt-image-2.6-flare` | The faster 2.6 model |
| `gpt-image-2.5-sunburst` | The model the plugin falls back to when the default is unavailable to the key |
| `gpt-image-2.5-flare` | The faster 2.5 model |
| `gpt-image-2` | Snapshot `gpt-image-2-2026-04-21` |

`gpt-image-1.5` and `gpt-image-1-mini` shut down on 2026-12-01 and are gone from `/v1/models` (checked 2026-12-09); OpenAI names `gpt-image-2.5-sunburst` or `gpt-image-2.5-flare` as their replacement. `gpt-image-1` shut down on 2026-10-23.

### Available xAI Models

| Model | Characteristics |
|-------|-----------------|
| `grok-imagine-image-2.0` | Flagship since 2026-08-07: `--quality` low/medium/auto, up to 5 reference images, `21:9` and `5:2` ratios (default) |
| `grok-imagine-image` | Standard tier, 1K/2K resolution, 300 RPM, same endpoint; no `--quality` and no 21:9 or 5:2 |

xAI has also retired `grok-imagine-image-quality`, the quality mode launched 2026-05-06 that `grok-imagine-image-pro` redirected to after its own 2026-05-15 retirement: the API answered HTTP 404 for it on 2026-11-26.

### Available OpenRouter Models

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

## Usage

### Slash Command

```
/generate-image a golden retriever in a field of sunflowers
/generate-image --edit ./photo.png remove the background and make it transparent
```

Without the generate tool (see Generate Tool under Usage), the command prompts you to select a provider (Gemini, OpenAI, xAI, OpenRouter, or all in parallel) and an output path.

### Provider Status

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

### Agent (Automatic)

The `image-generator` agent triggers automatically when conversation context involves image creation. It handles provider selection, parallel generation, and result delivery without requiring the slash command.

### Generate Tool (function hooks, early access)

On Claude Code builds with function hooks, the plugin also registers a tool, `mcp__claude-image-generation__generate`. The model calls it with a typed input instead of writing a `bash scripts/run-all.sh ...` line:

| Field | Required | Meaning |
|-------|----------|---------|
| `prompt` | yes | What to draw, or how to change the input images |
| `providers` | no | Any of `gemini`, `openai`, `xai`, `openrouter`; omitted, the `Default providers` setting |
| `outputBase` | no | Path without extension, anywhere on disk; each provider saves `<outputBase>-<provider>.png`. Omitted, `<Output directory>/image-<timestamp>` |
| `inputImages` | no | Images to edit; any entry switches to edit mode |
| `aspectRatio` | no | `W:H` such as `16:9` or `19.5:9`, for every provider (see [Aspect Ratio and Size](#aspect-ratio-and-size)) |
| `size` | no | `1K`, `2K` or `4K`, for every provider (see [Aspect Ratio and Size](#aspect-ratio-and-size)) |

The tool runs `scripts/run-all.sh`, so the gallery (or the streaming pane) and the retry offer work as they do for the slash command. It answers with a `saved` or `missing` line per expected file, the exit code, and whatever the providers printed. When no provider saved a file it refuses the call, with the same text. It also refuses a call that fails a field check before anything runs: a blank prompt, a prompt over 100,000 bytes or with a null character (U+0000), a field of the wrong type, an unknown provider or one named twice, an `outputBase` that is blank, ends in `/`, or ends in `.png`, `.jpg`, `.jpeg` or `.webp` (any case), a control character in `outputBase` or an `inputImages` path, an aspect ratio that is not `W:H` with whole or decimal sides above zero (so xAI's `auto` needs the scripts), or a `size` other than `1K`, `2K` or `4K`.

The tool never overwrites a file. When any `<outputBase>-<provider>.png` it would save already exists, as a file or as a symlink (a dangling one too), it refuses the call before any provider runs and names each such path. Choose another `outputBase`, or move the old files away first. The scripts keep the same rule on their own (see Direct Script Usage).

A call runs for at most ten minutes, the most the engine allows a process. That covers the slowest provider plus the 45-second retry offer.

With `IMAGE_DISPLAY=pane`, outside tmux the tool shows no inline preview: it sends the providers' terminal image output to `/dev/null` (through `DISPLAY_IMAGE_TARGET`), so the images do not land on Claude Code's own screen. Inside tmux they stream into the pane as usual.

Three rows in `/config` set its defaults:

| Setting | Values | Default |
|---------|--------|---------|
| Default providers | `all` (gemini, openai, xai), `gemini`, `openai`, `xai`, `openrouter` | `all` |
| Image display | `gallery`, `pane`, `none` (see [Image Display](#image-display)) | `gallery` |
| Output directory | any path, relative to the session's working directory | `.` |

The slash command, the agent and the skill use the tool whenever the session offers it, and skip the provider and path questions. They fall back to running the scripts through Bash on builds without it, or when a request needs an option the tool does not take (quality, transparent background, a specific model, or another per-provider flag).

### Aspect Ratio and Size

The generate tool's `aspectRatio` and `size`, and `run-all.sh`'s `--aspect-ratio` and `--size`, ask every provider for the same shape. `run-all.sh` hands each provider script `--aspect-ratio <W:H>` and `--size-tier <1K|2K|4K>`, ahead of that provider's `--<provider>-extra` arguments, and records both values in the gallery run's `meta.json` (as `arguments.aspect_ratio` and `arguments.size`, only when given). It refuses a `--size` other than `1K`, `2K` or `4K`, and an `--aspect-ratio` that is not `W:H`, before any provider runs.

| Provider | Aspect ratio becomes | Size tier becomes |
|----------|----------------------|-------------------|
| gemini | `imageConfig.aspectRatio` | `imageConfig.imageSize` (`1K`, `2K`, `4K`); `gemini-2.5-flash-image` takes none, so the script refuses a tier for it before the request |
| openai | one `size` in `WxH` from the table below | the same `size` |
| xai | `aspect_ratio`; a single-image edit keeps the input image's shape, and the script prints a line that says so | `resolution` `1k` or `2k`; `4K` draws at `2k`, and the script prints `xAI draws at most 2k; drawing 2k for the 4K size tier` |
| openrouter | `image_config.aspect_ratio` on chat completions, `aspect_ratio` on the images endpoint | `image_config.image_size` on chat completions, `resolution` on the images endpoint; `x-ai/` models draw `2K` for `4K` and say so; `google/gemini-2.5-flash-image` takes none, so the script refuses a tier for it before the request |

Each provider script checks the ratio against the model it sends the request to, after a remembered fallback, and exits 1 before it calls the API when the model does not draw it. The error names the ratios that model draws, for example `Error: gemini-3-pro-image does not take aspect ratio 4:1; it takes 1:1, 2:3, ...`. When the default model answers that the key cannot reach it, the script checks its fallback the same way before sending the request again, and ends the provider unpaid when the fallback does not draw the ratio. The other providers still run. gemini checks its own models, xai each `grok-imagine-image` model (`21:9` and `5:2` only on `grok-imagine-image-2.0`, so its fallback `grok-imagine-image` refuses them), openai the ratios in the table below, and openrouter its `google/` and `x-ai/` models with the gemini and xai lists. A model none of these lists knows gets the ratio unchecked, and the script prints a line that says so.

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

### Direct Script Usage

Scripts are located in `scripts/` and can be invoked directly.

A provider script never overwrites a file. It refuses an `--output` that already exists, as a file or as a symlink (a dangling one too), before it calls the API. It decodes the image into a hidden temp file in the output's folder, then gives that file the output's name with a hard link. The link fails on anything that appeared at the path during the request, and never follows it: a file, a folder, a device, a named pipe, or a symlink to any of them. Such a run exits 1 with `Could not save the image to <path>: File exists`, and a failed save removes only its own temp file. A filesystem without hard links, such as FAT, cannot take the image: the save fails naming the path and the system's error (`Operation not supported` on macOS). `run-all.sh` gives each provider its own `<base>-<provider>.png`, so a provider whose file exists fails with that refusal while the others still run.

#### gemini.sh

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

#### openai.sh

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

#### xai.sh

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

#### openrouter.sh

OpenRouter is a gateway to many image models through a single key, so `--model` accepts any OpenRouter model slug that supports image output. The script sends each request to `POST /api/v1/chat/completions`. When that answers HTTP 404 with one of the two messages OpenRouter gives a model it serves only on its images endpoint, the script prints a line saying so and sends the same request once to `POST /api/v1/images`, with any input images as `input_references`. The two messages, seen on 2026-11-26, are `<model> is an image generation model and cannot be used with the chat/completions endpoint. Use the /api/v1/images endpoint instead.` (`openai/gpt-image-2`) and `No endpoints found that support the requested output modalities: image, text` (`x-ai/grok-imagine-image-2.0`). OpenRouter also sends the second one for a model with no image output, and the images request for that model then fails with its own error. When the default model gets either answer while its fallback is still pending, the script first falls back to `google/gemini-3.1-flash-image` on chat completions, as for any 404 (see [Model fallback](#model-fallback)).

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

#### run-all.sh

`run-all.sh` runs the chosen provider scripts in parallel as one run, on the gallery or in one streaming pane (see [Image Display](#image-display)).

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
| `--input-image` | file path, repeatable; forwarded to every provider in either mode (see [Reference Images and Multi-Image Composition](#reference-images-and-multi-image-composition)) | -- | Edit mode |
| `--providers` | comma-separated subset of `gemini`, `openai`, `xai`, `openrouter` | `gemini,openai,xai` | No |
| `--aspect-ratio` | `W:H` with both sides above zero, for every provider (see [Aspect Ratio and Size](#aspect-ratio-and-size)) | (none) | No |
| `--size` | `1K`, `2K`, `4K`, for every provider, handed on as `--size-tier` | (none) | No |
| `--gemini-extra` | one string of extra arguments for `gemini.sh`, split on spaces and tabs | (none) | No |
| `--openai-extra` | one string of extra arguments for `openai.sh`, split on spaces and tabs | (none) | No |
| `--xai-extra` | one string of extra arguments for `xai.sh`, split on spaces and tabs | (none) | No |
| `--openrouter-extra` | one string of extra arguments for `openrouter.sh`, split on spaces and tabs | (none) | No |
| `--gallery-run` | the id of a gallery run that has ended; the providers run again in it. Set by the gallery server for a failed frame's **Retry**, not for people; needs the gallery display | (none) | No |
| `--extra-words` | a JSON object of argument lists by provider, such as `{"openrouter": ["--site-name", "My Studio"]}`, each word handed on as one argument after that provider's extra arguments. Set by the gallery server to resend or retry a run that a provider script started on its own, not for people | (none) | No |

A provider's own flag in its extra arguments, such as `--image-size` for gemini or `--size` for openai, wins over `--aspect-ratio` and `--size`.

#### Reference Images and Multi-Image Composition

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

**Notes:**

- `run-all.sh` forwards every `--input-image` to each selected provider, in either mode. In `--mode generate`, Gemini and OpenRouter use them as references. OpenAI and xAI send no input image in generate mode, but they still check each file and refuse more images than they take (16 and 5) before any API call, so a generate run with more references than that fails for them while the others run.

### Retries

Each provider script retries a transient API error (HTTP 429, 500, 502, 503 or 504, or a network failure) up to three times, with a delay that doubles each attempt (1 second, 2 seconds, 4 seconds). `IMAGE_MAX_RETRIES` and `IMAGE_RETRY_DELAY` tune the count and the starting delay. Inside a streaming pane, a retry shows on the `waiting on` line as `(retry 2/3)`; once an image is on the pane that line is only written when the next block lands, so a retry that starts between blocks shows only in the final banner or error text.

When a provider run through `run-all.sh` fails outright, its error shows under a red `✗ provider error` heading, and if any provider failed the pane offers `[r] retry failed (xai) · [esc/ctrl-d] close 45s`. The offer counts down until the first image is on the pane; after that it shows the time budget once, as `[r] retry failed (xai) · [esc/ctrl-d] close (up to 45s)`, because a rewritten line erases the pane's images. Pressing `r` re-runs only the failed providers inside the same run; Esc closes the pane and the run returns with what it has. `DISPLAY_PANE_RETRY_WAIT` sets how long the offer stays open (default 45 seconds; 0 disables it), and a run with a failure can take that much longer plus one more provider round. In the gallery the offer is the run's **Retry failed** button, made only while a page is open, and once the run has ended each failed frame has its own **Retry** (see [Image Display](#image-display)).

### Model Fallback

When a provider's default model is unavailable to your key (unknown, retired, or not enabled for it), the script sends the same request once more with that provider's fallback model:

| Provider | Default | Fallback |
|----------|---------|----------|
| Gemini | `gemini-nano-banana-3` | `gemini-nano-banana-2.1` |
| OpenAI | `gpt-image-2.6-sunburst` | `gpt-image-2.5-sunburst` |
| xAI | `grok-imagine-image-2.0` | `grok-imagine-image` |
| OpenRouter | `google/gemini-nano-banana-3` | `google/gemini-3.1-flash-image` |

The script sends a model you name with `--model` or a `*_IMAGE_MODEL` variable as named and never falls back from it, so the error names the model to change.

The fallback runs only when the answer blames the model. That means HTTP 404, HTTP 403 (except on OpenRouter, where 403 means its moderation flagged the prompt), or HTTP 400 with a message saying the model does not exist or is not a valid model ID. A bad key, a bad parameter or a refused prompt fails the same way on any model, so it ends the run. The script retries a 429 or 5xx on the same model (see [Retries](#retries)). A run sends at most two models; if the fallback fails too, the script reports the fallback's error. On OpenRouter, when the fallback gets one of the two HTTP 404 messages that send a request on to the images endpoint (see [openrouter.sh](#openroutersh)), the run sends a third request, to `/api/v1/images` with the fallback model, and saves the image that request returns or reports its error.

The switch shows in stderr, for example `gpt-image-2.6-sunburst is unavailable to this key (openai, HTTP 400); drawing with fallback gpt-image-2.5-sunburst`. The line leaves out the API's own message, since xAI's names your account's team ID and stderr reaches pane logs and the tool result. In a streaming pane the provider's banner names the fallback model that drew the image.

Once the fallback answers HTTP 200, the script records that the default is unavailable to that key, even when that answer holds no image. The default's own unavailable answer is the evidence, and the fallback's 200 shows the account and endpoint work. Later runs send the fallback first, printing `gpt-image-2.6-sunburst is remembered as unavailable to this key; drawing with fallback gpt-image-2.5-sunburst`. Verdicts live in `${XDG_CACHE_HOME:-~/.cache}/claude-image-generation/model-verdicts/`, one file per provider, default model and key digest; the key itself never touches disk. A fallback that answers with any other status leaves no verdict, since a refusal that covers the whole account would fail both models.

| Variable | Default | Purpose |
|----------|---------|---------|
| `IMAGE_AVAILABILITY_TTL` | `86400` | Seconds a verdict holds. `0` makes every run try the default first. |

Delete the verdict directory to try the default again before the verdict expires.

## Provider Comparison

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

## Plugin Components

| Component | File | Purpose |
|-----------|------|---------|
| Plugin manifest | `.claude-plugin/plugin.json` | Plugin metadata, version and the /config rows (defaultProviders, display, outputDir) |
| Skill | `skills/image-generation/SKILL.md` | API knowledge, prompting tips, script reference |
| Command | `commands/generate-image.md` | `/generate-image` slash command |
| Status command | `commands/status.md` | `/claude-image-generation:status` slash command |
| Status script | `scripts/check-status.sh` | Per provider: key set, key accepted, model in the live model list |
| Price table | `scripts/image-prices.json` | Gemini and OpenAI token rates the gallery's cost estimates read (see [Frame Cost](#frame-cost)) |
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
| Parallel runner | `scripts/run-all.sh` | Forks all providers in parallel as one gallery run or under one streaming pane; holds a token for the batch |
| Display utility | `scripts/display.sh` | Decides the display mode, writes gallery runs, and does multi-protocol terminal image display (iTerm2, Kitty, Sixel, tmux pane, shared streaming pane with colored banners + pending-provider waiting line) |
| Gallery server | `scripts/gallery-server.py` | Serves the gallery's runs on 127.0.0.1, deletes runs or a single frame with their image files, starts `run-all.sh` again for a resend or a failed frame's Retry, prices each frame from the run's `costs/<provider>.json` (Gemini and OpenAI at the rates in `scripts/image-prices.json`, xAI and OpenRouter at the charge they report), and starts, reuses or replaces that server for `display.sh` |
| Gallery page | `scripts/gallery/` | The page, script and stylesheet the gallery server serves |
| API reference | `skills/image-generation/references/api-details.md` | Endpoint and payload documentation |
| Hooks module | `hooks/index.ts` | Registers the `generate` tool and serves its calls through `run-all.sh` |
| Tool input rules | `hooks/argv.ts` | Checks a `generate` call's input and builds `run-all.sh`'s argv |
| Hooks manifest | `hooks/hooks.json` | Points the engine at `hooks/index.ts` |
| Tool input type | `hooks/generate-input.d.ts` | Types the `generate` tool's input for the `tool.call` hook |
| TypeScript config | `tsconfig.json` | Type-checks `hooks/` and `tests/` against `.claude/types` |
| Automated tests | `tests/` | bats test suite for all scripts; `argv.test.ts` for the tool's input rules and its refusal of an existing output file |

## Development

### Versioning

This plugin uses calendar versioning in `YYYY.M.PATCH` format (e.g., `2026.7.1`). The version is tracked in both `.claude-plugin/plugin.json` and `skills/image-generation/SKILL.md`.

### Testing

```bash
# Run all automated tests (requires bats)
./tests/run_tests.sh

# Or run bats directly
bats tests/
```

The hooks module has its own checks. Run `/plugin-types` in a Claude Code session in this directory once, to write `.claude/types`, then:

```bash
tsc -p .                 # type-check hooks/ and tests/argv.test.ts
claude plugin test .     # run tests/argv.test.ts
claude plugin validate . # what the engine sees: the module's hooks and the calls it makes
```

See [TESTING.md](TESTING.md) for the full testing guide, including manual test procedures.

### Architecture

The plugin is organized into Claude Code extension points:

```
.claude-plugin/plugin.json    -- Plugin identity and metadata
commands/                      -- Slash command definitions
agents/                        -- Autonomous agent definitions
skills/                        -- Skill knowledge and references
scripts/                       -- Shell scripts for API calls
hooks/                         -- Function hooks module registering the generate tool
tests/                         -- Automated tests (bats, argv.test.ts)
```

The scripts (`gemini.sh`, `openai.sh`, `xai.sh`, `openrouter.sh`) are standalone bash programs that handle API communication, base64 encoding/decoding, and error reporting. They are invoked by the command, agent, and skill layers. All of them source `display.sh`, which decides the display mode from `IMAGE_DISPLAY`, writes each run for the browser gallery by default, and with `IMAGE_DISPLAY=pane` detects the terminal and draws the images with its protocol (see [Terminal Image Display](#terminal-image-display)).

### Terminal Image Display

This section describes `IMAGE_DISPLAY=pane`.

| Terminal | Protocol | Detection |
|----------|----------|-----------|
| iTerm2 | OSC 1337 | `TERM_PROGRAM`, `LC_TERMINAL` |
| Kitty | Kitty graphics | `TERM=xterm-kitty` |
| Ghostty | Kitty graphics | `TERM_PROGRAM=ghostty` |
| WezTerm | Kitty graphics | `TERM_PROGRAM=WezTerm` |
| Sixel terminals | Sixel (via img2sixel/chafa/magick) | Tool + terminal detection |

When running inside **tmux** (including Claude Code sessions), provider images stream into a shared pane taking 30% of the terminal's longer axis, targeting the originating pane (via `$TMUX_PANE`). Every provider generating at that moment renders into that one pane. Direct calls to `display_image` / `display_images` outside a provider run still open a pane of their own: a bottom pane (`-v` split) for a single image, a vertical side pane (`-h` split, 30% width) for several. Panes use `imgcat` (iTerm2), `kitten icat` (Kitty), or a Sixel tool depending on the outer terminal. Press **f** to reveal in Finder, **p** to open in Preview, or **Esc**/**Ctrl+D** to close.

For parallel generation, use `scripts/run-all.sh` — a single shell that joins the streaming pane, exports `DISPLAY_PANE_DIR`, forks all providers with `&`, waits, and releases the pane.

Providers find that pane through a registry entry under `$TMPDIR` keyed by tmux session and window, so a provider launched on its own joins whatever is already streaming instead of splitting a pane of its own. The entry is a directory, making `mkdir` the atomic create-once lock: the winner opens the pane and publishes it, and callers that lose the claim wait briefly for that publication. Each participant holds a token under `active/`, and whoever drops the last one retires the entry and writes `.done`, so the pane closes once — after the last provider sharing it has finished. Sequential runs each get a fresh pane; concurrency is what makes providers share one. The watcher renders per-provider colored banners (blue/gray/red/indigo) with model + timing, plus a bottom `waiting on` line naming the pending providers, clipped to the pane width. It animates until the first image renders; after that it is written once under each new block and never rewritten, since a repeated redraw erases the accumulated inline images in tmux control mode. A resize wipes those images too, so once a new pane width has held for about half a second the watcher clears the pane and replays every image and error block in the order they were drawn. Provider scripts emit status events (`querying` / `complete` / `error`) via `display_pane_status` when running under `DISPLAY_PANE_DIR`; otherwise they fall back to `display_image` for direct terminal rendering.

## Requirements

- `curl` -- HTTP requests to provider APIs
- `jq` -- JSON construction and parsing
- `base64` -- Image data encoding/decoding (included in macOS and most Linux distributions)
- `python3` 3.9 or later -- the browser gallery (without it, images show as with `IMAGE_DISPLAY=pane`)
- At least one API key: `GEMINI_API_KEY`, `OPENAI_API_KEY`, `XAI_API_KEY`, `GROK_API_KEY`, or `OPENROUTER_API_KEY`

**Optional (for Sixel image display):**
- `img2sixel` (from libsixel), `chafa`, or `magick` (ImageMagick 7) -- any one of these enables Sixel terminal display
- Install via: `brew install libsixel`, `brew install chafa`, or `brew install imagemagick`

## License

[MIT](LICENSE). The gallery's icons are others' work, credited in
[THIRD-PARTY-NOTICES](THIRD-PARTY-NOTICES).
