# The browser gallery

The gallery is one local page that shows the image runs of every Claude Code session. Runs show here by default, except on a Mac with Tack's command and outside SSH, where they go on a [Tack board](REFERENCE.md#tack-boards) and the gallery keeps a record of them. The [README](../README.md) covers install and the first run, and the [reference](REFERENCE.md#image-display) covers the other ways to show images.

- [Starting the gallery](#starting-the-gallery), [opening it yourself](#open-the-gallery-yourself), [settings](#settings) and [security](#security)
- [Layout](#layout), [the wall](#the-wall), [the inspector](#the-inspector), [the filmstrip](#the-filmstrip), [the rail](#the-rail) and [the loupe](#the-loupe)
- [Edit prompt](#edit-prompt), [retry](#retry), [delete](#delete) and [drag out](#drag-an-image-out)
- [Frame cost](#frame-cost)

## Starting the gallery

The gallery needs `python3` 3.9 or later. Without it the run uses `pane` and says so on stderr.

On macOS, `/usr/bin/python3` counts only after you install the Command Line Tools (`xcode-select -p` names a path), because running it before that opens an install dialog.

The first run that shows here starts a small server, `scripts/gallery-server.py`, on 127.0.0.1 and opens the page in the default browser (`open -g` on macOS, so the browser does not take focus; `xdg-open` on Linux).

The browser gets a one-time address, `/launch/<code>`, which works once within a minute and sends it on to the page, so the page's token never shows up in a command line. The code does, for a moment. If another user on this machine reads it and uses it first, they get the page and your tab shows an error.

Later runs reuse that server, and open the page again only when no page is open, at most once every 10 seconds.

Over SSH, or where the run cannot open a browser, it prints the page's address on stderr instead: `image gallery: open http://127.0.0.1:<port>/<token>/ to watch the images`. The generate tool's result carries that line.

The address holds the token, so don't share it: anyone on this machine who has it can open the gallery and delete the image files it lists.

A server that cannot start costs one line on stderr; the images are still saved.

### Open the gallery yourself

`/claude-image-generation:gallery` opens the gallery without a run. It starts the server when none is running and opens the page when no tab shows it. Over SSH it prints the page's address instead. From a clone, `bash scripts/open-gallery.sh` does the same.

Use it to get to the runs on your [Tack boards](REFERENCE.md#tack-boards). A failed frame has **Retry** here and a run has **Edit prompt**, and the images they draw show here, not on the board.

The command opens the page even with `IMAGE_GALLERY_NO_OPEN=1`. It stops with an error when there is no `python3` 3.9 or later, or when other users can write to [the gallery folder](#the-gallery-folder).

## Settings

| Variable | Default | Purpose |
|----------|---------|---------|
| `IMAGE_DISPLAY` | `auto` | `auto`, `tack`, `gallery`, `pane` or `none` (see [Image display](REFERENCE.md#image-display)) |
| `IMAGE_GALLERY_DIR` | `$XDG_STATE_HOME/claude-image-generation/gallery`, else `~/.local/state/claude-image-generation/gallery` | The server's files (`server.sock`, `server.lock`, `token`, `last-port`, `server.log`), the output of each resend under `resend-logs/`, one folder per run under `runs/`, and the [Tack boards](REFERENCE.md#tack-boards) under `boards/`. See [The gallery folder](#the-gallery-folder) |
| `IMAGE_GALLERY_NO_OPEN` | unset | `1` keeps a run from opening the browser or printing the address |

### The gallery folder

If a file of yours in that folder has the name `server.sock`, the gallery leaves it alone. The run then saves its images without the gallery and prints a line asking you to move the file.

The run makes the default folder, and a folder you name that does not exist yet, readable by you only. A folder you name that already exists keeps its permissions. The run uses it only if you own it and its permission bits let no other user write to it. Otherwise images show as with `pane`, and stderr says so. For a symlink, the check looks at the folder it points to. The check does not read macOS ACLs.

The check also happens before the run writes to the folder, so another user who can write to the folder that holds yours, such as `/tmp`, can create or swap your folder or link after the check. Name a folder inside one that only you can write to, such as your home folder

## Layout

The page has the four parts of a reference board: a wall of every image, a filmstrip of runs along the wall's foot, and two panels that float over the wall, the rail of projects at its top left and the inspector at its top right. Each panel is as tall as what it holds, up to the window's height, past which it scrolls.

In a window 900 pixels wide or narrower the inspector docks along the window's foot, 40% of its height, with the filmstrip over it, and the rail still floats at the top left. At 720 pixels or narrower the filmstrip hides, and the rail becomes rows of project and provider chips over the wall.

### Collapse the panels

The button at the right of a panel's title row, or [ for the rail and ] for the inspector, collapses the panel to a pill in its corner. The page's tooltips and key list call the rail the sidebar.

The rail's pill shows the wall's mark, Gallery and the project in view; the inspector's shows a thumbnail of the selected image, when it has one, and Inspector. A click on a pill, or the panel's key again, opens the panel. A panel that collapses with the focus in it hands the focus to its pill, and a click on a pill puts the focus on the panel's collapse button.

The wall keeps clear of an open panel in its corner and takes the room of a collapsed one, and a pill at the top moves the wall's top line down below it. As the rows reflow to the new width, a page at its top stays at its top. Further down, the selected frame keeps its place on screen, or the first frame on screen does when the selected one is off screen. Either way, when the selected frame was in full view and the change would leave it off screen or under a pill, the filmstrip or the docked inspector, the page scrolls just far enough to show it again.

\ hides both panels and their pills, the docked inspector too, moves the focus from them to the wall, and a toast says so; \ again brings them back as they were, and so do [ and ], with that panel open. The keys work while the focus is in no text field, menu, slider, radio button or prompt editor and neither the loupe nor a dialog is open; holding one down acts once.

The docked inspector collapses to a pill at the window's bottom right, and the wall takes its room along the foot. At 720 pixels or narrower the rail's chips always show: [ does nothing there, and a rail collapsed in a wider window comes back collapsed when the window widens again.

The browser remembers the panels you collapsed across reloads; one that blocks site data starts with both open. What \ hides comes back on a reload.

### Move the inspector

In a window wider than 900 pixels, drag the inspector by its title bar to move it over the wall. It stays where you drop it, with at least 120 pixels of its width and the full height of its title bar inside the window, and the wall then takes the room it had at the top right. A double-click on the title bar puts it back at the top right and the wall makes room for it again.

When the window gets smaller the inspector stays inside it, and it goes back to where you dropped it once the window is large enough again. In a narrower window it docks along the foot and does not drag, and the place you dropped it comes back when the window widens. The browser remembers that place across reloads; one that blocks site data, or a saved place that is not two numbers, starts the inspector at the top right.

## The wall

The wall shows the frames of every run, newest run first, in rows that fill its width edge to edge. Two runs that start in the same second can show in either order, on the wall and in the filmstrip.

Each image keeps its own shape: a frame takes the shape of its image once the browser has loaded it, before that the aspect ratio its run asked for, else a square, from 1:4 to 4:1. The browser remembers the shapes of the newest 1,000 images it loaded, by the image's address without the page's token, so a reload lays the wall out at once. A failed or stopped frame, or one whose image the server cannot tell is there, is at least square, so its text has room.

A run shows only its own providers' frames, in the order Gemini, OpenAI, xAI, OpenRouter.

Select the `No frames` square to inspect a run that has no frames.

### Group by run or day

**Group** beside **Image size** starts on **Run**, with a spine beside each run’s first frame.

In Run mode, a slim spine stands at the left of each run's first frame. It shows the run's state as a mark that differs by shape as well as color (a ring while Working, a disc when Done, a diamond when Failed, a square when Stopped), the **Retry** offer with its time left while it lasts, when the run started and the first words of its prompt. A click on the spine selects the run's first frame. The spine stands out while its run holds the selection or the pointer is on one of the run's frames.

**Day** removes the spines and groups runs by their local start date, newest day first. Each day fills its own rows under Today, Yesterday or the date, including the year for earlier years. Frames show Working or Failed when their run has that state.

While a run's **Retry failed** offer lasts, a slim upright **Retry failed** button with its time left stands at the left of the run's first frame, where the spine stands in Run mode, and stays with that frame when the row wraps. A click or Tab and Enter press it without selecting the run first. A screen reader names it by the failed providers and the start of the run's prompt.

Switching keeps the selected frame in view, and the browser remembers the choice across reloads.

### What a frame shows

A frame says Waiting until its provider starts, then Generating and the median time of that provider and model's recent runs, while its caption counts the time. When earlier runs of that provider and model finished, a line along the frame's bottom edge fills over their usual time and stops short of the end. A retry shows as Retrying, with the request's number, as in `Attempt 3 of 4`, and a dashed line.

When the image arrives, the frame shows the image alone; pointing at it shows the caption over the image's foot: the provider, the seconds it took and the model. A frame without an image shows its caption at its top all the time.

The provider's name has its own mark before it, here and on its toggle under Providers, in the text's color. xAI's mark is the SpaceX symbol, since xAI is now SpaceX Super Intelligence. `THIRD-PARTY-NOTICES` says where each mark comes from.

A failed frame shows the HTTP status in red, with the API's error code when the error text has one (`Error` when the text has no status), then the message; the inspector shows the whole error text. A provider whose process died shows a hatched Stopped frame.

### Missing images

A frame whose image file is gone, moved or deleted outside the gallery, leaves the wall and the filmstrip, and a run left with no frame to show leaves with it. A finished run whose other frames all failed leaves too, and its failed frames and their **Retry** go with it. The server checks each image on every scan, so a file you delete or move by hand takes its frame off the page within a second, and one you put back shows again; the page asks for no image the server knows is gone.

An image that the server lists but the browser fails to load turns its frame into a tile at the image's own shape, which can be narrower than square, that says `moved or deleted`, with the caption at its foot.

A frame whose image the server cannot tell is there, because its path is relative or holds a null character or the server cannot look at it (a folder it cannot read, say), shows a tile at the frame's shape that says `can’t be shown`, with the provider and time at its top. Its **Delete image…** dialog lists the file as kept with the reason, such as `Permission denied`, or, for a symlink whose target the server cannot look at, lists the link, which the delete removes.

### Image size

**Image size** at the end of the top line sets the height of the wall's rows, from 96 pixels up to the width of the wall, where a square image is as wide as the wall, less the spine's room before a run's first frame; it starts at 272 pixels. Every row but the last grows taller to fill the wall's width, up to 1.6 times that height; the last row keeps it.

Holding Ctrl while you turn the scroll wheel over the wall, or pinching on the trackpad, does the same and keeps the frame under the pointer in place on screen; on macOS, holding Cmd works too. The page itself does not zoom. The - and = keys (or +) change the height one step of 16 pixels while the focus is not in a text field; the last step up stops at the width of the wall.

The browser remembers the height across reloads; one that blocks site data starts at 272 pixels. A height greater than the width of the wall draws rows as high as the wall is wide, and comes back when the window is wide enough again; the slider's right end, = and zooming in leave it as it is.

Rows lower than 200 pixels show less: a failed frame shows its status, not the message, a frame at work leaves out its usual time or attempt, and the caption leaves out the model.

### Select a frame

A click on a frame selects it, and the inspector shows it. The arrow keys move the selection. Left and Right go in the wall's order, Up and Down to the nearest frame across in the row above or below on screen, and Home and End to the first and the last frame. The wall is one stop for Tab, the selected frame. Double-click a frame, or press Enter or Space on the selected one, to open it in the loupe.

The selection stays on its frame as runs land and change; when its frame leaves the view, through the provider filter, a delete or its image file going away, the frame that takes its place in the wall's order takes the selection. A switch to another project selects its first frame, unless the selected frame belongs to that project. When the focus is on a frame that leaves, it moves to the frame that takes the selection, or to the wall around the frames when no frame shows. The arrow keys also move the selection while the focus is on the wall around the frames, where it goes after a delete or when you close a toast.

## The inspector

The inspector shows the selected frame large. A click on it opens the loupe, and it drags out like any image.

Under it are the frame's actions: **Open**, which opens the loupe, **Reveal in Finder** (**Show in folder** off macOS), which shows the file in Finder (its folder on Linux), **Full size**, which opens it in a new tab, **Retry** for a failed frame and **Delete image…**.

A failed frame's whole error text follows, selectable.

Then come the run's whole prompt with its line breaks, selectable, any problem the server had reading the run, **Copy prompt**, which copies the whole prompt to the clipboard and says in a toast that it did, or why it could not, and **Edit prompt**. The loupe shows the whole prompt too.

**Details** gives the provider, the model, the seconds the frame took (counting while it works, `Failed` for a failed frame), a finished frame's cost (see [Frame Cost](#frame-cost)), the image's size in pixels once it has loaded, the aspect ratio and size the run asked for, when the run started, the project (the last folder of its working directory; hover over it for the whole path) and the image file's name (hover over it for its path).

**Run** gives the run's state, one of Working, Done, Failed (it finished with no image, not even one deleted since, and at least one error) or Stopped (its process died before it finished), and for a run still working when it last changed, as in `Updated 10 s ago`. Under it comes **Delete run…**.

When the selection moves to another frame while the focus is on one of the inspector's buttons, as when the selected run leaves the page, the focus goes to the selected frame on the wall, so Enter or Space never presses another frame's **Retry** or **Delete**.

While the run's **Retry failed** offer lasts, it stands at the top of the inspector, above the preview.

A run with no frames shows its prompt, its details and the run's actions alone. In a window wider than 900 pixels, the inspector's foot lists the keys the page answers to.

## The filmstrip

The filmstrip along the foot of the wall holds a button per run, newest first: a small thumbnail per frame, cropped square, or a mark for a frame without an image (a dot while it works, a ring while it retries, a cross when it failed, hatching when it stopped, a dash when the page cannot show its image or the image fails to load), over the run's state, unless Done, and when it started.

A click scrolls the wall to the run and selects its first frame. J and K select the first frame of the next and the previous run, while the focus is in no text field, menu, slider, radio button or prompt editor and neither the loupe nor a dialog is open; in the filmstrip, Left and Right do the same and keep the focus there.

The filmstrip outlines the current run's button and makes it its one stop for Tab. When the focus is on the button of a run that leaves the view, it moves to the button of the run that now holds the selection, or to the wall around the frames when no run shows.

The filmstrip scrolls the current run's button into view when the current run changes, and once you scroll the filmstrip along, the button keeps its place as runs land. At the filmstrip's start, runs that land show there and can push the button out of view, and a filmstrip that shows again when the window widens past 720 pixels does not scroll to it. A mouse wheel over the filmstrip scrolls it sideways.

## The rail

The rail lists the projects, the one with the newest run first, with a dot on the ones generating now. Click one to see only its runs; a reload keeps the choice.

Under the projects, **Providers** has a toggle for each of Gemini, OpenAI, xAI and OpenRouter, all on at first. Turning one off hides its frames in every run, and hides a run left with no frame to show. It works together with the project you picked, and the counts in the rail count only the runs still shown, which leaves out runs whose images are all gone. The browser remembers the choice across reloads; one that blocks site data starts with every provider on. A provider outside the four has no toggle and always shows.

When nothing shows, the page says why. With every provider off, it says so. When no run of the projects in view would show even with every provider on, because their images are gone or deleted, it says the images are gone. When a provider turned off hides the rest, it says no run has a frame from the providers turned on.

The filter only hides; **Delete run…**, **Delete project…** and **Clear N gone runs…** act on whole runs, the hidden providers' frames and images included, and the **Delete project…** dialog says so in one sentence while a provider the project saved images from is off, as does the **Clear** dialog while a provider of the gone runs' frames is off. **Clear N gone runs…** counts a project's gone runs whatever the filter hides.

The switch at the bottom of the rail picks Auto (follow the system's light or dark mode), Light or Dark, and the browser remembers the choice.

## The loupe

In the loupe, Left and Right move across the providers of the run, Up and Down move between runs, R reveals the file, and Esc, Space or a click outside the image closes it and selects the frame it shows.

The loupe also closes by itself when its frame leaves the page: its image file goes away, another tab deletes the frame or its run, or the project in view changes, as with the browser's Back button. The selection then stays on the selected frame if that frame still shows, or moves as it does whenever the selected frame leaves the view, and the focus goes to the wall around the frames.

The scroll wheel or a pinch over the loupe's image zooms around the pointer, out to the fitted size (or the actual size, when that is smaller) and in to 8 times the actual size. 1 shows the actual size, one image pixel to one pixel of the screen, and 0 or F fits the image again. Zoomed in until the image is larger than the loupe, drag it to move it; the drag leaves the loupe open and takes no image out. Shift and an arrow key move it too, a tenth of the loupe at a time, the way scrolling does: Shift+Right shows more of its right side. The arrow keys alone still move to another image. An image that still fits the loupe drags out as a file, zoomed in or not. Each image opens fitted, and the zoom never animates.

G shows the image in grayscale and H flips it left to right, as do the loupe's **Grayscale** and **Flip horizontally** buttons. Both stay on as you move between images and turn off when the loupe closes.

⌘C (Ctrl+C off macOS), or the loupe's **Copy image** button, puts the image on the clipboard as a PNG, the file's own pixels; the page converts a JPEG, WebP or GIF to PNG first. Text you selected in the loupe's prompt copies as text instead. A toast says `Copied the image.`, or why it could not copy, such as `The browser did not allow copying the image.`

## Drag an image out

Drag an image, from the wall or the loupe, into another app, such as Finder, PureRef, Figma or Slack, to drop it there as a file named like `0.jpg`, not with the image's own file name. The drag carries the image only, never its address, which holds the page's token, and the page's links, such as **Full size** and the projects in the rail, do not drag at all.

The drag works this way in Chromium browsers, such as Chrome and Arc; nobody has checked Safari or Firefox yet. The inspector's preview drags out through the same rule, though nobody has checked that drag yet.

## Toasts

The page reports what happens in toasts at the bottom right of the wall, clear of the filmstrip and of the inspector open in its corner, and over the loupe and the delete dialog too. A toast about one run or frame names it first: the provider, for a frame, then the start of the run's prompt.

A toast that reports success fades: `Copied the prompt.` and `Copied the image.` after 4 seconds, `The resend started and will appear in the gallery.` after 10. An error stays until you close it with its × button or the action it reports on runs again. **Reveal in Finder** and a frame's **Retry** report in one toast, each taking back the toast the other left, and **Copy prompt** and **Copy image** report in one, so a later copy's result replaces an earlier copy's error. The resend editor's error also goes when the editor closes or its run leaves the page.

When the page loses the server, a toast says `Reconnecting…`, or `Turned away: open the address the image tool printed` when the server refuses the page, until the page is back; it then says `Live` and fades after 3 seconds. The first connection shows no toast.

A new toast from the same source takes the place of the one before. At most four toasts show at once, the oldest going first, besides the connection's toast, the version's and a resend editor's error, which newer toasts never push out. A screen reader reads errors at once and other toasts politely.

## Edit prompt

The inspector offers **Edit prompt** under the prompt for runs started by a provider script on its own or by `run-all.sh`, even when every provider failed. The generate tool uses `run-all.sh`, and so does `/claude-image-generation:generate-image` for more than one provider. For one provider without the tool, the command runs that provider's script. **Edit prompt** opens the prompt in an editor in the prompt's place that grows with the prompt up to 16 lines, then scrolls, and opens at the prompt's start, with an **Aspect ratio** and a **Size** menu set to the run's own, and one button per provider with the run's own providers turned on.

**Resend** (or ⌘↩, Ctrl+↩ off macOS) has the server start `run-all.sh` again in the run's working folder, with the edited prompt, the aspect ratio and size you chose as `--aspect-ratio` and `--size`, and the providers you turned on. The run's mode, input images and per-provider extra arguments stay as they were, except the flags that set the shape: a ratio or size you choose replaces the extras' `--aspect-ratio`, or their `--image-size`, `--resolution` and `--size-tier`, for every provider, and either one replaces openai's `--size`. A run that gave no `--aspect-ratio` or `--size` of its own, such as one from version 2026.11.2 or older, whose generate tool passed `aspectRatio` to gemini and xai as extra arguments, shows the ratio and size its extras ask for when they agree, and **Provider default** otherwise. Choosing **Provider default** for a menu that showed a value drops that value's flags from the extras too; a menu that showed **Provider default** leaves them as they were.

The images go in the folder of the run's own output base, where its images went, as `image-<YYYYMMDD-HHMMSS>-<provider>.png`, readable by you only (mode 600), and the new run shows on the page as a run of the same project.

The editor stays open while you select another run, and comes back with what you typed when you select a frame of its run again. When its run leaves the page, deleted from another tab, say, the editor goes with it, and the keys you type next leave the selection and the image size alone until you move the focus.

The results of a resent run never reach Claude.

The server never overwrites a file: when one of those paths already exists, as a file or a symlink (a dangling one too), it starts nothing, and an error toast names the path. It also refuses a blank prompt, one over 100,000 bytes or with a null character, an aspect ratio other than `W:H` with sides above zero or a size other than `1K`, `2K` or `4K` (the generate tool's rules), no provider, an unknown provider or one named twice, and a run whose working folder, image folder or input image no longer exists, naming it. The editor stays open, with the reason in an error toast.

Older runs without recorded arguments have neither **Edit prompt** nor **Retry**.

A provider with no API key in the server's environment fails with its usual error frame.

The resent `run-all.sh` writes its output to a file in `resend-logs/` in the gallery folder, which keeps the newest 50. If it exits before it starts a run, the error toast shows its exit status and last lines of output, with API keys replaced by their variable names. If it has not started its run within 15 seconds, the editor closes and a toast says the resend started, and its run shows on the page once it begins. The server finds that run by a launch id it passes in `IMAGE_GALLERY_LAUNCH_ID`, which the run records in its `meta.json`.

## Retry

### While the run waits

When a `run-all.sh` run has a failed provider and a page is open, the run waits up to `DISPLAY_PANE_RETRY_WAIT` seconds (45) for the run's **Retry failed** button, which re-runs only the failed providers. The button, in the inspector, counts down the time left, and so does the run's spine, or in Day mode the run's own button at the left of its first frame. With no page open it makes no offer and returns at once. A run on a Tack board makes no offer either, even with a page open.

### A failed frame

Once a run with recorded arguments ends, **Retry** runs the failed provider again in the same run with its original prompt, mode, inputs, shape and extra arguments. It saves `<output base>-<provider>.png` with mode 600. A standalone script uses its entire output path as the base, so retrying `hero.png` with Gemini saves `hero.png-gemini.png`.

The frame shows Generating, then the image or the new error, and the run says Working until it ends; a failed retry makes no **Retry failed** offer, since the frame's own button is the way back. The results of a retry never reach Claude.

The server never overwrites a file: when that path already exists, as a file or a symlink (a dangling one too), it starts nothing and an error toast names the path.

The button shows only when the run has ended with no frame still at work, so a run whose process died while a provider was generating has none, and only when the frame's last record is an error. While a retry is starting, the server refuses a second click and a delete of the run, so you pay the provider once. When the server cannot hold the run for the retry, the retry stops before it calls the provider and an error toast says why.

**Delete run** then deletes the retried image like any other the run saved, since the run's records name it.

The server starts `run-all.sh` for a retry as it does for a resend, with the same environment and its output in `resend-logs/`. If it exits before the retry starts, the error toast shows its exit status and last lines of output. If the retry has not started within 15 seconds, the frame shows it once it begins.

## Delete

### Runs and projects

The inspector has **Delete run…** for a finished run. A project's row in the rail shows a trash button when you hover over it or tab to it, and with a project selected the top line has **Delete project…**.

Each delete button first opens a dialog that says how many image files it deletes from disk, counting only those still on disk, lists each by its path, lists each file that is already gone apart as already gone, lists each file that stays with the reason (a file the server cannot look at stays, naming the error, and never counts as gone), and says this can't be undone. When none of the files is on disk any more, the dialog says the delete only removes the gallery entry. Cancel has the focus; **Delete** removes the runs from the gallery and deletes those files.

A run still generating, or one with its retry offer open, has no **Delete run…**, and a project's delete leaves those runs where they are and says how many it leaves.

### Which files a delete removes

The server deletes only the files that the run's own records name as its images, and only if each path is absolute and its file name ends in `-<provider>` and `.png`, `.jpg`, `.jpeg`, `.webp` or `.gif`, as in `hero-gemini.png`. A file that breaks that rule stays on disk while its run leaves the gallery, and so does a path that is relative or holds a null character. The dialog lists each one as kept with the reason before you confirm. A single provider script called with `--output ./generated.png` records such a file.

For a symlink it removes the link, not the file the link points to.

A [Tack board](REFERENCE.md#tack-boards) holds its own copies, so an image you delete here stays on the board.

The page sends only the files still on disk, so a file that comes back after the dialog opened stays; the server answers a listed file that is already gone as missing, not as a failure, and deletes the run all the same.

A file that another run in the gallery also names stays, and the dialog marks it as kept: once you delete a file by hand, a newer run can save to the same path, and deleting the older run then leaves the newer image alone. The server compares the files the paths lead to, not the paths' text, so a run that names the file through a symlinked folder, a symlink to it or a doubled slash counts too. When one delete takes every run that names a file, the file goes too. A file that another run used as an input image, as an edit of it does, stays as well, and the dialog marks it as kept by that run.

If any run folder under `runs/` has a status log or `meta.json` that does not parse, the server cannot tell which files that run needs. It then deletes nothing, and the dialog says **Could not delete** and names the run. Remove that run's folder to delete again.

The page sends the paths its dialog listed for each run, and the server deletes only those that the run's records still name. A file that something made worth keeping after the dialog opened, such as a run that names it since, stays, and the dialog then lists each file it kept and why. If the run is still generating, the server deletes nothing of that run, and the dialog names the run and the reason.

### One image

With an image frame of a finished run selected, the inspector has **Delete image…** too. It deletes that one frame by the same rules: the same dialog asks first and lists the image file, or the file that stays and why, and **Delete** deletes the file and leaves the run's other frames as they are.

The frame then leaves the wall and the filmstrip, and so does a run left with no frame to show, or with only failed frames, which go with their **Retry**.

The server writes a `deleted` record for the frame into the run's status log, so the frame stays deleted after the server restarts and the run no longer names that file: a later **Delete run** leaves it alone, and another run may save to the path.

A frame of a run still generating has no **Delete image…**, and while any run folder does not parse, a frame's delete deletes nothing, as a run's does. A frame whose image is gone leaves the wall, so it has no **Delete image…**; it stays in its run's record until **Delete run…** (while another frame of the run still shows), **Delete project…** or **Clear N gone runs…** removes the run.

### Gone runs

When runs whose images are all gone are among the project's runs, the top line has **Clear N gone runs…**, whatever the provider filter hides. Those runs leave the wall, the filmstrip and the counts, but the gallery keeps their records until you clear them, so a run whose image you put back shows again. It follows the rail: with All projects it counts every such run, with a project only that project's.

A run counts once it has ended, nothing holds it, at least one of its frames saved an image, and each frame's image is gone, you deleted the frame, or the frame failed. An image the server cannot tell is gone, such as one saved with a relative `--output` or in a folder it cannot read, keeps its run off the count while its frame shows it. Once you delete that frame it counts as any deleted frame does, though its file stays on disk. An image on a drive that is not mounted, or one iCloud has removed from the Mac to save space, counts as gone: the server cannot tell it from a deleted one. A run whose frames all failed never saved an image, so it stays Failed with its **Retry**.

The button opens the delete dialog, which lists the runs by prompt and says it deletes no image file; Cancel has the focus. **Clear** removes those runs from the gallery: the page sends the delete with no file listed for any of them, so the server deletes no image file, even one that came back since. A run that started generating again since the dialog opened stays, and the dialog names it.

## Frame cost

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

## The server

The server stops after 30 minutes with no image run going, no resend it started still running and no page open.

The server keeps the newest 200 runs. Removing older runs never removes their image files; only the delete buttons do that. A run folder it cannot read stays off the page, and `server.log` gets one line naming the folder and the reason.

After a plugin update, the next run that shows here replaces a server of an older version, and so does `/claude-image-generation:gallery`. A run never replaces a server of its own version or a newer one; it uses that server, as a session that has not restarted since an update does. Versions compare part by part as numbers (`YYYY.M.PATCH`, so 2026.11.10 is newer than 2026.11.2), and a version not of that form counts as older.

An open page reconnects to the new server on the same port, so the run opens no second tab. When that server's version differs from the one that served the page, the page reloads itself to get the server's own script, once per version; a page still out of step after that reload says so in a toast that asks you to reload it and stays until you do.

## Security

The server binds 127.0.0.1 only. It answers only requests whose Host header is `127.0.0.1:<port>` and whose path starts with its token, as in `/<token>/events`. It sets no cookie, so other servers on 127.0.0.1 never get the token. Buttons must post with the page's own Origin. The page renders run data as text under a `default-src 'self'` Content-Security-Policy.

The token stays the same across restarts, so an open page reconnects after one.

Runs reach the server through `server.sock`, a socket in the gallery folder, so they never send the token to its port. An open tab does. It keeps reconnecting to the same port with the token in its address. If the server stops and another program on this machine takes that port before the tab reconnects, that program receives the token.

Anyone who has the page's address can also delete every image file the gallery lists, as the delete buttons do: the Origin check stops other web pages, not a program that sends the token itself. A leaked token puts those files at risk, not only the view of them.

A leaked token also spends money: anyone who has the address can resend a prompt as often as they like, to any provider whose API key the server holds. The server holds the keys in the environment of the run or command that started it, and resends use those keys. A key you add or rotate later reaches resends only after the server restarts, which happens once it stops on its own or you end its process.
