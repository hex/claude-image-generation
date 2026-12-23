#!/usr/bin/env bash
# ABOUTME: Opens the browser gallery on demand, starting its server when none runs, so that runs shown
# ABOUTME: elsewhere, such as on a Tack board, can be looked at, retried and resent there.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/display.sh"

if ! __gallery_python_usable; then
  echo "image gallery: it needs python3 3.9 or later, none found" >&2
  exit 1
fi
if ! __gallery_root_private; then
  echo "image gallery: IMAGE_GALLERY_DIR ${IMAGE_GALLERY_DIR} can be written by other users" >&2
  exit 1
fi

# Asking for the page overrides the setting that keeps image runs from opening it.
unset IMAGE_GALLERY_NO_OPEN
python3 -I "${SCRIPT_DIR}/gallery-server.py" ensure --root "$(gallery_root)"
echo "image gallery: it is running"
