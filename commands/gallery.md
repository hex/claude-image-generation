---
description: Open the browser gallery of image runs, to look at them again or to retry or resend one
allowed-tools: Bash(bash */scripts/open-gallery.sh*)
---

Open the image gallery in the browser.

## Execution

Run the script:

```bash
bash ${CLAUDE_PLUGIN_ROOT}/scripts/open-gallery.sh
```

It starts the gallery's server when none is running and opens its page when no browser tab shows it.
Runs shown on a Tack board are there too, where a failed frame has Retry and a run has Edit prompt.

## Output

- When the script prints an address to open, give the user that address: it could not open a browser.
- When it fails, show its message.
- Otherwise say in one line that the gallery is open in the browser, in the tab that already shows it
  if there is one.

Write nothing else.
