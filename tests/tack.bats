#!/usr/bin/env bats
# ABOUTME: Image runs shown on a Tack board: which display a run gets, one board per session, one round of
# ABOUTME: labelled images per run. Tack, the provider APIs and pgrep are stubs that open no socket or window.

load test_helper

SCRIPTS="${PLUGIN_ROOT}/scripts"
DISPLAY_SH="${SCRIPTS}/display.sh"
# A 1x1 PNG, so what lands on a board is a real image.
PNG_B64="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
# 1,120 image tokens, which Gemini's pricing page puts at $0.0336, and 220,000,000 of xAI's ticks,
# 10,000,000,000 to the dollar.
GEMINI_IMAGE='{"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"image/png","data":"'"$PNG_B64"'"}}]}}],"usageMetadata":{"candidatesTokenCount":1120,"candidatesTokensDetails":[{"modality":"IMAGE","tokenCount":1120}]}}'
XAI_IMAGE='{"data":[{"b64_json":"'"$PNG_B64"'"}],"usage":{"cost_in_usd_ticks":220000000}}'

setup() {
  command -v plutil >/dev/null 2>&1 || skip "Tack is a Mac app"
  command -v python3 >/dev/null 2>&1 || skip "needs python3"
  disable_display
  isolate_tmpdir
  unset IMAGE_DISPLAY SKIP_DISPLAY DISPLAY_PANE_DIR SSH_CONNECTION SSH_TTY
  export IMAGE_GALLERY_DIR="${BATS_TEST_TMPDIR}/gallery"
  export CLAUDE_CODE_SESSION_ID=session-one
  mkdir -p "${BATS_TEST_TMPDIR}/harbour/assets"
  cd "${BATS_TEST_TMPDIR}/harbour"
  export XDG_CACHE_HOME="${BATS_TEST_TMPDIR}/cache"
  export GEMINI_API_KEY="$DUMMY_GEMINI_KEY" OPENAI_API_KEY="$DUMMY_OPENAI_KEY" XAI_API_KEY="$DUMMY_XAI_KEY"
  BOARD="$IMAGE_GALLERY_DIR/boards/session-one/harbour.tack"
  OUT="${BATS_TEST_TMPDIR}/out/picture"
  ERR="${BATS_TEST_TMPDIR}/stderr"
  STUBS="${BATS_TEST_TMPDIR}/stubs"
  BIN="$STUBS/bin"
  mkdir -p "$BIN"
  guard_python
  REAL_TACK=$(realpath "$(command -v tack)" 2>/dev/null) || REAL_TACK=""
  [[ "$REAL_TACK" == */Tack.app/Contents/Helpers/tack ]] || REAL_TACK=""
  install_tack com.hexul.tack
  echo 4242 > "$STUBS/tack.pid"
  printf '#!/bin/bash\ncat "%s"\n' "$STUBS/tack.pid" > "$BIN/pgrep"
  stub_providers
  printf '%s\n200\n' "$GEMINI_IMAGE" > "$STUBS/gemini.answer"
  printf '%s\n200\n' "$XAI_IMAGE" > "$STUBS/xai.answer"
  printf '%s\n401\n' '{"error":{"message":"Incorrect API key provided"}}' > "$STUBS/openai.answer"
  chmod +x "$BIN"/*
  export PATH="$BIN:$PATH"
}

teardown() {
  cleanup_tmpdir
}

# guard_python — a python3 first on PATH that notes each call in $STUBS/python.log and refuses the gallery
# server's own commands, so no test starts a server or opens a socket.
guard_python() {
  cat > "$BIN/python3" <<STUB
#!/bin/bash
printf '%s\n' "\$*" >> "$STUBS/python.log"
case " \$* " in *" ensure "*|*" serve "*|*" clients "*) echo "the gallery server was asked for" >&2; exit 1 ;; esac
exec "$(command -v python3)" "\$@"
STUB
  chmod +x "$BIN/python3"
}

# stub_providers — a curl first on PATH that answers each provider with $STUBS/<provider>.answer, once
# $STUBS/<provider>.hold is gone.
stub_providers() {
  cat > "$BIN/curl" <<STUB
#!/bin/bash
case "\$*" in
  *https://generativelanguage.googleapis.com/*) p=gemini ;;
  *https://api.openai.com/*) p=openai ;;
  *https://api.x.ai/*) p=xai ;;
  *) echo "unexpected request" >&2; exit 1 ;;
esac
for _ in {1..300}; do [ -e "$STUBS/\$p.hold" ] || break; sleep 0.1; done
cat "$STUBS/\$p.answer"
STUB
}

# install_tack <bundle id> — a Tack.app of this test's own, its tack command first on PATH through a link the
# way Tack installs it. The command notes each call in $STUBS/tack.log, its arguments joined by |, and
# answers as Tack does: one JSON document on stdout, or one JSON line on stderr and exit 1. Like a Tack
# from before boards had sheets, it takes no sheet option.
install_tack() {
  local contents="$STUBS/Tack.app/Contents"
  mkdir -p "$contents/Helpers"
  cat > "$contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>$1</string></dict></plist>
PLIST
  cat > "$contents/Helpers/tack" <<STUB
#!/bin/bash
{ printf '%s|' "\$@"; echo; } >> "$STUBS/tack.log"
refuse() { printf '{"error":"%s","message":"%s"}\n' "\$1" "\$2" >&2; exit 1; }
case " \$* " in *" --sheet"*|*" --new-sheet"*) refuse usage "unknown option" ;; esac
case "\$1" in
  new) mkdir "\$2" 2>/dev/null || refuse board-exists "\$2 already exists" ;;
  *) [ -d "\$2" ] || refuse board-not-found "there is no board at \$2" ;;
esac
[ "\$1" = add ] && [ -e "$STUBS/disk.full" ] && refuse write-failed "the disk is full"
printf '{\n  "board" : "%s"\n}\n' "\$2"
STUB
  chmod +x "$contents/Helpers/tack"
  ln -sf "$contents/Helpers/tack" "$BIN/tack"
}

# tack_calls <verb> — the calls of one verb the stub noted, one per line.
tack_calls() {
  grep "^$1|" "$STUBS/tack.log" || true
}

# generate <providers> — runs run-all.sh for them, its stdout in $output and its stderr in $ERR.
generate() {
  run bash -c 'exec bash "$@" 2>"$0"' "$ERR" "${SCRIPTS}/run-all.sh" --mode generate --prompt "a lighthouse at dusk" \
    --output-base "$OUT" --providers "$1"
}

# wait_until <command>... — runs the command every tenth of a second until it succeeds, for ten seconds at most.
wait_until() {
  local i
  for i in {1..100}; do
    "$@" && return 0
    sleep 0.1
  done
  echo "never came true: $*"
  return 1
}

# recorded <provider> <state> — succeeds once a run's status log holds that record.
recorded() {
  grep -qs "^$1"$'\t'"$2"$'\t' "$IMAGE_GALLERY_DIR"/runs/*/status
}

# assert_equal <actual> <expected>
assert_equal() {
  [[ "$1" == "$2" ]] || { echo "actual:   $1"; echo "expected: $2"; cat "$ERR"; return 1; }
}

# assert_mode <expected display> <expected stderr> [VAR=value...] — what display_mode decides with these variables set.
assert_mode() {
  local expected="$1" message="$2"
  shift 2
  run env "$@" bash -c 'set -euo pipefail; source "$1"; display_mode 2>"$2"' _ "$DISPLAY_SH" "$ERR"
  [[ "$status" -eq 0 && "$output" == "$expected" && "$(cat "$ERR")" == "$message" ]] || {
    echo "with $*: exit $status, '$output', stderr '$(cat "$ERR")'"
    echo "expected '$expected', stderr '$message'"
    return 1
  }
}

@test "display_mode: a run shows in Tack when its command is installed, and in the gallery when not" {
  local lacking="image display: Tack's own tack command is not installed; using the gallery instead"
  assert_mode tack "" CLAUDE_CODE_SESSION_ID=session-one
  assert_mode tack "" IMAGE_DISPLAY=auto
  assert_mode tack "" IMAGE_DISPLAY=tack
  assert_mode gallery "" IMAGE_DISPLAY=gallery
  assert_mode pane "" IMAGE_DISPLAY=pane
  assert_mode none "" IMAGE_DISPLAY=none
  assert_mode none "" SKIP_DISPLAY=1
  # A window on the Mac is no use to someone at the other end of SSH, unless they ask for it.
  assert_mode gallery "" SSH_CONNECTION="192.0.2.1 50000 192.0.2.2 22"
  assert_mode gallery "" SSH_TTY=/dev/ttys001
  assert_mode tack "" SSH_TTY=/dev/ttys001 IMAGE_DISPLAY=tack

  # A tack run keeps its run folder in the gallery's, which other users must not be able to write.
  mkdir -m 777 "${BATS_TEST_TMPDIR}/shared"
  chmod 777 "${BATS_TEST_TMPDIR}/shared"
  assert_mode pane "image display: IMAGE_GALLERY_DIR ${BATS_TEST_TMPDIR}/shared can be written by other users; using the terminal instead" \
    IMAGE_GALLERY_DIR="${BATS_TEST_TMPDIR}/shared"

  # Tack needs no python3; the gallery does.
  mkdir "$STUBS/nopython"
  printf '#!/bin/bash\nexit 1\n' > "$STUBS/nopython/python3"
  chmod +x "$STUBS/nopython/python3"
  assert_mode tack "" PATH="$STUBS/nopython:$PATH"

  # An app of another id is not Tack, whatever it is called.
  install_tack com.example.tack
  assert_mode gallery "" IMAGE_DISPLAY=auto
  assert_mode gallery "$lacking" IMAGE_DISPLAY=tack

  # ncurses ships a tack too, a terminfo checker.
  rm "$BIN/tack"
  printf '#!/bin/bash\necho terminfo\n' > "$BIN/tack"
  chmod +x "$BIN/tack"
  assert_mode gallery "" IMAGE_DISPLAY=auto
  assert_mode gallery "$lacking" IMAGE_DISPLAY=tack

  run env IMAGE_DISPLAY=bogus bash -c 'source "$1"; display_mode' _ "$DISPLAY_SH"
  [[ "$status" -eq 1 && "$output" == "IMAGE_DISPLAY must be auto, tack, gallery, pane or none, got 'bogus'" ]] || {
    echo "bogus: $status $output"; return 1; }
}

@test "a run's saved images go on its session's board side by side, labelled and priced, with no server and no retry offer" {
  # gemini, first in the run, answers last: the order on the board is the run's.
  touch "$STUBS/gemini.hold"
  ( sleep 2; rm "$STUBS/gemini.hold" ) 3>&- &
  local started=$SECONDS
  generate openai,gemini,xai
  assert_status 1
  # An offer would hold the run for its 45 seconds.
  [[ $((SECONDS - started)) -lt 30 ]] || { echo "run-all took $((SECONDS - started)) s"; return 1; }
  assert_equal "$(tack_calls new)" "new|$BOARD|"
  assert_equal "$(tack_calls add)" "add|$BOARD|-c|2|$OUT-gemini.png=1A Gemini ≈ \$0.0336|$OUT-xai.png=1B xAI \$0.022|"
  assert_equal "$(tack_calls open)" "open|$BOARD|"
  assert_equal "$(grep '^image display: ' "$ERR")" "image display: 1A Gemini ≈ \$0.0336, 1B xAI \$0.022 on the Tack board $BOARD"
  # The run's stdout is the providers' own: the path each one saved to.
  assert_equal "$(sort <<< "$output")" "$OUT-gemini.png"$'\n'"$OUT-xai.png"
  [[ -f "$(echo "$IMAGE_GALLERY_DIR"/runs/*/)/.done" ]] || { ls -laR "$IMAGE_GALLERY_DIR/runs"; return 1; }
  # A server leaves its files in the gallery's folder.
  assert_equal "$(ls -A "$IMAGE_GALLERY_DIR")" $'boards\nruns'
  assert_equal "$(grep -E ' (ensure|serve|clients) ' "$STUBS/python.log" || true)" ""
  assert_equal "$(find "$IMAGE_GALLERY_DIR/boards" -maxdepth 1 -type d ! -perm 700)" ""
}

@test "a session's runs share a board from any folder, opened once in each Tack and again when remade, and another session has its own" {
  local base="$OUT"
  for OUT in "$base-1" "$base-2"; do generate gemini; assert_status 0; done
  assert_equal "$(tack_calls new)" "new|$BOARD|"
  assert_equal "$(tack_calls add)" "add|$BOARD|-c|1|$base-1-gemini.png=1A Gemini ≈ \$0.0336|
add|$BOARD|-c|1|$base-2-gemini.png=2A Gemini ≈ \$0.0336|"
  assert_equal "$(tack_calls open)" "open|$BOARD|"

  echo 5353 > "$STUBS/tack.pid"
  OUT="$base-3"
  generate gemini
  assert_equal "$(tack_calls open)" "open|$BOARD|
open|$BOARD|"

  # Claude runs a script itself from whatever folder it is in.
  cd assets
  OUT="$base-4"
  generate gemini
  assert_equal "$(tack_calls add | tail -n 1)" "add|$BOARD|-c|1|$base-4-gemini.png=4A Gemini ≈ \$0.0336|"
  cd ..

  mv "$BOARD" "${BATS_TEST_TMPDIR}/kept.tack"
  OUT="$base-5"
  generate gemini
  assert_equal "$(tack_calls add | tail -n 1)" "add|$BOARD|-c|1|$base-5-gemini.png=5A Gemini ≈ \$0.0336|"
  assert_equal "$(tack_calls open | wc -l | tr -d ' ')" 3

  export CLAUDE_CODE_SESSION_ID=session-two
  local other="$IMAGE_GALLERY_DIR/boards/session-two/harbour.tack"
  OUT="$base-6"
  generate gemini
  assert_equal "$(tack_calls add | tail -n 1)" "add|$other|-c|1|$base-6-gemini.png=1A Gemini ≈ \$0.0336|"
  assert_equal "$(tack_calls open | tail -n 1)" "open|$other|"
}

@test "a run whose images Tack does not take keeps them and its exit status, saying why once" {
  touch "$STUBS/disk.full"
  generate gemini
  assert_status 0
  [[ -s "$OUT-gemini.png" ]]
  assert_equal "$output" "$OUT-gemini.png"
  assert_equal "$(grep -v -e '^Calling ' -e '^Image saved to: ' -e '^Format: ' "$ERR")" \
    "image display: the images are saved but not on the Tack board $BOARD: the disk is full"
}

@test "an image Tack cannot show stays off the board without the others, and a path with = names its own image" {
  local svg run_dir
  svg=$(printf '<svg xmlns="http://www.w3.org/2000/svg" width="8" height="8"/>' | base64)
  printf '{"data":[{"b64_json":"%s"}]}\n200\n' "$svg" > "$STUBS/xai.answer"
  # tack reads <file>=<label> up to the first = that ends the name of a file that exists.
  OUT="${BATS_TEST_TMPDIR}/out/pic=v2"
  mkdir -p "${BATS_TEST_TMPDIR}/out"
  echo other > "${BATS_TEST_TMPDIR}/out/pic"
  generate gemini,xai
  assert_status 0
  run_dir=$(echo "$IMAGE_GALLERY_DIR"/runs/*)
  assert_equal "$(tack_calls add)" "add|$BOARD|-c|1|$run_dir/gemini.image=1A Gemini ≈ \$0.0336|"
  cmp "$run_dir/gemini.image" "$OUT-gemini.png"
  assert_equal "$(grep '^image display: ' "$ERR")" "image display: Tack cannot show $OUT-xai.png (image/svg+xml), so it is not on the board
image display: 1A Gemini ≈ \$0.0336 on the Tack board $BOARD"
}

@test "a run that is terminated puts the image it saved by then on the board" {
  touch "$STUBS/xai.hold"
  bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a lighthouse at dusk" --output-base "$OUT" \
    --providers xai,gemini > "${BATS_TEST_TMPDIR}/stdout" 2> "$ERR" 3>&- &
  local run_all=$! code=0
  wait_until recorded gemini complete
  kill -TERM "$run_all"
  wait "$run_all" || code=$?
  # The provider still at work outlives run-all; it ends once it is answered.
  rm "$STUBS/xai.hold"
  wait_until recorded xai complete
  assert_equal "$code" 143
  assert_equal "$(tack_calls add)" "add|$BOARD|-c|1|$OUT-gemini.png=1A Gemini ≈ \$0.0336|"
  [[ -f "$(echo "$IMAGE_GALLERY_DIR"/runs/*/)/.done" ]] || { ls -laR "$IMAGE_GALLERY_DIR/runs"; return 1; }
}

@test "the real tack command makes each run one round of labelled images, on the board's first sheet once a person adds another" {
  [[ -n "$REAL_TACK" ]] || skip "Tack is not installed"
  # Every other verb would reach the running app.
  cat > "$STUBS/Tack.app/Contents/Helpers/tack" <<STUB
#!/bin/bash
case "\$1" in new|add|list) exec "$REAL_TACK" "\$@" ;; esac
STUB
  generate gemini,xai
  assert_status 0
  assert_equal "$(tack list "$BOARD" | jq -c '[.rounds[] | {columns, labels: [.panels[].label]}]')" \
    '[{"columns":2,"labels":["1A Gemini ≈ $0.0336","1B xAI $0.022"]}]'

  tack add "$BOARD" --new-sheet Notes "$OUT-gemini.png=Note" > /dev/null
  OUT="$OUT-again"
  generate gemini
  assert_status 0
  assert_equal "$(tack list "$BOARD" --sheet "Sheet 1" | jq -c '[.rounds[] | {columns, labels: [.panels[].label]}]')" \
    '[{"columns":2,"labels":["1A Gemini ≈ $0.0336","1B xAI $0.022"]},{"columns":1,"labels":["2A Gemini ≈ $0.0336"]}]'
}
