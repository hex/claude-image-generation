#!/usr/bin/env bats
# ABOUTME: Image runs against the real gallery server, started under the test's temp directory:
# ABOUTME: what its page reads from /events and /img, its request guards, liveness, reuse, retry and delete.

load test_helper

SCRIPTS="${PLUGIN_ROOT}/scripts"
DISPLAY_SH="${SCRIPTS}/display.sh"
GALLERY_PY="${SCRIPTS}/gallery-server.py"
# A 1x1 PNG, so the image the page is served is a real one its type can be read from.
PNG_B64="iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="
GEMINI_IMAGE="{\"candidates\":[{\"content\":{\"parts\":[{\"inlineData\":{\"mimeType\":\"image/png\",\"data\":\"${PNG_B64}\"}}]}}]}"
GEMINI_REFUSAL='{"candidates":[{"content":{"parts":[{"text":"no picture today"}]}}]}'

setup() {
  command -v python3 >/dev/null 2>&1 || skip "needs python3"
  disable_display
  isolate_tmpdir
  export IMAGE_DISPLAY=gallery
  export IMAGE_GALLERY_DIR="${BATS_TEST_TMPDIR}/gallery"
  export IMAGE_GALLERY_NO_OPEN=1
  export XDG_CACHE_HOME="${BATS_TEST_TMPDIR}/cache"
  export GEMINI_API_KEY="$DUMMY_GEMINI_KEY"
  MOCK_DIR="${BATS_TEST_TMPDIR}/mock"
  mkdir -p "$MOCK_DIR" "${BATS_TEST_TMPDIR}/out"
  OUT_BASE="${BATS_TEST_TMPDIR}/out/picture"
}

teardown() {
  [[ -n "${EVENTS_PID:-}" ]] && kill "$EVENTS_PID" 2>/dev/null
  [[ -n "${HOLDER_PID:-}" ]] && kill "$HOLDER_PID" 2>/dev/null
  [[ -n "${LISTENER_PID:-}" ]] && kill "$LISTENER_PID" 2>/dev/null
  [[ -n "${LOCKED_DIR:-}" ]] && chmod 700 "$LOCKED_DIR"
  stop_gallery
  cleanup_tmpdir
}

# stop_gallery — ends the running server and waits for it to go.
stop_gallery() {
  local pid i
  pid=$(server_field pid) || return 0
  [[ "$pid" =~ ^[0-9]+$ ]] || return 0
  kill "$pid" 2>/dev/null || return 0
  for i in $(seq 1 30); do
    kill -0 "$pid" 2>/dev/null || return 0
    sleep 0.1
  done
}

# servers_on <root> — the pids of the servers running on <root>, one per line. pgrep matches in the
# C locale: in UTF-8 it fails with "illegal byte sequence" whenever any process on the machine has
# arguments that are not valid UTF-8, and a failure must not read as "no server". It prints the
# failure instead, which no pid list or empty check accepts.
servers_on() {
  local status=0
  LC_ALL=C pgrep -f "gallery-server.py serve --root $1" || status=$?
  [[ $status -le 1 ]] || echo "pgrep failed with exit $status"
}

# server_field <name> — a field of the health the running server answers on its control socket,
# asked from inside the gallery folder the way the client commands ask; fails with no server.
server_field() {
  (cd "$IMAGE_GALLERY_DIR" 2>/dev/null && python3 -I -c '
import json, socket, sys
with socket.socket(socket.AF_UNIX) as sock:
    sock.settimeout(5)
    sock.connect("server.sock")
    sock.sendall(b"health\n")
    print(json.loads(sock.makefile().readline())[sys.argv[1]])' "$1" 2>/dev/null)
}

# gallery_curl [curl args...] <path> — curl at the running server, the path under the page's token.
gallery_curl() {
  local path="${*: -1}"
  curl -s --max-time 5 "${@:1:$#-1}" "http://127.0.0.1:$(server_field port)/$(server_field token)${path}"
}

origin() { printf 'Origin: http://127.0.0.1:%s' "$(server_field port)"; }

# snapshot — the first runs snapshot /events sends a page that connects now.
snapshot() {
  gallery_curl -N --max-time 1 /events | sed -n 's/^data: //p' | head -1 || true
}

# wait_for_snapshot <jq filter> — waits up to ten seconds for a snapshot the filter holds for,
# leaving it in SNAPSHOT.
wait_for_snapshot() {
  local i snap=""
  for i in $(seq 1 10); do
    snap=$(snapshot)
    if [[ -n "$snap" ]] && jq -e "$1" >/dev/null <<< "$snap"; then
      SNAPSHOT="$snap"
      return 0
    fi
    # No server to answer yet returns at once; wait out the second a snapshot would have taken.
    [[ -n "$snap" ]] || sleep 1
  done
  echo "no snapshot matched $1; the last one was: $snap"
  return 1
}

# answer_provider_with <body>... — puts a curl first on PATH that sends each https request to
# tests/one_request_server.py instead, answering the nth request with the nth body (the last
# body answers every later one). Each request it served is counted in $MOCK_DIR/calls.
answer_provider_with() {
  local real_curl n=0 body
  real_curl=$(command -v curl)
  for body in "$@"; do
    n=$((n + 1))
    printf '%s' "$body" > "$MOCK_DIR/answer.$n"
  done
  cat > "$MOCK_DIR/curl" <<STUB
#!/bin/bash
d="$MOCK_DIR"
case "\$*" in *https://*) ;; *) exec "$real_curl" "\$@" ;; esac
n=\$(cat "\$d/calls" 2>/dev/null || echo 0); n=\$((n + 1)); echo "\$n" > "\$d/calls"
answer="\$d/answer.\$n"; [ -f "\$answer" ] || answer="\$d/answer.$n"
rm -f "\$d/port"
python3 -I "${PLUGIN_ROOT}/tests/one_request_server.py" "\$d/port" "\$d/request.raw" "\$answer" &
server_pid=\$!
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
  [ -s "\$d/port" ] && break
  sleep 0.1
done
port=\$(cat "\$d/port")
args=()
for a in "\$@"; do
  case "\$a" in https://*) a="http://127.0.0.1:\$port/\${a#https://*/}" ;; esac
  args+=("\$a")
done
"$real_curl" --max-time 5 "\${args[@]}"
curl_status=\$?
wait "\$server_pid"
exit \$curl_status
STUB
  chmod +x "$MOCK_DIR/curl"
  export PATH="$MOCK_DIR:$PATH"
}

# connect_page — holds /events open in the background the way an open page does, its curl's pid
# in EVENTS_PID, and waits until the server counts it.
connect_page() {
  local i
  curl -s -N --max-time 60 "http://127.0.0.1:$(server_field port)/$(server_field token)/events" > /dev/null &
  EVENTS_PID=$!
  for i in $(seq 1 50); do
    [[ "$(server_field clients)" == 1 ]] && return 0
    sleep 0.1
  done
  echo "the server never counted the page"
  return 1
}

start_gallery() {
  python3 -I "$GALLERY_PY" ensure --root "$IMAGE_GALLERY_DIR"
}

run_all_gemini() {
  run bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a lighthouse at dusk" \
    --output-base "$OUT_BASE" --providers gemini
}

@test "a run's image reaches the page through /events, and /img serves its bytes as image/png" {
  # A carriage return in the output path is kept as it is in the status log and read back whole.
  OUT_BASE="${BATS_TEST_TMPDIR}/out/pic"$'\r'"ture"
  answer_provider_with "$GEMINI_IMAGE"
  run_all_gemini
  assert_status 0
  wait_for_snapshot '.runs[0].status == "done"'
  local run
  run=$(jq -c '.runs[0]' <<< "$SNAPSHOT")
  [[ "$(jq -r '[.prompt, .status, (.providers | length)] | @tsv' <<< "$run")" == $'a lighthouse at dusk\tdone\t1' ]] || {
    echo "run: $run"; return 1; }
  [[ "$(jq -r '.providers[0] | [.name, .state, .model, .image.n] | @tsv' <<< "$run")" == \
    "gemini	complete	gemini-nano-banana-3	0" ]] || { echo "run: $run"; return 1; }
  [[ "$(jq -r '.providers[0].image.path' <<< "$run")" == "${OUT_BASE}-gemini.png" ]] || { echo "run: $run"; return 1; }
  [[ "$(jq -r .cwd <<< "$run")" == "$PWD" ]] || { echo "run: $run"; return 1; }
  local id type
  id=$(jq -r .id <<< "$run")
  type=$(gallery_curl -o "$MOCK_DIR/served.png" -w '%{http_code} %{content_type}' "/img/${id}/gemini/0")
  [[ "$type" == "200 image/png" ]] || { echo "served: $type"; return 1; }
  cmp "$MOCK_DIR/served.png" "${OUT_BASE}-gemini.png"
}

@test "with the gallery, a provider's stderr stays on run-all's own output" {
  answer_provider_with "$GEMINI_IMAGE"
  run_all_gemini
  assert_status 0
  assert_output_contains "Calling Gemini API (model: gemini-nano-banana-3, mode: generate)..."
  assert_output_contains "Image saved to: ${OUT_BASE}-gemini.png"
  [[ ! -e "$(ls -d "$IMAGE_GALLERY_DIR"/runs/*)/logs" ]]
}

@test "the server answers 403 to a wrong Host, a missing or wrong token, a token in a cookie and a POST from another Origin, reading no POST body" {
  start_gallery
  local port url
  port=$(server_field port)
  url="http://127.0.0.1:${port}"
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -H "Host: localhost:${port}" /app.js)" == 403 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -H "Host: 127.0.0.1" /app.js)" == 403 ]]
  [[ "$(curl -s -o /dev/null -w '%{http_code}' "${url}/app.js")" == 403 ]]
  [[ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 2 "${url}/events")" == 403 ]]
  [[ "$(curl -s -o /dev/null -w '%{http_code}' "${url}/wrong/app.js")" == 403 ]]
  [[ "$(curl -s -o /dev/null -w '%{http_code}' -H "Cookie: gallery_token=$(server_field token)" "${url}/app.js")" == 403 ]]
  local retry=/retry/20990101T000000Z-0000000000
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -X POST -H "Origin: http://localhost:${port}" "$retry")" == 403 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -X POST "$retry")" == 403 ]]
  # A POST that declares a body it never sends is answered at once, without reading it.
  [[ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 -X POST -H 'Content-Length: 100' "${url}/wrong${retry}")" == 403 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' --max-time 3 -X POST -H "$(origin)" -H 'Content-Length: 100' "$retry")" == 413 ]]
  [[ "$(printf 'body' | gallery_curl -o /dev/null -w '%{http_code}' --max-time 3 -X POST -H "$(origin)" -H 'Transfer-Encoding: chunked' --data-binary @- "$retry")" == 413 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -X POST -H "$(origin)" "$retry")" == 404 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' /app.js)" == 200 ]]
}

@test "the page and its files are served under the token's path, and the server sets no cookie" {
  start_gallery
  local base headers
  base="http://127.0.0.1:$(server_field port)/$(server_field token)"
  headers=$(curl -s -D - -o /dev/null -w '%{http_code} %{content_type}' "${base}/" | tr -d '\r')
  [[ "$headers" == *$'\n\n200 text/html; charset=utf-8' && "$headers" != *Set-Cookie* ]] || { echo "$headers"; return 1; }
  [[ "$headers" == *$'\nContent-Security-Policy: default-src \'self\'; frame-ancestors \'none\'; base-uri \'none\'; form-action \'none\'\n'* ]] || {
    echo "$headers"; return 1; }
  [[ "$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "${base}/app.js")" == "200 text/javascript; charset=utf-8" ]]
  [[ "$(curl -s -o /dev/null -w '%{http_code} %{content_type}' "${base}/app.css")" == "200 text/css; charset=utf-8" ]]
}

@test "an image, reveal or retry of a run or provider the gallery does not have is a 404" {
  answer_provider_with "$GEMINI_IMAGE"
  run_all_gemini
  assert_status 0
  wait_for_snapshot '.runs | length == 1'
  local id
  id=$(jq -r '.runs[0].id' <<< "$SNAPSHOT")
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' /img/20990101T000000Z-0000000000/gemini/0)" == 404 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' "/img/${id}/openai/0")" == 404 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' "/img/${id}/gemini/1")" == 404 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' "/img/${id}/..%2F..%2Ftoken/0")" == 404 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -X POST -H "$(origin)" "/reveal/${id}/openai/0")" == 404 ]]
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -X POST -H "$(origin)" /retry/20990101T000000Z-0000000000)" == 404 ]]
  [[ "$(gallery_curl -w ' %{http_code}' -X POST -H "$(origin)" "/retry/${id}")" == \
    "{\"error\": \"run ${id} has no retry offer open\"} 409" ]]
  rm "${OUT_BASE}-gemini.png"
  [[ "$(gallery_curl -w ' %{http_code}' "/img/${id}/gemini/0")" == \
    "{\"error\": \"file moved or deleted\", \"path\": \"${OUT_BASE}-gemini.png\"} 404" ]]
}

@test "a run whose process was killed shows as interrupted, its provider too" {
  bash -c 'source "$1"; display_pane_begin gemini gemini-3-pro-image "a fox in snow"; exec sleep 30' \
    _ "$DISPLAY_SH" &
  local pid=$!
  wait_for_snapshot '.runs[0].providers[0].state == "querying"'
  [[ "$(jq -r '.runs[0] | [.prompt, .providers[0].name, .providers[0].state] | @tsv' <<< "$SNAPSHOT")" == \
    $'a fox in snow\tgemini\tquerying' ]] || { echo "$SNAPSHOT"; return 1; }
  kill -9 "$pid"
  wait "$pid" 2>/dev/null || true
  wait_for_snapshot '.runs[0].status == "interrupted"'
  [[ "$(jq -r '.runs[0].providers[0].state' <<< "$SNAPSHOT")" == interrupted ]] || { echo "$SNAPSHOT"; return 1; }
}

@test "runs started together share one server and open one page" {
  # Each start finds no page connected and asks for one; a browser slow to open still opens once.
  # The gallery folder is too deep for its control socket's path to fit a socket address.
  export IMAGE_GALLERY_DIR="${BATS_TEST_TMPDIR}/a-gallery-folder-whose-control-socket-path-is-longer-than-a-socket-address-holds"
  [[ ${#IMAGE_GALLERY_DIR} -gt 104 ]]
  stub_browser
  printf 'sleep 1\n' | tee -a "$MOCK_DIR/browser/open" >> "$MOCK_DIR/browser/xdg-open"
  local first second status=0 pid i root
  start_gallery &
  first=$!
  start_gallery &
  second=$!
  wait "$first" || status=$?
  [[ $status -eq 0 ]] || { echo "the first start exited $status"; return 1; }
  wait "$second" || status=$?
  [[ $status -eq 0 ]] || { echo "the second start exited $status"; return 1; }
  pid=$(server_field pid)
  # The server is started with the root resolved, /var becoming /private/var on macOS.
  root=$(cd "$IMAGE_GALLERY_DIR" && pwd -P)
  start_gallery
  [[ "$(server_field pid)" == "$pid" && "$(python3 -I "$GALLERY_PY" clients --root "$IMAGE_GALLERY_DIR")" == 0 ]]
  [[ "$(wc -l < "$MOCK_DIR/opened" | tr -d ' ')" == 1 ]] || { cat "$MOCK_DIR/opened"; return 1; }
  # The racer that lost the lock gives up within its five-second wait.
  for i in $(seq 1 70); do
    [[ "$(servers_on "$root" | tr '\n' ' ')" == "$pid " ]] && return 0
    sleep 0.1
  done
  echo "servers for this root: $(servers_on "$root" | tr '\n' ' '), expected $pid"
  return 1
}

@test "a server of another version is replaced by one of this plugin's version, which a run that found the old one too keeps" {
  # The old server exits the moment it is told to stop, so only an answer sent before that reaches the run.
  python3 -I "${PLUGIN_ROOT}/tests/gallery_race.py" "$GALLERY_PY" serve-stopping-at-once "$IMAGE_GALLERY_DIR"
  local i old version replacement root
  for i in $(seq 1 50); do
    [[ "$(server_field version)" == 0.0.0-other ]] && break
    sleep 0.1
  done
  [[ "$(server_field version)" == 0.0.0-other ]]
  old=$(server_field pid)
  # The second run read the old server's health before the first replaced it, and asks to stop it after.
  replacement=$(python3 -I "${PLUGIN_ROOT}/tests/gallery_race.py" "$GALLERY_PY" ensure-after-another "$IMAGE_GALLERY_DIR")
  # A server asked to stop exits within one scan, a quarter second.
  sleep 1
  version=$(jq -r .version "${PLUGIN_ROOT}/.claude-plugin/plugin.json")
  [[ "$(server_field pid)" == "$replacement" && "$(server_field version)" == "$version" ]] || {
    echo "serving: $(server_field pid) $(server_field version), expected $replacement $version"; return 1; }
  [[ "$replacement" != "$old" ]]
  ! kill -0 "$old" 2>/dev/null
  root=$(cd "$IMAGE_GALLERY_DIR" && pwd -P)
  [[ "$(servers_on "$root" | tr '\n' ' ')" == "$replacement " ]]
}

# stub_browser — puts an open and an xdg-open first on PATH that record each call in
# $MOCK_DIR/opened instead of opening a browser, and lets ensure try to open one.
stub_browser() {
  mkdir -p "$MOCK_DIR/browser"
  printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> %q\n' "$MOCK_DIR/opened" > "$MOCK_DIR/browser/open"
  cp "$MOCK_DIR/browser/open" "$MOCK_DIR/browser/xdg-open"
  chmod +x "$MOCK_DIR/browser/open" "$MOCK_DIR/browser/xdg-open"
  export PATH="$MOCK_DIR/browser:$PATH" DISPLAY=:99
  unset IMAGE_GALLERY_NO_OPEN SSH_CONNECTION SSH_TTY
}

# serve_other_version [version] — starts a server that reports another version, 0.0.0-other unless
# given, the way another install's does.
serve_other_version() {
  local i version="${1:-0.0.0-other}"
  python3 -I "$GALLERY_PY" serve --root "$IMAGE_GALLERY_DIR" --version "$version"
  for i in $(seq 1 50); do
    [[ "$(server_field version)" == "$version" ]] && return 0
    sleep 0.1
  done
  echo "the server of another version never answered on its control socket"
  return 1
}

@test "replacing a server of another version opens the page only when no page was connected to it" {
  stub_browser
  serve_other_version
  start_gallery
  [[ "$(wc -l < "$MOCK_DIR/opened" | tr -d ' ')" == 1 ]] || { cat "$MOCK_DIR/opened"; return 1; }
  stop_gallery
  serve_other_version
  connect_page
  start_gallery
  # The page reconnects to the server that replaced it on the same port, so no second tab opens.
  [[ "$(wc -l < "$MOCK_DIR/opened" | tr -d ' ')" == 1 ]] || { cat "$MOCK_DIR/opened"; return 1; }
}

@test "a run keeps a server of a newer version and replaces one of an older version, each part compared as a number" {
  local version year month patch newer pid
  version=$(jq -r .version "${PLUGIN_ROOT}/.claude-plugin/plugin.json")
  IFS=. read -r year month patch <<< "$version"
  # Newer by its patch number, though as text it sorts before this plugin's version.
  newer="${year}.${month}.$((patch + 10))"
  serve_other_version "$newer"
  pid=$(server_field pid)
  start_gallery
  [[ "$(server_field pid)" == "$pid" && "$(server_field version)" == "$newer" ]] || {
    echo "serving: $(server_field pid) $(server_field version), expected $pid $newer"; return 1; }
  stop_gallery
  # Older, though as text it sorts after this plugin's version.
  serve_other_version 999.1.1
  pid=$(server_field pid)
  start_gallery
  [[ "$(server_field pid)" != "$pid" && "$(server_field version)" == "$version" ]] || {
    echo "serving: $(server_field pid) $(server_field version), expected a new pid and $version"; return 1; }
}

@test "the page's script and each snapshot carry the version of the server that serves them, so a page can tell it outlived its server" {
  serve_other_version
  [[ "$(gallery_curl /app.js | grep -c '^const PAGE_VERSION = "0.0.0-other";$')" == 1 ]] || {
    gallery_curl /app.js | grep -n PAGE_VERSION; return 1; }
  [[ "$(snapshot | jq -r .version)" == 0.0.0-other ]] || { snapshot; return 1; }
}

@test "runs started together each print the page's address when the browser never finishes opening" {
  # The first run's answer comes when the server gives up on its launch after ten seconds. The
  # second run's own launch then hangs past its fifteen-second wait, and the server answers it
  # after the run is gone, with nothing in server.log.
  stub_browser
  printf 'echo $$ >> %q\nexec sleep 30\n' "$MOCK_DIR/launched" | tee -a "$MOCK_DIR/browser/open" >> "$MOCK_DIR/browser/xdg-open"
  local first second status=0 address pid i
  start_gallery 2> "$MOCK_DIR/first.err" &
  first=$!
  start_gallery 2> "$MOCK_DIR/second.err" &
  second=$!
  wait "$first" || status=$?
  [[ $status -eq 0 ]] || { echo "the first start exited $status: $(cat "$MOCK_DIR/first.err")"; return 1; }
  wait "$second" || status=$?
  [[ $status -eq 0 ]] || { echo "the second start exited $status: $(cat "$MOCK_DIR/second.err")"; return 1; }
  address="image gallery: open http://127.0.0.1:$(server_field port)/$(server_field token)/ to watch the images"
  [[ "$(cat "$MOCK_DIR/first.err")" == "$address" && "$(cat "$MOCK_DIR/second.err")" == "$address" ]] || {
    echo "first: $(cat "$MOCK_DIR/first.err")"; echo "second: $(cat "$MOCK_DIR/second.err")"; return 1; }
  [[ "$(wc -l < "$MOCK_DIR/launched" | tr -d ' ')" == 2 ]]
  for pid in $(cat "$MOCK_DIR/launched"); do
    for i in $(seq 1 100); do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.1
    done
  done
  # The server writes its answer once the launch it waited on is killed.
  sleep 0.5
  [[ ! -s "$IMAGE_GALLERY_DIR/server.log" ]] || { cat "$IMAGE_GALLERY_DIR/server.log"; return 1; }
}

@test "the browser is opened at a one-time address without the token, which sends it on to the page once" {
  stub_browser
  start_gallery
  local opened url location
  opened=$(cat "$MOCK_DIR/opened")
  [[ "$opened" != *"$(server_field token)"* ]] || { echo "opened with: $opened"; return 1; }
  url=${opened##* }
  location=$(curl -s -D - -o /dev/null "$url" | tr -d '\r' | sed -n 's/^Location: //p')
  [[ "$location" == "/$(server_field token)/" ]] || { echo "$url sent the browser to: $location"; return 1; }
  [[ "$(curl -s -o /dev/null -w '%{http_code}' "$url")" == 403 ]]
}

@test "over SSH the run prints the page's address, token included, instead of opening a browser" {
  stub_browser
  export SSH_CONNECTION="198.51.100.7 50000 192.0.2.1 22"
  run start_gallery
  assert_status 0
  [[ "$output" == "image gallery: open http://127.0.0.1:$(server_field port)/$(server_field token)/ to watch the images" ]] || {
    echo "output: $output"; return 1; }
  [[ ! -e "$MOCK_DIR/opened" ]]
}

@test "the token never reaches a listener on the port the gallery folder records" {
  # The folder's last-port names a port another listener now holds. The listener records whatever
  # it is sent.
  mkdir -p "$IMAGE_GALLERY_DIR"
  printf 'null' > "$MOCK_DIR/answer"
  python3 -I "${PLUGIN_ROOT}/tests/one_request_server.py" "$MOCK_DIR/port" "$MOCK_DIR/request.raw" "$MOCK_DIR/answer" &
  LISTENER_PID=$!
  local i
  for i in $(seq 1 50); do
    [[ -s "$MOCK_DIR/port" ]] && break
    sleep 0.1
  done
  cp "$MOCK_DIR/port" "$IMAGE_GALLERY_DIR/last-port"
  start_gallery
  python3 -I "$GALLERY_PY" clients --root "$IMAGE_GALLERY_DIR"
  [[ ! -e "$MOCK_DIR/request.raw" ]] || { echo "the listener was sent:"; cat "$MOCK_DIR/request.raw"; return 1; }
  [[ "$(server_field version)" == "$(jq -r .version "${PLUGIN_ROOT}/.claude-plugin/plugin.json")" ]]
}

@test "the Retry button's POST /retry runs the failed provider again" {
  answer_provider_with "$GEMINI_REFUSAL" "$GEMINI_IMAGE"
  start_gallery
  connect_page
  DISPLAY_PANE_RETRY_WAIT=30 bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a lighthouse at dusk" \
    --output-base "$OUT_BASE" --providers gemini > "$MOCK_DIR/run.out" 2>&1 &
  local run_pid=$!
  wait_for_snapshot '.runs[0].retry == ["gemini"]'
  [[ "$(jq -r '.runs[0].providers[0] | [.state, .error] | @tsv' <<< "$SNAPSHOT")" == \
    $'error\tNo image data in response. Model said: no picture today' ]] || { echo "$SNAPSHOT"; return 1; }
  # The offer closes DISPLAY_PANE_RETRY_WAIT seconds after it opened, which was moments ago.
  local now_ms left_ms
  now_ms=$(python3 -c 'import time; print(int(time.time() * 1000))')
  left_ms=$(( $(jq -r '.runs[0].retry_ends_ms' <<< "$SNAPSHOT") - now_ms ))
  [[ "$(jq -r '.runs[0].retry_seconds' <<< "$SNAPSHOT")" == 30 && $left_ms -gt 15000 && $left_ms -le 30000 ]] || {
    echo "left_ms=$left_ms; $SNAPSHOT"; return 1; }
  local id
  id=$(jq -r '.runs[0].id' <<< "$SNAPSHOT")
  [[ "$(gallery_curl -X POST -H "$(origin)" "/retry/${id}")" == "{\"retrying\": \"${id}\"}" ]]
  local status=0
  wait "$run_pid" || status=$?
  [[ $status -eq 0 ]] || { echo "run-all exited $status:"; cat "$MOCK_DIR/run.out"; return 1; }
  wait_for_snapshot '.runs[0].status == "done"'
  [[ "$(jq -r '.runs[0] | [.retry, (.providers[0] | .state, .round, .image.n)] | @tsv' <<< "$SNAPSHOT")" == \
    $'\tcomplete\t1\t0' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ "$(cat "$MOCK_DIR/calls")" == 2 ]]
}

@test "a page that hangs up stops counting as connected within two seconds" {
  start_gallery
  connect_page
  kill "$EVENTS_PID"
  sleep 2
  [[ "$(server_field clients)" == 0 ]]
}

@test "a provider that exits before it starts shows as failed, saying so" {
  answer_provider_with "$GEMINI_IMAGE"
  unset GEMINI_API_KEY
  run_all_gemini
  assert_status 1
  assert_output_contains "Error: GEMINI_API_KEY environment variable is not set"
  wait_for_snapshot '.runs[0].status == "done"'
  [[ "$(jq -r '.runs[0].providers[0] | [.state, .error] | @tsv' <<< "$SNAPSHOT")" == \
    $'error\tgemini exited 1 before reporting a result; its error output says why' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ ! -e "$MOCK_DIR/calls" ]]
}

@test "with no page connected, a failed run makes no retry offer and returns at once" {
  answer_provider_with "$GEMINI_REFUSAL"
  local started=$SECONDS
  DISPLAY_PANE_RETRY_WAIT=45 run_all_gemini
  assert_status 1
  [[ $((SECONDS - started)) -lt 15 ]] || { echo "run-all took $((SECONDS - started)) s"; return 1; }
  wait_for_snapshot '.runs[0].status == "done"'
  [[ "$(jq -r '.runs[0].retry' <<< "$SNAPSHOT")" == null ]]
  [[ "$(cat "$MOCK_DIR/calls")" == 1 ]]
}

@test "an IMAGE_GALLERY_DIR that already exists keeps its mode, and one other users can write is not used" {
  answer_provider_with "$GEMINI_IMAGE"
  mkdir -m 755 "$IMAGE_GALLERY_DIR"
  run_all_gemini
  assert_status 0
  [[ "$(ls -ld "$IMAGE_GALLERY_DIR" | cut -c1-10)" == drwxr-xr-x ]] || { ls -ld "$IMAGE_GALLERY_DIR"; return 1; }
  wait_for_snapshot '.runs | length == 1'
  chmod 775 "$IMAGE_GALLERY_DIR"
  OUT_BASE="${OUT_BASE}-again"
  run_all_gemini
  assert_status 0
  [[ "$(grep -c '^image display: ' <<< "$output")" == 1 ]] || { echo "output: $output"; return 1; }
  assert_output_contains "image display: IMAGE_GALLERY_DIR ${IMAGE_GALLERY_DIR} can be written by other users; using the terminal instead"
  [[ "$(ls -ld "$IMAGE_GALLERY_DIR" | cut -c1-10)" == drwxrwxr-x ]] || { ls -ld "$IMAGE_GALLERY_DIR"; return 1; }
  [[ "$(ls "$IMAGE_GALLERY_DIR/runs" | wc -l | tr -d ' ')" == 1 ]]
}

@test "a file named server.sock that is not a socket stays where it is, and the run and the server say so" {
  mkdir -m 700 "$IMAGE_GALLERY_DIR"
  printf 'notes\n' > "$IMAGE_GALLERY_DIR/server.sock"
  local root message i
  root=$(cd "$IMAGE_GALLERY_DIR" && pwd -P)
  message="${root}/server.sock is not a socket; move it so the server can make its control socket there"
  run start_gallery
  assert_status 1
  [[ "$output" == "image gallery: ${message}" ]] || { echo "output: $output"; return 1; }
  # A server started on the folder directly refuses it too, and exits.
  python3 -I "$GALLERY_PY" serve --root "$IMAGE_GALLERY_DIR" --version 0.0.0-other
  for i in $(seq 1 50); do
    [[ -z "$(servers_on "$IMAGE_GALLERY_DIR")" ]] && break
    sleep 0.1
  done
  [[ -z "$(servers_on "$IMAGE_GALLERY_DIR")" ]]
  [[ "$(tail -n 1 "$IMAGE_GALLERY_DIR/server.log")" == "image gallery: ${message}" ]] || { cat "$IMAGE_GALLERY_DIR/server.log"; return 1; }
  [[ "$(cat "$IMAGE_GALLERY_DIR/server.sock")" == notes ]]
}

@test "an IMAGE_DISPLAY that is not one of the displays stops run-all before any provider runs" {
  answer_provider_with "$GEMINI_IMAGE"
  IMAGE_DISPLAY=bogus run_all_gemini
  assert_status 1
  [[ "$output" == "IMAGE_DISPLAY must be auto, tack, gallery, pane or none, got 'bogus'" ]] || { echo "output: $output"; return 1; }
  [[ ! -e "$MOCK_DIR/calls" && ! -e "$IMAGE_GALLERY_DIR" ]]
}

@test "display_mode: without Tack unset and auto mean gallery, SKIP_DISPLAY=1 means none, and no python3 means pane" {
  # A tack of another kind first on PATH, so a Mac that has Tack decides as one that does not.
  printf '#!/bin/bash\nexit 1\n' > "$MOCK_DIR/tack"
  chmod +x "$MOCK_DIR/tack"
  run env -u IMAGE_DISPLAY PATH="$MOCK_DIR:$PATH" bash -c 'source "$1"; display_mode' _ "$DISPLAY_SH"
  [[ "$status" -eq 0 && "$output" == gallery ]] || { echo "unset: $status $output"; return 1; }
  run env IMAGE_DISPLAY=auto PATH="$MOCK_DIR:$PATH" bash -c 'source "$1"; display_mode' _ "$DISPLAY_SH"
  [[ "$status" -eq 0 && "$output" == gallery ]] || { echo "auto: $status $output"; return 1; }
  run env SKIP_DISPLAY=1 IMAGE_DISPLAY=pane bash -c 'source "$1"; display_mode' _ "$DISPLAY_SH"
  [[ "$status" -eq 0 && "$output" == none ]] || { echo "skip: $status $output"; return 1; }
  mkdir -p "$MOCK_DIR/nopython"
  printf '#!/bin/bash\nexit 1\n' > "$MOCK_DIR/nopython/python3"
  chmod +x "$MOCK_DIR/nopython/python3"
  run env PATH="$MOCK_DIR/nopython:$PATH" bash -c 'source "$1"; display_mode 2>"$2"' _ "$DISPLAY_SH" "$MOCK_DIR/err"
  [[ "$status" -eq 0 && "$output" == pane ]] || { echo "no python: $status $output"; return 1; }
  [[ "$(cat "$MOCK_DIR/err")" == "image display: the gallery needs python3 3.9 or later, none found; using the terminal instead" ]]
}

@test "the gallery draws nothing in the terminal: no pane split in tmux, no inline image outside it" {
  command -v tmux >/dev/null 2>&1 || skip "tmux is not installed"
  answer_provider_with "$GEMINI_IMAGE"
  # A tmux server of this test's own, never the one the suite runs in.
  local socket="bats-gallery-$$-${BATS_TEST_NUMBER}" real_tmux socket_path pane
  real_tmux=$(command -v tmux)
  mkdir -p "$MOCK_DIR/bin"
  printf '#!/bin/bash\nexec %q -L %q "$@"\n' "$real_tmux" "$socket" > "$MOCK_DIR/bin/tmux"
  chmod +x "$MOCK_DIR/bin/tmux"
  "$MOCK_DIR/bin/tmux" -f /dev/null new-session -d -x 200 -y 50
  socket_path=$("$MOCK_DIR/bin/tmux" display-message -p '#{socket_path}')
  pane=$("$MOCK_DIR/bin/tmux" display-message -p '#{pane_id}')
  : > "$MOCK_DIR/tty"
  run env PATH="$MOCK_DIR/bin:$PATH" TMUX="${socket_path},0,0" TMUX_PANE="$pane" LC_TERMINAL=iTerm2 \
    DISPLAY_IMAGE_TARGET="$MOCK_DIR/tty" bash "${SCRIPTS}/gemini.sh" --mode generate --prompt "a quiet harbour" \
    --output "${OUT_BASE}-gemini.png"
  local panes
  panes=$("$MOCK_DIR/bin/tmux" list-panes -a | wc -l | tr -d ' ')
  "$MOCK_DIR/bin/tmux" kill-server 2>/dev/null || true
  rm -f "$socket_path"
  assert_status 0
  [[ "$panes" == 1 ]] || { echo "the run split the pane: $panes panes"; return 1; }
  wait_for_snapshot '.runs[0].status == "done"'
  [[ "$(jq -r '.runs[0] | [.prompt, .providers[0].state] | @tsv' <<< "$SNAPSHOT")" == $'a quiet harbour\tcomplete' ]]
  run env TERM_PROGRAM=iTerm.app DISPLAY_IMAGE_TARGET="$MOCK_DIR/tty" bash -c 'source "$1"; display_image "$2"' \
    _ "$DISPLAY_SH" "${OUT_BASE}-gemini.png"
  assert_status 0
  [[ ! -s "$MOCK_DIR/tty" ]] || { echo "drew $(wc -c < "$MOCK_DIR/tty") bytes on the terminal"; return 1; }
}

# listing <run-id>... — a delete's JSON body that lists, for each run, every file the run names in
# SNAPSHOT, so what the server keeps is down to its own rules.
listing() {
  jq -c '(reduce .runs[] as $run ({}; .[$run.id] = [$run.files[].path])) as $named
    | {runs: (reduce $ARGS.positional[] as $id ({}; .[$id] = ($named[$id] // [])))}' --args "$@" <<< "$SNAPSHOT"
}

# delete_runs <body> — POSTs a delete the way the page's dialog does, printing the answer and then
# its status.
delete_runs() {
  gallery_curl -w ' %{http_code}' -X POST -H "$(origin)" -H 'Content-Type: application/json' --data-binary "$1" /delete
}

# write_run <run-id> <cwd> <status lines> [done] — writes a run directory by hand the way display.sh
# lays one out, the providers read from the status lines; "done" marks it finished.
write_run() {
  local dir="$IMAGE_GALLERY_DIR/runs/$1" providers
  mkdir -p "$dir/active"
  printf '%b' "$3" > "$dir/status"
  providers=$(cut -f1 "$dir/status" | sort -u | jq -R . | jq -sc .)
  jq -n --arg cwd "$2" --argjson providers "$providers" \
    '{prompt: "a kettle", cwd: $cwd, started_at: "2026-11-25T10:00:00Z", providers: $providers}' > "$dir/meta.json"
  [[ "${4:-}" == done ]] && touch "$dir/.done"
  return 0
}

@test "a token whose pid now belongs to another process, of this user or another, does not keep its run live" {
  # pid 1 is another user's process; the sleep is this user's, started after the token's time.
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\tquerying\t\tmodel-a\t\n'
  printf 'Thu Jan  1 00:00:00 1970\n' > "$IMAGE_GALLERY_DIR/runs/20261125T100000Z-00000000a1/active/gemini.1"
  sleep 60 &
  HOLDER_PID=$!
  write_run 20261125T100100Z-00000000b2 /work/alpha 'gemini\tquerying\t\tmodel-a\t\n'
  printf 'Thu Jan  1 00:00:00 1970\n' > "$IMAGE_GALLERY_DIR/runs/20261125T100100Z-00000000b2/active/gemini.$HOLDER_PID"
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  [[ "$(jq -r '[.runs[] | .status, .providers[0].state] | @tsv' <<< "$SNAPSHOT")" == \
    $'interrupted\tinterrupted\tinterrupted\tinterrupted' ]] || { echo "$SNAPSHOT"; return 1; }
}

@test "a private file the server fails to put in place leaves no temp file behind, which would keep run-all from finishing its run" {
  # A directory at the file's path fails the rename that puts it in place, after the temp file exists.
  local dir="${BATS_TEST_TMPDIR}/active"
  mkdir -p "$dir/run-all.1"
  run env NO_COLOR=1 python3 -I -B -c '
import importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("gallery_server", sys.argv[1])
gallery = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gallery)
gallery.write_private(Path(sys.argv[2]), "Thu Nov 26 10:00:00 2026\n")' "$GALLERY_PY" "$dir/run-all.1"
  assert_status 1
  [[ "${lines[${#lines[@]}-1]}" =~ ^IsADirectoryError:\ \[Errno\ 21\]\ Is\ a\ directory: ]] || { echo "$output"; return 1; }
  [[ "$(ls -A "$dir")" == run-all.1 && -z "$(ls -A "$dir/run-all.1")" ]] || { ls -laR "$dir"; return 1; }
}

@test "a retry offer whose wait is too long to count still shows, with no countdown" {
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\terror\t\tmodel-a\t\n'
  local dir="$IMAGE_GALLERY_DIR/runs/20261125T100000Z-00000000a1"
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$dir/active/run-all.$HOLDER_PID"
  printf '%s\ngemini\n' "$(printf '9%.0s' $(seq 1 400))" > "$dir/retry-offer"
  start_gallery
  wait_for_snapshot '.runs[0].status == "live"'
  [[ "$(jq -c '.runs[0] | [.retry, .retry_seconds, .retry_ends_ms]' <<< "$SNAPSHOT")" == '[["gemini"],null,null]' ]] || {
    echo "$SNAPSHOT"; return 1; }
}

@test "a run directory that does not parse is left out with one line in server.log, and the server serves the rest" {
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\tcomplete\t1000\tmodel-a\t/tmp/a.png\n' done
  local runs="$IMAGE_GALLERY_DIR/runs"
  mkdir -p "$runs/20261125T100100Z-00000000b2" "$runs/20261125T100200Z-00000000c3"
  printf '[]' > "$runs/20261125T100100Z-00000000b2/meta.json"
  printf '{"prompt": "a kettle", "cwd": 5, "started_at": "", "providers": []}' > "$runs/20261125T100200Z-00000000c3/meta.json"
  printf 'not a run' > "$runs/20261125T100300Z-00000000d4"
  local bad
  for bad in '20261125T100500Z-00000000f6 aspect_ratio "16x9"' '20261125T100600Z-00000000a7 size "3K"'; do
    set -- $bad
    write_run "$1" /work/alpha 'gemini\tcomplete\t1000\tmodel-a\t/tmp/a.png\n' done
    record_arguments "$1" /work/alpha/a
    jq --arg key "$2" --argjson value "$3" '.arguments[$key] = $value' "$runs/$1/meta.json" > "$runs/$1/meta.tmp"
    mv "$runs/$1/meta.tmp" "$runs/$1/meta.json"
  done
  # A run still being assembled under its dot name that is gone by the time the server looks.
  ln -s "$runs/nowhere" "$runs/.20261125T100400Z-00000000e5"
  start_gallery
  wait_for_snapshot '.runs | length == 1'
  [[ "$(jq -r '.runs[0].id' <<< "$SNAPSHOT")" == 20261125T100000Z-00000000a1 ]] || { echo "$SNAPSHOT"; return 1; }
  # Each rejected run is named once, however many scans have passed.
  sleep 1
  local root
  root=$(cd "$IMAGE_GALLERY_DIR" && pwd -P)
  [[ "$(cat "$IMAGE_GALLERY_DIR/server.log")" == "image gallery: skipping run $root/runs/20261125T100600Z-00000000a7: meta.json's arguments.size is \"3K\", not one of 1K, 2K, 4K
image gallery: skipping run $root/runs/20261125T100500Z-00000000f6: meta.json's arguments.aspect_ratio is \"16x9\", not a ratio such as 16:9
image gallery: skipping run $root/runs/20261125T100300Z-00000000d4: meta.json: Not a directory
image gallery: skipping run $root/runs/20261125T100200Z-00000000c3: meta.json's cwd is 5, not a string
image gallery: skipping run $root/runs/20261125T100100Z-00000000b2: meta.json holds [], not an object" ]] || {
    cat "$IMAGE_GALLERY_DIR/server.log"; return 1; }
}

# cpu_seconds <pid> — the CPU time, user and system, a process has used so far, in seconds.
cpu_seconds() {
  if [[ -r "/proc/$1/stat" ]]; then
    awk -v tick="$(getconf CLK_TCK)" '{ printf "%.2f\n", ($14 + $15) / tick }' "/proc/$1/stat"
  else
    ps -o time= -p "$1" | awk -F: '{ printf "%.2f\n", $1 * 60 + $2 }'
  fi
}

@test "a server holding 200 finished runs stays under a quarter CPU-second in five idle seconds" {
  local i id dir
  for i in $(seq 1 200); do
    id=$(printf '20261125T%06dZ-%010x' "$i" "$i")
    dir="$IMAGE_GALLERY_DIR/runs/$id"
    mkdir -p "$dir/active" "$dir/errors"
    printf '{"prompt": "a kettle", "cwd": "/work/alpha", "started_at": "2026-11-25T10:00:00Z", "providers": ["gemini", "openai"]}' > "$dir/meta.json"
    printf 'gemini\tcomplete\t1000\tmodel-a\t/tmp/a.png\nopenai\terror\t\tmodel-b\t\n' > "$dir/status"
    printf 'refused' > "$dir/errors/openai.txt"
    touch "$dir/.done"
  done
  start_gallery
  wait_for_snapshot '.runs | length == 200'
  local pid before after
  pid=$(server_field pid)
  before=$(cpu_seconds "$pid")
  sleep 5
  after=$(cpu_seconds "$pid")
  awk -v a="$before" -v b="$after" 'BEGIN { exit !(b - a < 0.25) }' || {
    echo "the server used $before s before and $after s after five idle seconds"; return 1; }
}

@test "each run in the snapshot names its session by the last folder of its working directory" {
  write_run 20261125T100000Z-00000000a1 /work/projects/alpha 'gemini\tcomplete\t1000\tmodel-a\t/tmp/a.png\n' done
  write_run 20261125T100100Z-00000000b2 /work/beta 'gemini\tcomplete\t1000\tmodel-a\t/tmp/b.png\n' done
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  [[ "$(jq -r '[.runs[].session] | @tsv' <<< "$SNAPSHOT")" == $'beta\talpha' ]] || { echo "$SNAPSHOT"; return 1; }
}

@test "a provider at work carries usual_ms, the median time of the last five frames its model completed" {
  # Oldest first: the 100000 ms frame is sixth newest, so it falls outside the five that count.
  local ms n=0
  for ms in 100000 1000 3000 2000 4000 5000; do
    n=$((n + 1))
    write_run "20261125T10000${n}Z-000000000${n}" /work/alpha "gemini\tcomplete\t${ms}\tmodel-a\t/tmp/${n}.png\nopenai\tcomplete\t9000\tmodel-b\t/tmp/o${n}.png\n" done
  done
  write_run 20261125T110000Z-00000000ff /work/alpha 'gemini\tquerying\t\tmodel-a\t\nopenai\tquerying\t\tmodel-c\t\nxai\tretrying\t2/3\tmodel-a\t\n'
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$IMAGE_GALLERY_DIR/runs/20261125T110000Z-00000000ff/active/test.$HOLDER_PID"
  start_gallery
  wait_for_snapshot '.runs[0].status == "live"'
  # gemini on model-a: median of 1000 3000 2000 4000 5000. openai has no history on model-c, and
  # xai none at all, so theirs is absent; a finished frame carries none.
  [[ "$(jq -c '.runs[0].providers | map({(.name): .usual_ms}) | add' <<< "$SNAPSHOT")" == \
    '{"gemini":3000,"openai":null,"xai":null}' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ "$(jq -c '[.runs[0].providers[] | has("usual_ms")]' <<< "$SNAPSHOT")" == '[true,false,false]' ]]
  [[ "$(jq -c '[.runs[1:][].providers[] | has("usual_ms")] | unique' <<< "$SNAPSHOT")" == '[false]' ]]
}

@test "a run held by a session in another timezone stays live on a server started in UTC" {
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\tquerying\t\tmodel-a\t\n'
  local dir="$IMAGE_GALLERY_DIR/runs/20261125T100000Z-00000000a1"
  TZ=Pacific/Kiritimati bash -c 'source "$1/scripts/display.sh"; DISPLAY_PANE_DIR="$2"; __pane_acquire run-all; sleep 60' _ "$PLUGIN_ROOT" "$dir" &
  HOLDER_PID=$!
  local waited=0
  until compgen -G "$dir/active/run-all.*" > /dev/null; do sleep 0.1; waited=$((waited + 1)); [[ $waited -lt 50 ]]; done
  TZ=UTC start_gallery
  wait_for_snapshot '.runs[0].status == "live"'
  [[ "$(jq -r '.runs[0].providers[0].state' <<< "$SNAPSHOT")" == querying ]] || { echo "$SNAPSHOT"; return 1; }
}

@test "an entry in active/ that is not a file, or names a pid no process can have, neither holds a run nor stops the server" {
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\tquerying\t\tmodel-a\t\n'
  local dir="$IMAGE_GALLERY_DIR/runs/20261125T100000Z-00000000a1"
  printf 'Thu Jan  1 00:00:00 1970\n' > "$dir/active/run-all.999999999999"
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$dir/active/run-all.$HOLDER_PID"
  start_gallery
  wait_for_snapshot '.runs[0].status == "live"'
  kill "$HOLDER_PID"
  wait "$HOLDER_PID" 2>/dev/null || true
  mkdir "$dir/active/run-all.123"
  wait_for_snapshot '.runs[0].status == "interrupted"'
}

@test "deleting a run removes the image files its records name and its folder, and leaves every other file and run" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2
  printf 'png' > "$out/one-gemini.png"
  printf 'png' > "$out/two-gemini.png"
  # A record that names a symlink: the link goes, the file it points at stays.
  printf 'png' > "$out/target.png"
  ln -s "$out/target.png" "$out/link-openai.png"
  printf 'png' > "$out/keep-gemini.png"
  printf 'png' > "$out/one-xai.png"
  printf 'notes' > "$out/notes.txt"
  # gone-xai.png is named by a record but no longer on disk, which does not stop the delete.
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/one-gemini.png\ngemini\tquerying\t\tmodel-a\t\ngemini\tcomplete\t1000\tmodel-a\t$out/two-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out/link-openai.png\nxai\tcomplete\t1000\tmodel-c\t$out/gone-xai.png\n" done
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/keep-gemini.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  [[ "$(jq -c --arg a "$a" '.runs[] | select(.id == $a) | [.files[].path]' <<< "$SNAPSHOT")" == \
    "[\"$out/one-gemini.png\",\"$out/two-gemini.png\",\"$out/link-openai.png\",\"$out/gone-xai.png\"]" ]] || {
    echo "$SNAPSHOT"; return 1; }
  # A POST without the page's Origin deletes nothing.
  [[ "$(gallery_curl -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' --data-binary "$(listing "$a")" /delete)" == 403 ]]
  [[ -f "$out/one-gemini.png" && -L "$out/link-openai.png" && -d "$IMAGE_GALLERY_DIR/runs/$a" ]]
  local answer
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [\"$out/one-gemini.png\", \"$out/two-gemini.png\", \"$out/link-openai.png\"], \"missing\": [\"$out/gone-xai.png\"], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "keep-gemini.png notes.txt one-xai.png target.png " ]] || { ls -la "$out"; return 1; }
  [[ ! -e "$IMAGE_GALLERY_DIR/runs/$a" && -d "$IMAGE_GALLERY_DIR/runs/$b" ]]
  # The page hears of it at once: the snapshot already published holds only the other run.
  [[ "$(snapshot | jq -r '[.runs[].id] | @tsv')" == "$b" ]]
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"error\": \"no run $a\"}], \"error\": \"no run $a\"} 404" ]] || {
    echo "$answer"; return 1; }
}

@test "deleting a run deletes the files named <name>-<provider> with an image extension and keeps each other file it names, saying why" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  printf 'png' > "$out/fine-gemini.png"
  # A single provider script called as SKILL.md shows saves to a name of the caller's choosing.
  printf 'png' > "$out/generated.png"
  printf 'png' > "$out/photo-openai.png"
  printf 'secret' > "$out/notes.txt"
  mkdir "$out/folder-xai.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/fine-gemini.png\ngemini\tcomplete\t1000\tmodel-a\t$out/generated.png\ngemini\tcomplete\t1000\tmodel-a\t$out/photo-openai.png\nopenai\tcomplete\t1000\tmodel-b\t$out/notes.txt\nxai\tcomplete\t1000\tmodel-c\t$out/folder-xai.png\nxai\tcomplete\t1000\tmodel-c\trelative-xai.png\nxai\tcomplete\t1000\tmodel-c\t$out/nul\0-xai.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 1'
  # The page is told which files stay, and why, before it asks: the same files and reasons the delete gives.
  local foreseen answer
  [[ "$(jq -c '[.runs[0].files[] | select(.kept == null) | .path]' <<< "$SNAPSHOT")" == "[\"$out/fine-gemini.png\"]" ]] || {
    echo "$SNAPSHOT"; return 1; }
  foreseen=$(jq -c '[.runs[0].files[] | select(.kept) | {path, reason: .kept}]' <<< "$SNAPSHOT")
  answer=$(delete_runs "$(listing "$a")")
  [[ "$(jq -c '.deleted[0].kept_files' <<< "${answer% *}")" == "$foreseen" ]] || { echo "$foreseen"; echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "folder-xai.png generated.png notes.txt photo-openai.png " ]] || { ls -la "$out"; return 1; }
  [[ ! -e "$IMAGE_GALLERY_DIR/runs/$a" ]]
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [\"$out/fine-gemini.png\"], \"missing\": [], \"kept_files\": [{\"path\": \"$out/generated.png\", \"reason\": \"its name does not end in -gemini and .png, .jpg, .jpeg, .webp or .gif\"}, {\"path\": \"$out/photo-openai.png\", \"reason\": \"its name does not end in -gemini and .png, .jpg, .jpeg, .webp or .gif\"}, {\"path\": \"$out/notes.txt\", \"reason\": \"its name does not end in -openai and .png, .jpg, .jpeg, .webp or .gif\"}, {\"path\": \"$out/folder-xai.png\", \"reason\": \"not a file\"}, {\"path\": \"relative-xai.png\", \"reason\": \"not an absolute path\"}, {\"path\": \"$out/nul\\u0000-xai.png\", \"reason\": \"its path holds a NUL character\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
}

@test "a run still held by a process is kept with its images, answered 409" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  printf 'png' > "$out/held-gemini.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/held-gemini.png\nopenai\tquerying\t\tmodel-b\t\n"
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$IMAGE_GALLERY_DIR/runs/$a/active/run-all.$HOLDER_PID"
  start_gallery
  wait_for_snapshot '.runs[0].status == "live"'
  local answer
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"error\": \"run $a is still generating\"}], \"error\": \"run $a is still generating\"} 409" ]] || {
    echo "$answer"; return 1; }
  [[ -f "$out/held-gemini.png" && -d "$IMAGE_GALLERY_DIR/runs/$a" ]]
}

@test "deleting a project's runs in one request deletes each that is not live and reports the live one it kept" {
  local out="${BATS_TEST_TMPDIR}/out" a1=20261125T100000Z-00000000a1 a2=20261125T100100Z-00000000a2 a3=20261125T100200Z-00000000a3 b1=20261125T100300Z-00000000b1
  printf 'png' > "$out/a1-gemini.png"
  printf 'png' > "$out/a3-gemini.png"
  printf 'png' > "$out/b1-gemini.png"
  write_run "$a1" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/a1-gemini.png\n" done
  write_run "$a2" /work/alpha 'gemini\tquerying\t\tmodel-a\t\n'
  write_run "$a3" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/a3-gemini.png\nopenai\tquerying\t\tmodel-b\t\n"
  write_run "$b1" /work/beta "gemini\tcomplete\t1000\tmodel-a\t$out/b1-gemini.png\n" done
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$IMAGE_GALLERY_DIR/runs/$a3/active/run-all.$HOLDER_PID"
  start_gallery
  wait_for_snapshot '.runs | length == 4'
  local answer
  answer=$(delete_runs "$(listing "$a1" "$a2" "$a3")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a1\", \"removed\": [\"$out/a1-gemini.png\"], \"missing\": [], \"kept_files\": []}, {\"id\": \"$a2\", \"removed\": [], \"missing\": [], \"kept_files\": []}], \"kept\": [{\"id\": \"$a3\", \"error\": \"run $a3 is still generating\"}]} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "a3-gemini.png b1-gemini.png " ]] || { ls -la "$out"; return 1; }
  [[ "$(snapshot | jq -r '[.runs[].id] | @tsv')" == "$b1"$'\t'"$a3" ]]
}

@test "deleting a run keeps an image file another run names too, saying which, and the last run naming it removes it" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 \
    c=20261125T100200Z-00000000c3 d=20261125T100300Z-00000000d4
  # The older run's file was deleted by hand and the same path generated again by the newer run.
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/hero-openai.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out/hero-openai.png\n" done
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  local answer
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [\"$out/hero-openai.png\"], \"missing\": [], \"kept_files\": [{\"path\": \"$out/hero-gemini.png\", \"reason\": \"run $b names it too\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "hero-gemini.png " ]] || { ls -la "$out"; return 1; }
  answer=$(delete_runs "$(listing "$b")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$b\", \"removed\": [\"$out/hero-gemini.png\"], \"missing\": [], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ -z "$(ls "$out")" ]] || { ls -la "$out"; return 1; }
  # Runs deleted together: the file goes with the last of them that names it.
  printf 'png' > "$out/pair-gemini.png"
  write_run "$c" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/pair-gemini.png\n" done
  write_run "$d" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/pair-gemini.png\n" done
  wait_for_snapshot '.runs | length == 2'
  answer=$(delete_runs "$(listing "$c" "$d")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$c\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"$out/pair-gemini.png\", \"reason\": \"run $d names it too\"}]}, {\"id\": \"$d\", \"removed\": [\"$out/pair-gemini.png\"], \"missing\": [], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ -z "$(ls "$out")" ]] || { ls -la "$out"; return 1; }
}

@test "deleting a run keeps a file another run names by another spelling, through a symlinked folder or a doubled slash" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/pair-openai.png"
  ln -s "$out" "${BATS_TEST_TMPDIR}/link"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t${BATS_TEST_TMPDIR}/link/hero-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out//pair-openai.png\n" done
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out/pair-openai.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  # The page is told each file is one of b's, so its dialog marks both as kept.
  [[ "$(jq -c '[.runs[] | [.id, [.files[].entry]]]' <<< "$SNAPSHOT")" == "[[\"$b\",[0,1]],[\"$a\",[0,1]]]" ]] || {
    echo "$SNAPSHOT"; return 1; }
  local answer
  answer=$(delete_runs "$(listing "$a")")
  [[ "$(ls "$out" | tr '\n' ' ')" == "hero-gemini.png pair-openai.png " ]] || { ls -la "$out"; return 1; }
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"${BATS_TEST_TMPDIR}/link/hero-gemini.png\", \"reason\": \"run $b names it too\"}, {\"path\": \"$out//pair-openai.png\", \"reason\": \"run $b names it too\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
}

@test "a delete removes only the files the page listed for each run, and none it lists that the run's records do not name" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2
  printf 'png' > "$out/own-gemini.png"
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/stray-gemini.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/own-gemini.png\ngemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  # A body that does not say what to delete deletes nothing.
  [[ "$(delete_runs 'a run')" == '{"error": "the body is not JSON: Expecting value: line 1 column 1 (char 0)"} 400' ]]
  [[ "$(delete_runs '{"runs": {}}')" == \
    '{"error": "the body must be an object with runs, each run'"'"'s id mapped to the paths the page listed for it"} 400' ]]
  [[ "$(delete_runs "{\"runs\": {\"$a\": [1]}}")" == "{\"error\": \"run \\\"$a\\\"'s paths are [1], not a list of paths\"} 400" ]]
  [[ "$(ls "$out" | tr '\n' ' ')" == "hero-gemini.png own-gemini.png stray-gemini.png " ]]
  # The dialog for a, opened now, lists hero-gemini.png as kept since b uses it. Then b is deleted
  # from another tab, which keeps the file for a, so a is the last run naming it when its delete
  # arrives. The page also lists a path a's records do not name, as a hand-made request could.
  delete_runs "$(listing "$b")" > /dev/null
  local answer
  answer=$(delete_runs "{\"runs\": {\"$a\": [\"$out/own-gemini.png\", \"$out/stray-gemini.png\"]}}")
  [[ "$(ls "$out" | tr '\n' ' ')" == "hero-gemini.png stray-gemini.png " ]] || { ls -la "$out"; return 1; }
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [\"$out/own-gemini.png\"], \"missing\": [], \"kept_files\": [{\"path\": \"$out/hero-gemini.png\", \"reason\": \"the delete did not list it\"}, {\"path\": \"$out/stray-gemini.png\", \"reason\": \"run $a's records do not name it\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ -z "$(ls "$IMAGE_GALLERY_DIR/runs")" ]]
}

@test "a run in the gallery whose status log the server cannot read stops a delete, since it may name the same files" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2
  printf 'png' > "$out/hero-gemini.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/other-gemini.png\n" done
  rm "$IMAGE_GALLERY_DIR/runs/$b/status"
  mkdir "$IMAGE_GALLERY_DIR/runs/$b/status"
  start_gallery
  wait_for_snapshot '.runs | length == 1'
  local answer runs
  runs=$(cd "$IMAGE_GALLERY_DIR/runs" && pwd -P)
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"error\": \"could not read $runs/$b/status: Is a directory, so which runs share an image is unknown; nothing was deleted\"} 500" ]] || {
    echo "$answer"; return 1; }
  [[ -f "$out/hero-gemini.png" && -d "$IMAGE_GALLERY_DIR/runs/$a" ]]
}

@test "deleting a run keeps an image file another run uses as an input image, by any spelling, saying which" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 answer
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/edit-gemini.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  # b edited a's image, which it names with a doubled slash.
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/edit-gemini.png\n" done
  record_arguments "$b" "$out/edit" edit "$out//hero-gemini.png"
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"$out/hero-gemini.png\", \"reason\": \"run $b uses it as an input image\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "edit-gemini.png hero-gemini.png " ]] || { ls -la "$out"; return 1; }
  # The page was told before it asked, so its dialog listed the file as kept, with the same reason.
  [[ "$(jq -c --arg a "$a" '[.runs[] | select(.id == $a) | .files[] | {path, kept}]' <<< "$SNAPSHOT")" == \
    "[{\"path\":\"$out/hero-gemini.png\",\"kept\":\"run $b uses it as an input image\"}]" ]] || { echo "$SNAPSHOT"; return 1; }
}

@test "a run whose status log or meta.json does not parse stops a delete, naming it, since what it names past that is unknown" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 answer
  printf 'png' > "$out/hero-gemini.png"
  write_run "$a" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  # b's second line does not parse, which hides the record after it that names a's image.
  write_run "$b" /work/alpha "gemini\tcomplete\t1000\tmodel-a\t$out/other-gemini.png\ngarbage\nopenai\tcomplete\t1000\tmodel-b\t$out/hero-gemini.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"error\": \"run $b's status log is unreadable (status line 2 has 1 fields, not 5), so which images it names is unknown; nothing was deleted\"} 409" ]] || {
    echo "$answer"; return 1; }
  [[ -f "$out/hero-gemini.png" && -d "$IMAGE_GALLERY_DIR/runs/$a" ]]
  # A meta.json that does not parse hides the input images the run uses.
  printf 'openai\tcomplete\t1000\tmodel-b\t%s\n' "$out/other-openai.png" > "$IMAGE_GALLERY_DIR/runs/$b/status"
  printf '{"prompt": ' > "$IMAGE_GALLERY_DIR/runs/$b/meta.json"
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"error\": \"run $b cannot be read: meta.json is not JSON: Expecting value: line 1 column 12 (char 11), so which images it uses is unknown; nothing was deleted\"} 409" ]] || {
    echo "$answer"; return 1; }
  [[ -f "$out/hero-gemini.png" && -d "$IMAGE_GALLERY_DIR/runs/$a" ]]
}

# resend <run id> <body> — POSTs a resend the way the page's Resend button does, printing the answer
# and then its status.
resend() {
  gallery_curl -w ' %{http_code}' -X POST -H "$(origin)" -H 'Content-Type: application/json' --data-binary "$2" "/resend/$1"
}

standalone_router() {
  export OPENROUTER_API_KEY=test-only
  answer_provider_with "{\"choices\":[{\"message\":{\"images\":[{\"image_url\":{\"url\":\"data:image/png;base64,$PNG_B64\"}}]}}]}"
  cd "$BATS_TEST_TMPDIR/out"
  printf '%s' "$PNG_B64" | base64 -d > "input one.png"
}

@test "standalone edit records resend arguments and original inputs" {
  standalone_router
  run bash "$SCRIPTS/openrouter.sh" --mode edit --prompt bird --output bird.png \
    --input-image "input one.png" --aspect-ratio 16:9 --size-tier 2K --model test/paint
  assert_status 0
  wait_for_snapshot '.runs[0].status == "done"'
  jq -e --arg dir "$PWD" '.arguments == {mode:"edit", output_base:($dir + "/bird.png"),
    input_images:[($dir + "/input one.png")], aspect_ratio:"16:9", size:"2K",
    extras:{gemini:"",openai:"",xai:"",openrouter:["--model","test/paint"]}}' "$IMAGE_GALLERY_DIR"/runs/*/meta.json
  jq -e '.runs[0].resendable' <<< "$SNAPSHOT"
}

@test "standalone resend keeps the model and a site name with spaces" {
  standalone_router
  run bash "$SCRIPTS/openrouter.sh" --mode edit --prompt bird --output bird.png \
    --input-image "input one.png" --model test/paint --site-name "My Studio"
  assert_status 0
  wait_for_snapshot '.runs[0].status == "done"'
  local answer
  answer=$(resend "$(jq -r '.runs[0].id' <<< "$SNAPSHOT")" '{"prompt":"owl","providers":["openrouter"],"size":"2K"}')
  [[ "$answer" == *" 200" ]] || { echo "$answer"; return 1; }
  wait_for_snapshot '(.runs | length) == 2 and .runs[0].providers[0].state == "complete"'
  grep -qFx $'X-Title: My Studio\r' "$MOCK_DIR/request.raw"
  sed '1,/^\r$/d' "$MOCK_DIR/request.raw" | jq -e '.model == "test/paint" and .messages[0].content[0].text == "owl" and .messages[0].content[1].type == "image_url"'
}

@test "run-all forwards generate input images for a gallery resend" {
  standalone_router
  run bash "$SCRIPTS/run-all.sh" --mode generate --prompt bird --output-base bird --providers openrouter --input-image "input one.png"
  assert_status 0
  grep -qF "$PNG_B64" "$MOCK_DIR/request.raw"
}

@test "standalone retry refuses a taken target and saves beside the requested output" {
  answer_provider_with "$GEMINI_REFUSAL" "$GEMINI_IMAGE"
  run bash "$SCRIPTS/gemini.sh" --mode generate --prompt bird --output "$OUT_BASE.png"
  assert_status 1
  wait_for_snapshot '.runs[0].status == "done"'
  jq -e '.runs[0].providers[0].retryable' <<< "$SNAPSHOT"
  local id target="$OUT_BASE.png-gemini.png"
  id=$(jq -r '.runs[0].id' <<< "$SNAPSHOT")
  printf keep > "$target"
  [[ "$(retry_frame "$id" gemini)" == *" 409" && "$(cat "$target")" == keep ]]
  mv "$target" "$OUT_BASE.png"
  [[ "$(retry_frame "$id" gemini)" == *" 200" ]]
  wait_for_snapshot '.runs[0].providers[0].state == "complete"'
  [[ "$(cat "$OUT_BASE.png")" == keep && "$(base64 < "$target" | tr -d '\n')" == "$PNG_B64" ]]
}

@test "Resend on a run of a gallery-mode run-all starts a new run in its project with the edited prompt and the chosen providers, saved beside its images" {
  answer_provider_with "$GEMINI_IMAGE"
  # With no key, openai fails before it starts, as a run's provider can.
  unset OPENAI_API_KEY
  # The server inherits the environment of the run-all that starts it, as in use, and here that
  # run-all works in another folder than the run resent, which is named through a symlink on macOS
  # (/var is /private/var). The new run must record its folder spelled as the resent run did.
  cd "${BATS_TEST_TMPDIR}"
  run bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a harbour at noon" --output-base out/harbour --providers gemini
  assert_status 0
  cd out
  run bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a lighthouse at dusk" --output-base picture \
    --providers gemini,openai --gemini-extra "--aspect-ratio 16:9"
  assert_status 1
  # Runs that start in the same second can list in either order, so each run is found by its prompt
  # or its id.
  wait_for_snapshot '(.runs | length == 2) and any(.runs[]; .prompt == "a lighthouse at dusk" and .status == "done")'
  local first cwd
  first=$(jq -r '.runs[] | select(.prompt == "a lighthouse at dusk") | .id' <<< "$SNAPSHOT")
  cwd=$(jq -r --arg id "$first" '.runs[] | select(.id == $id) | .cwd' <<< "$SNAPSHOT")
  [[ "$cwd" == "$PWD" && "$(jq -r --arg id "$first" '.runs[] | select(.id == $id) | .resendable' <<< "$SNAPSHOT")" == true ]] || { echo "$SNAPSHOT"; return 1; }
  # A run the server did not start records no launch id.
  [[ "$(jq 'has("launch")' "$IMAGE_GALLERY_DIR/runs/$first/meta.json")" == false ]]
  local answer new
  answer=$(resend "$first" '{"prompt": "a lighthouse at dawn", "providers": ["gemini"]}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  [[ "$new" != "$first" ]]
  wait_for_snapshot "(.runs | length == 3) and any(.runs[]; .id == \"$new\" and .status == \"done\")"
  [[ "$(jq -r --arg id "$new" '.runs[] | select(.id == $id) | [.prompt, .cwd, ([.providers[].name] | join(",")), .providers[0].state] | @tsv' <<< "$SNAPSHOT")" == \
    "a lighthouse at dawn	$cwd	gemini	complete" ]] || { echo "$SNAPSHOT"; return 1; }
  local saved
  saved=$(jq -r --arg id "$new" '.runs[] | select(.id == $id) | .providers[0].image.path' <<< "$SNAPSHOT")
  [[ "$saved" =~ ^"$PWD"/image-[0-9]{8}-[0-9]{6}-gemini\.png$ && -f "$saved" ]] || { echo "saved: $saved"; ls -la; return 1; }
  # The server cannot know the umask the run it resends had, so the image is readable by this user only.
  [[ "$(stat -c %a "$saved" 2>/dev/null || stat -f %Lp "$saved")" == 600 ]] || { ls -la "$saved"; return 1; }
  [[ "$(ls | wc -l | tr -d ' ')" == 3 && -f picture-gemini.png ]] || { ls -la; return 1; }
  # The first run is as it was, and the resent request carried the run's own extra arguments.
  [[ "$(jq -r --arg id "$first" '.runs[] | select(.id == $id) | [.id, .prompt, ([.providers[].name] | join(","))] | @tsv' <<< "$SNAPSHOT")" == \
    "$first	a lighthouse at dusk	gemini,openai" ]] || { echo "$SNAPSHOT"; return 1; }
  grep -qF '"aspectRatio": "16:9"' "$MOCK_DIR/request.raw" || { cat "$MOCK_DIR/request.raw"; return 1; }
  [[ "$(cat "$MOCK_DIR/calls")" == 3 ]]
  [[ -z "$(grep -rIlF --devices=skip "$DUMMY_GEMINI_KEY" "$IMAGE_GALLERY_DIR")" && "$answer" != *"$DUMMY_GEMINI_KEY"* ]]
}

# record_arguments <run-id> <output base> [<mode> <input image>...] — adds to a run write_run wrote
# the arguments a gallery-mode run-all records: generate mode unless one is given.
record_arguments() {
  local meta="$IMAGE_GALLERY_DIR/runs/$1/meta.json" base="$2" mode="${3:-generate}"
  shift 2
  [[ $# -gt 0 ]] && shift
  jq --arg mode "$mode" --arg base "$base" \
    '. + {arguments: {mode: $mode, output_base: $base, input_images: $ARGS.positional,
                      extras: {gemini: "", openai: "", xai: "", openrouter: ""}}}' \
    "$meta" --args "$@" > "$meta.tmp"
  mv "$meta.tmp" "$meta"
}

# write_resendable_run <run-id> <cwd> <image> [<mode> <input image>...] — a finished run whose gemini
# saved image, with the arguments a gallery-mode run-all records: generate mode unless one is given.
write_resendable_run() {
  local id="$1" image="$3"
  write_run "$id" "$2" "gemini\tcomplete\t1000\tmodel-a\t$image\n" done
  shift 3
  record_arguments "$id" "${image%-gemini.png}" "$@"
}

@test "a run that did not record its arguments cannot be resent: the page is told so, and a resend is refused" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  printf 'png' > "$out/hero-gemini.png"
  write_run "$a" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 1'
  [[ "$(jq -r '.runs[0].resendable' <<< "$SNAPSHOT")" == false ]] || { echo "$SNAPSHOT"; return 1; }
  # Without the page's Origin a resend is refused before its body is read, as every button's post is.
  [[ "$(gallery_curl -w ' %{http_code}' -X POST -H 'Content-Type: application/json' --data-binary '{"prompt": "a kettle", "providers": ["gemini"]}' "/resend/$a")" == \
    '{"error": "wrong Origin header"} 403' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"]}')" == \
    "{\"error\": \"run $a did not record the arguments it was started with, so it cannot be resent\"} 409" ]]
  [[ ! -e "$IMAGE_GALLERY_DIR/resend-logs" && ! -e "$MOCK_DIR/calls" && "$(ls "$out")" == hero-gemini.png ]]
}

@test "a resend whose output path is taken, even by a dangling symlink, is refused and starts nothing" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 stamp answer
  printf 'png' > "$out/hero-gemini.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  start_gallery
  wait_for_snapshot '.runs[0].resendable'
  # The resend's base is stamped with the second it starts in; every second it could start in is taken.
  for stamp in $(python3 -I -c 'import time; [print(time.strftime("%Y%m%d-%H%M%S", time.localtime(time.time() + s))) for s in range(10)]'); do
    ln -s nowhere "$out/image-$stamp-gemini.png"
  done
  answer=$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"]}')
  [[ "$answer" =~ ^\{\"error\":\ \"$out/image-[0-9]{8}-[0-9]{6}-gemini\.png\ already\ exists,\ and\ nothing\ is\ overwritten\"\}\ 409$ ]] || {
    echo "answer: $answer"; return 1; }
  [[ ! -e "$IMAGE_GALLERY_DIR/resend-logs" && ! -e "$MOCK_DIR/calls" ]]
  [[ "$(snapshot | jq '.runs | length')" == 1 ]]
}

@test "a run shows the page the aspect ratio and size it recorded, and a resend runs with those the editor sends" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 answer new
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/plain-gemini.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  jq '.arguments += {aspect_ratio: "16:9", size: "2K"}' "$IMAGE_GALLERY_DIR/runs/$a/meta.json" > "$IMAGE_GALLERY_DIR/runs/$a/meta.tmp"
  mv "$IMAGE_GALLERY_DIR/runs/$a/meta.tmp" "$IMAGE_GALLERY_DIR/runs/$a/meta.json"
  write_resendable_run "$b" "$out" "$out/plain-gemini.png"
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  [[ "$(jq -c '[.runs[] | [.id, .aspect_ratio, .size]]' <<< "$SNAPSHOT")" == "[[\"$b\",null,null],[\"$a\",\"16:9\",\"2K\"]]" ]] || {
    echo "$SNAPSHOT"; return 1; }
  answer=$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": "21:9", "size": "4K"}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  wait_for_snapshot "(.runs[0].id == \"$new\") and (.runs[0].status == \"done\")"
  [[ "$(jq -c '[.runs[0].aspect_ratio, .runs[0].size]' <<< "$SNAPSHOT")" == '["21:9","4K"]' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ "$(sed '1,/^\r$/d' "$MOCK_DIR/request.raw" | jq -c '.generationConfig.imageConfig')" == '{"aspectRatio":"21:9","imageSize":"4K"}' ]] || {
    cat "$MOCK_DIR/request.raw"; return 1; }
  # A resend that names neither runs with neither, whatever the run recorded. Its base is stamped to
  # the second, so it starts in the next one.
  sleep 1
  answer=$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": null, "size": null}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  wait_for_snapshot "(.runs[0].id == \"$new\") and (.runs[0].status == \"done\")"
  [[ "$(jq -c '[.runs[0].aspect_ratio, .runs[0].size]' <<< "$SNAPSHOT")" == '[null,null]' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ "$(sed '1,/^\r$/d' "$MOCK_DIR/request.raw" | jq -c '.generationConfig.imageConfig')" == '{"aspectRatio":"1:1"}' ]] || {
    cat "$MOCK_DIR/request.raw"; return 1; }
}

@test "a run whose extras set its shape shows the page that shape, and the editor's choice replaces it for every provider" {
  answer_provider_with "$GEMINI_IMAGE"
  # Without keys xai and openai stop before any request, after run-all has recorded their extras, and
  # with no wait the run offers no retry for them.
  unset XAI_API_KEY GROK_API_KEY OPENAI_API_KEY
  export DISPLAY_PANE_RETRY_WAIT=0
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 answer new
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/plain-gemini.png"
  # A run the generate tool started before it took a size: its ratio is in gemini's and xai's extras.
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  jq '.arguments.extras = {gemini: "--aspect-ratio 16:9 --image-size 2K", xai: "--aspect-ratio 16:9 --resolution 2k",
                           openai: "--quality high --size 1536x1024", openrouter: ""}' \
    "$IMAGE_GALLERY_DIR/runs/$a/meta.json" > "$IMAGE_GALLERY_DIR/runs/$a/meta.tmp"
  mv "$IMAGE_GALLERY_DIR/runs/$a/meta.tmp" "$IMAGE_GALLERY_DIR/runs/$a/meta.json"
  # Extras that disagree on the ratio, and a size the editor does not offer, show neither.
  write_resendable_run "$b" "$out" "$out/plain-gemini.png"
  jq '.arguments.extras = {gemini: "--aspect-ratio 16:9 --image-size 512", xai: "--aspect-ratio 4:3", openai: "", openrouter: ""}' \
    "$IMAGE_GALLERY_DIR/runs/$b/meta.json" > "$IMAGE_GALLERY_DIR/runs/$b/meta.tmp"
  mv "$IMAGE_GALLERY_DIR/runs/$b/meta.tmp" "$IMAGE_GALLERY_DIR/runs/$b/meta.json"
  start_gallery
  wait_for_snapshot '.runs | length == 2'
  [[ "$(jq -c '[.runs[] | [.id, .aspect_ratio, .size]]' <<< "$SNAPSHOT")" == "[[\"$b\",null,null],[\"$a\",\"16:9\",\"2K\"]]" ]] || {
    echo "$SNAPSHOT"; return 1; }
  # The editor sends a ratio, and the default for the size it showed: the extras' ratio and size flags
  # go, openai's --size with them, and the rest of the extras stay.
  answer=$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini", "xai", "openai"], "aspect_ratio": "1:1", "size": null}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  wait_for_snapshot "(.runs[0].id == \"$new\") and (.runs[0].status == \"done\")"
  [[ "$(jq -c '.arguments.extras' "$IMAGE_GALLERY_DIR/runs/$new/meta.json")" == \
    '{"gemini":"","openai":"--quality high","xai":"","openrouter":""}' ]] || { cat "$IMAGE_GALLERY_DIR/runs/$new/meta.json"; return 1; }
  [[ "$(sed '1,/^\r$/d' "$MOCK_DIR/request.raw" | jq -c '.generationConfig.imageConfig')" == '{"aspectRatio":"1:1"}' ]] || {
    cat "$MOCK_DIR/request.raw"; return 1; }
  # The default for a shape the editor did not show leaves the extras as they were.
  sleep 1
  answer=$(resend "$b" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": null, "size": null}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  wait_for_snapshot "(.runs[0].id == \"$new\") and (.runs[0].status == \"done\")"
  [[ "$(sed '1,/^\r$/d' "$MOCK_DIR/request.raw" | jq -c '.generationConfig.imageConfig')" == '{"aspectRatio":"16:9","imageSize":"512"}' ]] || {
    cat "$MOCK_DIR/request.raw"; return 1; }
}

@test "a resend is refused for an unknown provider, none, a blank prompt, a working folder or input image that is gone" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 \
    c=20261125T100200Z-00000000c3
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/sketch.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  write_resendable_run "$b" "${BATS_TEST_TMPDIR}/gone" "$out/hero-gemini.png"
  write_resendable_run "$c" "$out" "$out/hero-gemini.png" edit "$out/sketch.png" "$out/erased.png"
  start_gallery
  wait_for_snapshot '[.runs[].resendable] == [true, true, true]'
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini", "dalle"]}')" == \
    '{"error": "unknown provider \"dalle\"; choose from gemini, openai, xai, openrouter"} 400' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": []}')" == '{"error": "choose at least one provider"} 400' ]]
  [[ "$(resend "$a" '{"prompt": " \n ", "providers": ["gemini"]}')" == '{"error": "the prompt is blank"} 400' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": "0:1", "size": null}')" == \
    '{"error": "the aspect ratio must be W:H with sides above zero, such as 16:9, got \"0:1\""} 400' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": "16x9", "size": null}')" == \
    '{"error": "the aspect ratio must be W:H with sides above zero, such as 16:9, got \"16x9\""} 400' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": "16:9\n", "size": null}')" == \
    '{"error": "the aspect ratio must be W:H with sides above zero, such as 16:9, got \"16:9\\n\""} 400' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "aspect_ratio": null, "size": "3K"}')" == \
    '{"error": "the size must be 1K, 2K, 4K, got \"3K\""} 400' ]]
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"], "quality": "high"}')" == \
    '{"error": "the body must be an object with prompt and providers, and aspect_ratio and size if any, got {\"prompt\": \"a kettle\", \"providers\": [\"gemini\"], \"quality\": \"high\"}"} 400' ]]
  [[ "$(resend "$b" '{"prompt": "a kettle", "providers": ["gemini"]}')" == \
    "{\"error\": \"run $b's working folder ${BATS_TEST_TMPDIR}/gone is gone\"} 409" ]]
  [[ "$(resend "$c" '{"prompt": "a kettle", "providers": ["gemini"]}')" == \
    "{\"error\": \"run $c's input image $out/erased.png is gone\"} 409" ]]
  [[ ! -e "$IMAGE_GALLERY_DIR/resend-logs" && ! -e "$MOCK_DIR/calls" ]]
  [[ "$(snapshot | jq '.runs | length')" == 3 ]]
}

@test "a resent run-all that exits before it starts a run is answered with its exit status and last lines, keys hidden" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  printf 'png' > "$out/hero-gemini.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  start_gallery
  wait_for_snapshot '.runs[0].resendable'
  # The server finds bash on its PATH when it starts the run; this one fails at once, printing the key.
  printf '#!/bin/sh\necho "using key $GEMINI_API_KEY" >&2\necho "no run today" >&2\nexit 3\n' > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"]}')" == \
    '{"error": "run-all.sh exited 3 before it started a run: using key [GEMINI_API_KEY]\nno run today"} 502' ]]
  rm "$MOCK_DIR/bash"
  [[ "$(snapshot | jq '.runs | length')" == 1 ]]
}

@test "a resend answers with the run it started, though newer runs record the output base it saves to" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 n=0 stamp answer new
  printf 'png' > "$out/hero-gemini.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  # The resend's base is stamped with the second it starts in. Each base it could get in the next ten
  # seconds is recorded by a run whose id sorts after any run it starts.
  for stamp in $(python3 -I -c 'import time; [print(time.strftime("%Y%m%d-%H%M%S", time.localtime(time.time() + s))) for s in range(10)]'); do
    write_run "20991231T23590${n}Z-00000000f${n}" "$out" 'gemini\terror\t\tmodel-a\t\n' done
    record_arguments "20991231T23590${n}Z-00000000f${n}" "$out/image-$stamp"
    n=$((n + 1))
  done
  start_gallery
  wait_for_snapshot '.runs | length == 11'
  answer=$(resend "$a" '{"prompt": "a teapot", "providers": ["gemini"]}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  [[ "$(jq -r '[.prompt, (.launch | test("^[0-9a-f]{16}$"))] | @tsv' "$IMAGE_GALLERY_DIR/runs/$new/meta.json")" == $'a teapot\ttrue' ]] || {
    cat "$IMAGE_GALLERY_DIR/runs/$new/meta.json"; return 1; }
  # Once the run is done, its run-all has made its last call to the server, so teardown stops the only one.
  wait_for_snapshot "any(.runs[]; .id == \"$new\" and .status == \"done\")"
}

@test "a resent run-all that starts no run within 15 s is answered 202 with its launch id, and its run shows once it starts" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash answer launch new
  printf 'png' > "$out/hero-gemini.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  start_gallery
  wait_for_snapshot '.runs[0].resendable'
  # The server finds bash on its PATH when it starts the run; this one holds run-all.sh back until the
  # test lets it go, or gives up once the test's folder is gone, and runs every other script at once.
  real_bash=$(command -v bash)
  printf '#!/bin/sh\ncase "$1" in */run-all.sh)\n  while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n  [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  answer=$(gallery_curl --max-time 30 -w ' %{http_code}' -X POST -H "$(origin)" -H 'Content-Type: application/json' \
    --data-binary '{"prompt": "a teapot", "providers": ["gemini"]}' "/resend/$a")
  [[ "$answer" =~ ^\{\"pending\":\ true,\ \"launch\":\ \"([0-9a-f]{16})\"\}\ 202$ ]] || { echo "answer: $answer"; return 1; }
  launch=${BASH_REMATCH[1]}
  touch "$MOCK_DIR/go"
  wait_for_snapshot '(.runs | length == 2) and .runs[0].status == "done"'
  new=$(jq -r '.runs[0].id' <<< "$SNAPSHOT")
  [[ "$(jq -r '[.prompt, .launch] | @tsv' "$IMAGE_GALLERY_DIR/runs/$new/meta.json")" == "a teapot	$launch" ]] || {
    cat "$IMAGE_GALLERY_DIR/runs/$new/meta.json"; return 1; }
  rm "$MOCK_DIR/bash"
}

@test "a resend keeps the newest 50 logs in resend-logs, its own among them" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 logs="$IMAGE_GALLERY_DIR/resend-logs" n
  printf 'png' > "$out/hero-gemini.png"
  write_resendable_run "$a" "$out" "$out/hero-gemini.png"
  mkdir -p "$logs"
  for n in $(seq 10 59); do
    : > "$logs/20000101-0000$n-00000000.log"
  done
  start_gallery
  wait_for_snapshot '.runs[0].resendable'
  printf '#!/bin/sh\necho "no run today" >&2\nexit 3\n' > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  [[ "$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"]}')" == \
    '{"error": "run-all.sh exited 3 before it started a run: no run today"} 502' ]]
  rm "$MOCK_DIR/bash"
  [[ "$(ls "$logs" | wc -l | tr -d ' ')" == 50 && ! -e "$logs/20000101-000010-00000000.log" ]] || { ls "$logs"; return 1; }
  [[ "$(cat "$(ls -d "$logs"/* | tail -1)")" == "no run today" ]] || { ls "$logs"; return 1; }
}

@test "a run whose providers all failed can be resent, saving in the folder of its output base" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  mkdir "$out/art"
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/art/hero"
  start_gallery
  wait_for_snapshot '.runs[0].resendable'
  local answer new saved
  answer=$(resend "$a" '{"prompt": "a kettle", "providers": ["gemini"]}')
  [[ "$answer" =~ ^\{\"run\":\ \"([0-9]{8}T[0-9]{6}Z-[0-9a-f]{10})\"\}\ 200$ ]] || { echo "answer: $answer"; return 1; }
  new=${BASH_REMATCH[1]}
  wait_for_snapshot "(.runs[0].id == \"$new\") and (.runs[0].status == \"done\")"
  saved=$(jq -r '.runs[0].providers[0].image.path' <<< "$SNAPSHOT")
  [[ "$saved" =~ ^"$out"/art/image-[0-9]{8}-[0-9]{6}-gemini\.png$ && -f "$saved" ]] || { echo "saved: $saved"; ls -laR "$out"; return 1; }
}

# retry_frame <run-id> <provider> — POSTs a failed frame's Retry the way its button does, printing the
# answer and then its status. The server answers a retry it starts only once the run's status log grows,
# which a test that holds the provider back allows only after its own checks, so the wait is 30 seconds.
retry_frame() {
  gallery_curl --max-time 30 -w ' %{http_code}' -X POST -H "$(origin)" "/retry/$1/$2"
}

@test "a failed frame offers Retry only once its run has ended with no frame at work and recorded its arguments, and the server refuses any other" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 \
    c=20261125T100200Z-00000000c3 d=20261125T100300Z-00000000d4
  printf 'png' > "$out/hero-openai.png"
  # a ended with gemini failed and openai done; b the same, but recorded no arguments.
  write_run "$a" "$out" "gemini\terror\t\tmodel-a\t\nopenai\tcomplete\t1000\tmodel-b\t$out/hero-openai.png\n" done
  record_arguments "$a" "$out/hero"
  write_run "$b" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  # c is still at work, held by a live process; d stopped with openai at work, its process gone.
  write_run "$c" "$out" 'gemini\terror\t\tmodel-a\t\nopenai\tquerying\t\tmodel-b\t\n'
  record_arguments "$c" "$out/held"
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$IMAGE_GALLERY_DIR/runs/$c/active/run-all.$HOLDER_PID"
  write_run "$d" "$out" 'gemini\terror\t\tmodel-a\t\nopenai\tquerying\t\tmodel-b\t\n'
  record_arguments "$d" "$out/stopped"
  start_gallery
  wait_for_snapshot '(.runs | length == 4) and .runs[1].status == "live"'
  [[ "$(jq -c '[.runs[] | [.status, [.providers[] | .name, .retryable]]]' <<< "$SNAPSHOT")" == \
    '[["interrupted",["gemini",false,"openai",false]],["live",["gemini",false,"openai",false]],["done",["gemini",false]],["done",["gemini",true,"openai",false]]]' ]] || {
    echo "$SNAPSHOT"; return 1; }
  [[ "$(retry_frame "$b" gemini)" == \
    "{\"error\": \"run $b did not record the arguments it was started with, so its frames cannot be retried\"} 409" ]]
  [[ "$(retry_frame "$c" gemini)" == "{\"error\": \"run $c is still generating\"} 409" ]]
  [[ "$(retry_frame "$d" gemini)" == \
    "{\"error\": \"run $d stopped while its openai frame was at work, so its frames cannot be retried\"} 409" ]]
  [[ "$(retry_frame "$a" openai)" == "{\"error\": \"run $a's openai frame did not fail, so there is nothing to retry\"} 409" ]]
  [[ "$(retry_frame "$a" xai)" == "{\"error\": \"run $a has no xai frame\"} 404" ]]
  [[ "$(retry_frame 20261125T100400Z-00000000e5 gemini)" == '{"error": "no run 20261125T100400Z-00000000e5"} 404' ]]
  # f failed and ended, but a record after its error does not parse, so how its frames ended is unknown.
  local f=20261125T100500Z-00000000f6
  write_run "$f" "$out" 'gemini\terror\t\tmodel-a\t\ngemini\tcomplete\t1000\n' done
  record_arguments "$f" "$out/unreadable"
  wait_for_snapshot ".runs[0].id == \"$f\""
  [[ "$(jq -c '.runs[0] | [.problem, .providers[0].retryable]' <<< "$SNAPSHOT")" == \
    '["unreadable status log: status line 2 has 3 fields, not 5",false]' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ "$(retry_frame "$f" gemini)" == \
    "{\"error\": \"run $f's status log is unreadable (status line 2 has 3 fields, not 5), so how its frames ended is unknown\"} 409" ]]
  [[ ! -e "$IMAGE_GALLERY_DIR/resend-logs" && ! -e "$MOCK_DIR/calls" && ! -e "$out/hero-gemini.png" && ! -e "$out/unreadable-gemini.png" ]]
}

@test "a failed frame's Retry runs its provider again in the same run, saving where the run meant to, and a second failure shows with no run-level offer" {
  answer_provider_with "$GEMINI_REFUSAL" "$GEMINI_REFUSAL" "$GEMINI_IMAGE"
  start_gallery
  connect_page
  DISPLAY_PANE_RETRY_WAIT=0 run_all_gemini
  assert_status 1
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].retryable'
  local id answer
  id=$(jq -r '.runs[0].id' <<< "$SNAPSHOT")
  [[ ! -e "${OUT_BASE}-gemini.png" ]]
  answer=$(retry_frame "$id" gemini)
  [[ "$answer" == "{\"run\": \"$id\"} 200" ]] || { echo "answer: $answer"; return 1; }
  # It fails again. The page is connected, yet the run ends at once with the frame's new error and no
  # offer: the frame's own Retry is the way back.
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].round == 1'
  [[ "$(jq -r '[(.runs | length), .runs[0].retry, (.runs[0].providers[0] | .state, .retryable, .error)] | @tsv' <<< "$SNAPSHOT")" == \
    $'1\t\terror\ttrue\tNo image data in response. Model said: no picture today' ]] || { echo "$SNAPSHOT"; return 1; }
  answer=$(retry_frame "$id" gemini)
  [[ "$answer" == "{\"run\": \"$id\"} 200" ]] || { echo "answer: $answer"; return 1; }
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  [[ "$(jq -r '[(.runs | length), .runs[0].id, (.runs[0].providers[0] | .round, .image.path, .retryable)] | @tsv' <<< "$SNAPSHOT")" == \
    "1	$id	2	${OUT_BASE}-gemini.png	false" ]] || { echo "$SNAPSHOT"; return 1; }
  # The image is the provider's, saved readable by this user only, as a resend saves its images.
  [[ "$(base64 < "${OUT_BASE}-gemini.png" | tr -d '\n')" == "$PNG_B64" ]]
  [[ "$(ls -l "${OUT_BASE}-gemini.png" | cut -c1-10)" == "-rw-------" ]]
  [[ "$(cat "$MOCK_DIR/calls")" == 3 ]]
}

@test "a failed frame's Retry asks its provider for the aspect ratio and size tier its run recorded" {
  answer_provider_with "$GEMINI_REFUSAL" "$GEMINI_IMAGE"
  start_gallery
  connect_page
  DISPLAY_PANE_RETRY_WAIT=0 run bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a lighthouse at dusk" \
    --output-base "$OUT_BASE" --providers gemini --aspect-ratio 16:9 --size 2K
  assert_status 1
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].retryable'
  local id answer
  id=$(jq -r '.runs[0].id' <<< "$SNAPSHOT")
  rm "$MOCK_DIR/request.raw"
  answer=$(retry_frame "$id" gemini)
  [[ "$answer" == "{\"run\": \"$id\"} 200" ]] || { echo "answer: $answer"; return 1; }
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  [[ "$(sed '1,/^\r$/d' "$MOCK_DIR/request.raw" | jq -c '.generationConfig.imageConfig')" == '{"aspectRatio":"16:9","imageSize":"2K"}' ]] || {
    cat "$MOCK_DIR/request.raw"; return 1; }
}

@test "a failed frame's Retry is refused, starting nothing, while anything is at the path its image would take, a dangling symlink too" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  ln -s nowhere "$out/hero-gemini.png"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  [[ "$(retry_frame "$a" gemini)" == "{\"error\": \"$out/hero-gemini.png already exists, and nothing is overwritten\"} 409" ]]
  [[ ! -e "$IMAGE_GALLERY_DIR/resend-logs" && ! -e "$MOCK_DIR/calls" && "$(readlink "$out/hero-gemini.png")" == nowhere ]]
  [[ "$(cat "$IMAGE_GALLERY_DIR/runs/$a/status")" == "$(printf 'gemini\terror\t\tmodel-a\t')" && -e "$IMAGE_GALLERY_DIR/runs/$a/.done" ]]
}

@test "a frame's Retry refused for a file at its image's path leaves its run's status log as it was, a cut-off last record too" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 before
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\ngemini\tcompl' done
  record_arguments "$a" "$out/hero"
  printf 'png' > "$out/hero-gemini.png"
  before=$(od -c "$IMAGE_GALLERY_DIR/runs/$a/status")
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  [[ "$(retry_frame "$a" gemini)" == "{\"error\": \"$out/hero-gemini.png already exists, and nothing is overwritten\"} 409" ]]
  [[ "$(od -c "$IMAGE_GALLERY_DIR/runs/$a/status")" == "$before" ]] || { od -c "$IMAGE_GALLERY_DIR/runs/$a/status"; return 1; }
  [[ ! -e "$MOCK_DIR/calls" && "$(cat "$out/hero-gemini.png")" == png ]]
}

@test "while a frame's Retry is starting, a second click and a delete of its run are refused, so the provider is paid once" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash i first
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds bash on its PATH; this one holds run-all.sh back until the test lets it go, or gives
  # up once the test's folder is gone, so the second click lands before the first run-all holds the run.
  real_bash=$(command -v bash)
  printf '#!/bin/sh\ncase "$1" in */run-all.sh)\n  while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n  [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  retry_frame "$a" gemini > "$MOCK_DIR/first.answer" &
  first=$!
  for i in $(seq 1 50); do
    [[ -n "$(ls "$IMAGE_GALLERY_DIR/resend-logs" 2>/dev/null)" ]] && break
    sleep 0.1
  done
  # The server holds the run for the run-all it started before that run-all holds it itself.
  [[ "$(retry_frame "$a" gemini)" == "{\"error\": \"run $a is still generating\"} 409" ]]
  # Nor can the run be deleted before its run-all holds it.
  [[ "$(delete_runs "{\"runs\": {\"$a\": []}}")" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"error\": \"run $a is still generating\"}], \"error\": \"run $a is still generating\"} 409" ]]
  touch "$MOCK_DIR/go"
  wait "$first"
  [[ "$(cat "$MOCK_DIR/first.answer")" == "{\"run\": \"$a\"} 200" ]] || { cat "$MOCK_DIR/first.answer"; return 1; }
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  rm "$MOCK_DIR/bash"
  [[ "$(cat "$MOCK_DIR/calls")" == 1 && -f "$out/hero-gemini.png" ]]
  [[ "$(ls "$IMAGE_GALLERY_DIR/resend-logs" | wc -l | tr -d ' ')" == 1 ]]
}

@test "while a frame's Retry is starting with its run's token gone, the server's claim on the output base refuses a second click and a delete" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash i first active
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  active="$IMAGE_GALLERY_DIR/runs/$a/active"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds bash on its PATH; this one holds run-all.sh back until the test lets it go, or gives
  # up once the test's folder is gone.
  real_bash=$(command -v bash)
  printf '#!/bin/sh\ncase "$1" in */run-all.sh)\n  while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n  [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  retry_frame "$a" gemini > "$MOCK_DIR/first.answer" &
  first=$!
  for i in $(seq 1 50); do
    [[ -n "$(ls "$active")" ]] && break
    sleep 0.1
  done
  # Without the token that holds the run for the retry, as when ps cannot confirm its holder, only the
  # server's claim on the run's output base keeps the run.
  rm "$active"/run-all.*
  [[ "$(retry_frame "$a" gemini)" == \
    "{\"error\": \"a run saving to $out/hero-<provider>.png is already starting; try again in a second\"} 409" ]]
  [[ "$(delete_runs "{\"runs\": {\"$a\": []}}")" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"error\": \"run $a is starting a retry\"}], \"error\": \"run $a is starting a retry\"} 409" ]]
  touch "$MOCK_DIR/go"
  wait "$first"
  [[ "$(cat "$MOCK_DIR/first.answer")" == "{\"run\": \"$a\"} 200" ]] || { cat "$MOCK_DIR/first.answer"; return 1; }
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  rm "$MOCK_DIR/bash"
  [[ "$(cat "$MOCK_DIR/calls")" == 1 && -f "$out/hero-gemini.png" ]]
}

# write_finished_run <run-id> — writes a finished run by hand, quickly, for tests that need many runs.
write_finished_run() {
  local dir="$IMAGE_GALLERY_DIR/runs/$1"
  mkdir -p "$dir/active"
  printf '{"prompt": "a kettle", "cwd": "/work/alpha", "started_at": "2026-11-25T10:00:00Z", "providers": ["gemini"]}' > "$dir/meta.json"
  printf 'gemini\tcomplete\t1000\tmodel-a\t/tmp/a.png\n' > "$dir/status"
  touch "$dir/.done"
}

@test "a frame's Retry starting in the oldest run the gallery keeps, with its run's token gone, keeps the run once a newer run pushes it past 200" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash i first active
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  active="$IMAGE_GALLERY_DIR/runs/$a/active"
  for i in $(seq 1 199); do
    write_finished_run "$(printf '20261126T%06dZ-%010x' "$i" "$i")"
  done
  start_gallery
  wait_for_snapshot '(.runs | length == 200) and .runs[199].providers[0].retryable'
  # The server finds bash on its PATH; this one holds run-all.sh back until the test lets it go, or gives
  # up once the test's folder is gone.
  real_bash=$(command -v bash)
  printf '#!/bin/sh\ncase "$1" in */run-all.sh)\n  while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n  [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  retry_frame "$a" gemini > "$MOCK_DIR/first.answer" &
  first=$!
  for i in $(seq 1 50); do
    [[ -n "$(ls "$active")" ]] && break
    sleep 0.1
  done
  # Without the token that holds the run for the retry, as when ps cannot confirm its holder, only the
  # server's claim on the run's output base keeps the run.
  rm "$active"/run-all.*
  write_finished_run 20261126T000200Z-00000000c8
  wait_for_snapshot '.runs | length == 201'
  [[ -f "$IMAGE_GALLERY_DIR/runs/$a/meta.json" ]]
  touch "$MOCK_DIR/go"
  wait "$first"
  [[ "$(cat "$MOCK_DIR/first.answer")" == "{\"run\": \"$a\"} 200" ]] || { cat "$MOCK_DIR/first.answer"; return 1; }
  for i in $(seq 1 50); do
    [[ -f "$out/hero-gemini.png" ]] && break
    sleep 0.1
  done
  rm "$MOCK_DIR/bash"
  [[ "$(cat "$MOCK_DIR/calls")" == 1 && -f "$out/hero-gemini.png" ]]
}

@test "a frame's Retry finishes its run though processes killed before they let go of it left their tokens" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 dead active
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  active="$IMAGE_GALLERY_DIR/runs/$a/active"
  # A run-all killed outright, whose pid no process has now, and a token whose pid a later process took.
  sleep 0 &
  dead=$!
  wait "$dead"
  printf 'Thu Nov 26 10:00:00 2026\n' > "$active/run-all.$dead"
  sleep 60 &
  HOLDER_PID=$!
  printf 'Thu Jan  1 00:00:00 1970\n' > "$active/gemini.$HOLDER_PID"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  [[ "$(retry_frame "$a" gemini)" == "{\"run\": \"$a\"} 200" ]]
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  [[ -z "$(ls -A "$active")" ]] || { ls -la "$active"; return 1; }
}

@test "a frame's Retry drops a record cut off at the end of its run's status log before the retry adds its own, so every run still parses" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 answer
  printf 'png' > "$out/hero-openai.png"
  # The log ends in a record cut off part way, as a run-all killed in the middle of one leaves it, which
  # no reader counts.
  write_run "$a" "$out" "gemini\terror\t\tmodel-a\t\nopenai\tcomplete\t1000\tmodel-b\t$out/hero-openai.png\ngemini\tcompl" done
  record_arguments "$a" "$out/hero"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  [[ "$(retry_frame "$a" gemini)" == "{\"run\": \"$a\"} 200" ]]
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  [[ "$(jq -c '.runs[0] | [.problem, .providers[0].image.path]' <<< "$SNAPSHOT")" == "[null,\"$out/hero-gemini.png\"]" ]] || {
    echo "$SNAPSHOT"; return 1; }
  # A frame's delete reads every run in the gallery, so it deletes nothing while one does not parse.
  answer=$(delete_frame "$a" openai "[\"$out/hero-openai.png\"]")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"provider\": \"openai\", \"removed\": [\"$out/hero-openai.png\"], \"missing\": [], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
}

@test "readying a whole status log for a frame's delete or Retry keeps a record a provider appends as the server reads it" {
  local dir="$IMAGE_GALLERY_DIR/runs/20261125T100000Z-00000000a1"
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\terror\t\tmodel-a\t\nopenai\tquerying\t\tmodel-b\t\n'
  # The record lands just after the server reads the log, which ends in a whole record.
  run python3 -I "${PLUGIN_ROOT}/tests/gallery_race.py" "$GALLERY_PY" trim-as-a-record-lands "$dir" \
    $'openai\tcomplete\t1000\tmodel-b\t/work/alpha/hero-openai.png\n'
  assert_status 0
  cmp "$dir/status" <(printf 'gemini\terror\t\tmodel-a\t\nopenai\tquerying\t\tmodel-b\t\nopenai\tcomplete\t1000\tmodel-b\t/work/alpha/hero-openai.png\n') || {
    od -c "$dir/status"; return 1; }
}

@test "readying a status log that ends in a cut-off record drops only the bytes the server read, not a record appended since" {
  local dir="$IMAGE_GALLERY_DIR/runs/20261125T100000Z-00000000a1"
  write_run 20261125T100000Z-00000000a1 /work/alpha 'gemini\terror\t\tmodel-a\t\nopenai\tcompl'
  # The record lands just after the server reads the log. It runs on from the cut-off record, so the log
  # no longer parses, but the record that names the image stays.
  run python3 -I "${PLUGIN_ROOT}/tests/gallery_race.py" "$GALLERY_PY" trim-as-a-record-lands "$dir" \
    $'xai\tcomplete\t1000\tmodel-c\t/work/alpha/hero-xai.png\n'
  assert_status 0
  cmp "$dir/status" <(printf 'gemini\terror\t\tmodel-a\t\nopenai\tcomplxai\tcomplete\t1000\tmodel-c\t/work/alpha/hero-xai.png\n') || {
    od -c "$dir/status"; return 1; }
}

@test "a frame's Retry still starting holds its run when another server replaces the one that started it, so the provider is paid once" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash i first
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  serve_other_version
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds bash on its PATH; this one holds run-all.sh back until the test lets it go, or gives
  # up once the test's folder is gone, so the server is replaced before run-all holds the run itself.
  real_bash=$(command -v bash)
  printf '#!/bin/sh\ncase "$1" in */run-all.sh)\n  while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n  [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  retry_frame "$a" gemini > "$MOCK_DIR/first.answer" &
  first=$!
  for i in $(seq 1 50); do
    [[ -n "$(ls "$IMAGE_GALLERY_DIR/resend-logs" 2>/dev/null)" ]] && break
    sleep 0.1
  done
  # A run of this plugin's version replaces the server that started the retry, and with it what that
  # server remembered of it.
  start_gallery
  [[ "$(server_field version)" == "$(jq -r .version "${PLUGIN_ROOT}/.claude-plugin/plugin.json")" ]]
  [[ "$(retry_frame "$a" gemini)" == "{\"error\": \"run $a is still generating\"} 409" ]]
  [[ "$(delete_runs "{\"runs\": {\"$a\": []}}")" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"error\": \"run $a is still generating\"}], \"error\": \"run $a is still generating\"} 409" ]]
  touch "$MOCK_DIR/go"
  # The first click's server stopped before it could answer.
  wait "$first" || true
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  rm "$MOCK_DIR/bash"
  [[ "$(cat "$MOCK_DIR/calls")" == 1 && -f "$out/hero-gemini.png" ]]
}

@test "a frame's Retry whose run-all cannot read its own start time keeps the server's hold, so a server that replaced the one that started it refuses a second click" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash real_ps i first answer
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  serve_other_version
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds bash and ps on its PATH. This bash marks run-all.sh, whose ps then fails while each
  # server's still answers, and holds gemini.sh back until the test lets it go, or gives up once the
  # test's folder is gone, so no record of the retry lands.
  real_bash=$(command -v bash)
  real_ps=$(command -v ps)
  printf '#!/bin/sh\ncase "$1" in\n  */run-all.sh) export RUN_ALL_PS_FAILS=1 ;;\n  */gemini.sh)\n    while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n    [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  printf '#!/bin/sh\n[ -z "${RUN_ALL_PS_FAILS:-}" ] || exit 1\nexec %q "$@"\n' "$real_ps" > "$MOCK_DIR/ps"
  chmod +x "$MOCK_DIR/bash" "$MOCK_DIR/ps"
  retry_frame "$a" gemini > "$MOCK_DIR/first.answer" &
  first=$!
  # run-all removes .done once it has taken its token for the run.
  for i in $(seq 1 50); do
    [[ -e "$IMAGE_GALLERY_DIR/runs/$a/.done" ]] || break
    sleep 0.1
  done
  [[ ! -e "$IMAGE_GALLERY_DIR/runs/$a/.done" ]]
  # A run of this plugin's version replaces the server that started the retry, and with it that server's
  # claim on the run's output base.
  start_gallery
  [[ "$(server_field version)" == "$(jq -r .version "${PLUGIN_ROOT}/.claude-plugin/plugin.json")" ]]
  answer=$(retry_frame "$a" gemini) || true
  [[ "$answer" == "{\"error\": \"run $a is still generating\"} 409" ]] || {
    echo "$answer"; head "$IMAGE_GALLERY_DIR/runs/$a/active"/*; return 1; }
  touch "$MOCK_DIR/go"
  # The first click's server stopped before it could answer.
  wait "$first" || true
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  rm "$MOCK_DIR/bash" "$MOCK_DIR/ps"
  [[ "$(cat "$MOCK_DIR/calls")" == 1 && -f "$out/hero-gemini.png" ]]
}

@test "a frame's Retry the server cannot hold its run for, as when ps fails, stops before the provider is paid and says why" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 answer i before
  # The log ends in a record cut off part way, which a retry that starts drops and a refused one keeps.
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\ngemini\tcompl' done
  record_arguments "$a" "$out/hero"
  before=$(od -c "$IMAGE_GALLERY_DIR/runs/$a/status")
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds ps on its PATH; this one fails, so the server cannot read when the run-all it
  # started began, which the token holding the run must say.
  printf '#!/bin/sh\nexit 1\n' > "$MOCK_DIR/ps"
  chmod +x "$MOCK_DIR/ps"
  answer=$(retry_frame "$a" gemini)
  rm "$MOCK_DIR/ps"
  [[ "$answer" == "{\"error\": \"could not hold run $a for its retry (ps could not say when the retry's run-all.sh started), so the retry stopped before it called the provider\"} 500" ]] || {
    echo "$answer"; return 1; }
  [[ ! -e "$MOCK_DIR/calls" && ! -e "$out/hero-gemini.png" && -e "$IMAGE_GALLERY_DIR/runs/$a/.done" ]]
  [[ -z "$(ls -A "$IMAGE_GALLERY_DIR/runs/$a/active")" ]] || { ls -la "$IMAGE_GALLERY_DIR/runs/$a/active"; return 1; }
  [[ "$(od -c "$IMAGE_GALLERY_DIR/runs/$a/status")" == "$before" ]] || { od -c "$IMAGE_GALLERY_DIR/runs/$a/status"; return 1; }
  # Clicked again once the stopped run-all has exited, the retry runs and pays the provider once.
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].retryable'
  for i in $(seq 1 50); do
    answer=$(retry_frame "$a" gemini)
    [[ "$answer" == *"is already starting; try again in a second"* ]] || break
    sleep 0.1
  done
  [[ "$answer" == "{\"run\": \"$a\"} 200" ]] || { echo "$answer"; return 1; }
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  [[ "$(cat "$MOCK_DIR/calls")" == 1 && -f "$out/hero-gemini.png" ]]
}

@test "a frame's Retry whose run-all exits before it continues the run is answered 502, and the frame offers Retry again" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  real_bash=$(command -v bash)
  export PATH="$MOCK_DIR:$PATH"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds bash on its PATH; this one runs run-all.sh for a second, long enough for the server
  # to read the run while it is held, and then exits as a run-all that fails before the run does.
  printf '#!/bin/sh\ncase "$1" in */run-all.sh) sleep 1; exit 1 ;; esac\nexec %q "$@"\n' "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  local answer
  answer=$(retry_frame "$a" gemini)
  [[ "$answer" == '{"error": "run-all.sh exited 1 before it started a run: it printed nothing"} 502' ]] || { echo "$answer"; return 1; }
  rm "$MOCK_DIR/bash"
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].retryable'
}

@test "Delete run removes the image a frame's Retry saved, which the run's records name" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 answer
  printf 'png' > "$out/hero-openai.png"
  write_run "$a" "$out" "gemini\terror\t\tmodel-a\t\nopenai\tcomplete\t1000\tmodel-b\t$out/hero-openai.png\n" done
  record_arguments "$a" "$out/hero"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  [[ "$(retry_frame "$a" gemini)" == "{\"run\": \"$a\"} 200" ]]
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  [[ "$(jq -c '[.runs[0].files[] | [.path, .kept]]' <<< "$SNAPSHOT")" == \
    "[[\"$out/hero-gemini.png\",null],[\"$out/hero-openai.png\",null]]" ]] || { echo "$SNAPSHOT"; return 1; }
  answer=$(delete_runs "$(listing "$a")")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [\"$out/hero-gemini.png\", \"$out/hero-openai.png\"], \"missing\": [], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ -z "$(ls "$out")" && ! -e "$IMAGE_GALLERY_DIR/runs/$a" ]]
}

@test "run-all --gallery-run stops before any provider runs when the run is not in the gallery or the display is not the gallery" {
  answer_provider_with "$GEMINI_IMAGE"
  local id=20261125T100000Z-00000000a1
  run bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a kettle" --output-base "$OUT_BASE" --providers gemini --gallery-run "$id"
  assert_status 1
  [[ "$output" == "image gallery: there is no run $id in $IMAGE_GALLERY_DIR/runs to continue" ]] || { echo "$output"; return 1; }
  IMAGE_DISPLAY=none run bash "${SCRIPTS}/run-all.sh" --mode generate --prompt "a kettle" --output-base "$OUT_BASE" --providers gemini --gallery-run "$id"
  assert_status 1
  [[ "$output" == "Error: --gallery-run needs the gallery display, and this run's is none" ]] || { echo "$output"; return 1; }
  [[ ! -e "$MOCK_DIR/calls" && ! -e "${OUT_BASE}-gemini.png" ]]
}

# delete_frame <run-id> <provider> <paths> — POSTs a frame's delete the way the page's dialog does,
# with the paths the dialog listed as a JSON array, printing the answer and then its status.
delete_frame() {
  gallery_curl -w ' %{http_code}' -X POST -H "$(origin)" -H 'Content-Type: application/json' --data-binary "{\"paths\": $3}" "/delete/$1/$2"
}

@test "deleting a frame of a finished run deletes its image file and records the frame as deleted, which a restarted server still shows" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 answer
  printf 'png' > "$out/hero-gemini.png"
  printf 'png' > "$out/hero-openai.png"
  # The log ends in a record cut off part way, as a writer killed in the middle of one leaves it, which
  # no reader counts.
  write_run "$a" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/hero-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out/hero-openai.png\nopenai\tcompl" done
  start_gallery
  wait_for_snapshot '.runs | length == 1'
  answer=$(delete_frame "$a" gemini "[\"$out/hero-gemini.png\"]")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"provider\": \"gemini\", \"removed\": [\"$out/hero-gemini.png\"], \"missing\": [], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out")" == hero-openai.png ]]
  # The page hears of it at once: the frame is deleted, not failed, and the run names only the other image.
  [[ "$(snapshot | jq -c '.runs[0] | [.status, [.providers[] | [.name, .state, .image.path]], [.files[].path]]')" == \
    "[\"done\",[[\"gemini\",\"deleted\",null],[\"openai\",\"complete\",\"$out/hero-openai.png\"]],[\"$out/hero-openai.png\"]]" ]] || {
    snapshot; return 1; }
  # The run's own records say so, so a server started afresh shows the same.
  [[ "$(tail -n 1 "$IMAGE_GALLERY_DIR/runs/$a/status")" == "$(printf 'gemini\tdeleted\t\t\t')" ]]
  stop_gallery
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].state == "deleted" and (.runs[0].files | length == 1)'
  [[ "$(delete_frame "$a" gemini "[\"$out/hero-gemini.png\"]")" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"provider\": \"gemini\", \"error\": \"run $a's gemini frame has no image to delete\"}], \"error\": \"run $a's gemini frame has no image to delete\"} 409" ]]
}

@test "deleting a frame keeps each file the run delete keeps, saying why, removes a symlink and not its target, and still deletes the frame" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 \
    c=20261125T100200Z-00000000c3 answer
  printf 'png' > "$out/generated.png"
  printf 'png' > "$out/shared-openai.png"
  printf 'png' > "$out/input-xai.png"
  printf 'png' > "$out/target.png"
  ln -s "$out/target.png" "$out/link-openrouter.png"
  ln -s "$out" "${BATS_TEST_TMPDIR}/linked"
  write_run "$a" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/generated.png\nopenai\tcomplete\t1000\tmodel-b\t$out/shared-openai.png\nxai\tcomplete\t1000\tmodel-c\t$out/input-xai.png\nopenrouter\tcomplete\t1000\tmodel-d\t$out/link-openrouter.png\n" done
  # b names a's openai image through a symlinked folder; c uses a's xai image as an input image.
  write_run "$b" "$out" "openai\tcomplete\t1000\tmodel-b\t${BATS_TEST_TMPDIR}/linked/shared-openai.png\n" done
  write_run "$c" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$c" "$out/edit" edit "$out/input-xai.png"
  start_gallery
  wait_for_snapshot '.runs | length == 3'
  answer=$(delete_frame "$a" gemini "[\"$out/generated.png\"]")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"provider\": \"gemini\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"$out/generated.png\", \"reason\": \"its name does not end in -gemini and .png, .jpg, .jpeg, .webp or .gif\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  answer=$(delete_frame "$a" openai "[\"$out/shared-openai.png\"]")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"provider\": \"openai\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"$out/shared-openai.png\", \"reason\": \"run $b names it too\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  answer=$(delete_frame "$a" xai "[\"$out/input-xai.png\"]")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"provider\": \"xai\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"$out/input-xai.png\", \"reason\": \"run $c uses it as an input image\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  answer=$(delete_frame "$a" openrouter "[\"$out/link-openrouter.png\"]")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"provider\": \"openrouter\", \"removed\": [\"$out/link-openrouter.png\"], \"missing\": [], \"kept_files\": []}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "generated.png input-xai.png shared-openai.png target.png " ]] || { ls -la "$out"; return 1; }
  [[ "$(snapshot | jq -c --arg a "$a" '.runs[] | select(.id == $a) | [[.providers[].state], .files]')" == \
    '[["deleted","deleted","deleted","deleted"],[]]' ]] || { snapshot; return 1; }
}

@test "a frame's delete deletes nothing while its run is live or any run in the gallery does not parse, and names a frame the run lacks" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 b=20261125T100100Z-00000000b2 \
    c=20261125T100200Z-00000000c3 answer
  printf 'png' > "$out/held-gemini.png"
  printf 'png' > "$out/fine-gemini.png"
  write_run "$a" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/held-gemini.png\nopenai\tquerying\t\tmodel-b\t\n"
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$IMAGE_GALLERY_DIR/runs/$a/active/run-all.$HOLDER_PID"
  write_run "$b" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/fine-gemini.png\n" done
  start_gallery
  wait_for_snapshot '(.runs | length == 2) and .runs[1].status == "live"'
  [[ "$(delete_frame "$a" gemini "[\"$out/held-gemini.png\"]")" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"provider\": \"gemini\", \"error\": \"run $a is still generating\"}], \"error\": \"run $a is still generating\"} 409" ]]
  [[ "$(delete_frame "$b" xai '[]')" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$b\", \"provider\": \"xai\", \"error\": \"run $b has no xai frame\"}], \"error\": \"run $b has no xai frame\"} 404" ]]
  # c's status log has a line of four fields, so which images c names is unknown.
  write_run "$c" "$out" 'gemini\tcomplete\t1000\tmodel-a\n' done
  answer=$(delete_frame "$b" gemini "[\"$out/fine-gemini.png\"]")
  [[ "$answer" == "{\"error\": \"run $c's status log is unreadable (status line 1 has 4 fields, not 5), so which images it names is unknown; nothing was deleted\"} 409" ]] || {
    echo "$answer"; return 1; }
  [[ -f "$out/held-gemini.png" && -f "$out/fine-gemini.png" ]]
  [[ "$(cat "$IMAGE_GALLERY_DIR/runs/$b/status")" == "$(printf 'gemini\tcomplete\t1000\tmodel-a\t%s' "$out/fine-gemini.png")" ]]
}

@test "a frame's Retry turns its run live before the provider starts, with no stale offer, so the page shows it working and Delete keeps it" {
  answer_provider_with "$GEMINI_IMAGE"
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 real_bash first
  write_run "$a" "$out" 'gemini\terror\t\tmodel-a\t\n' done
  record_arguments "$a" "$out/hero"
  # The offer a run-all killed while it waited would leave behind.
  printf '45\ngemini\n' > "$IMAGE_GALLERY_DIR/runs/$a/retry-offer"
  start_gallery
  wait_for_snapshot '.runs[0].providers[0].retryable'
  # The server finds bash on its PATH; this one holds gemini.sh back until the test lets it go, or gives
  # up once the test's folder is gone, and runs run-all.sh at once.
  real_bash=$(command -v bash)
  printf '#!/bin/sh\ncase "$1" in */gemini.sh)\n  while [ -d %q ] && [ ! -e %q ]; do sleep 0.1; done\n  [ -e %q ] || exit 1 ;;\nesac\nexec %q "$@"\n' \
    "$MOCK_DIR" "$MOCK_DIR/go" "$MOCK_DIR/go" "$real_bash" > "$MOCK_DIR/bash"
  chmod +x "$MOCK_DIR/bash"
  retry_frame "$a" gemini > "$MOCK_DIR/first.answer" &
  first=$!
  wait_for_snapshot '.runs[0].status == "live"'
  [[ "$(jq -c '.runs[0] | [.retry, .providers[0].state, .providers[0].retryable]' <<< "$SNAPSHOT")" == '[null,"error",false]' ]] || {
    echo "$SNAPSHOT"; return 1; }
  [[ "$(delete_runs "{\"runs\": {\"$a\": []}}")" == \
    "{\"deleted\": [], \"kept\": [{\"id\": \"$a\", \"error\": \"run $a is still generating\"}], \"error\": \"run $a is still generating\"} 409" ]]
  touch "$MOCK_DIR/go"
  wait "$first"
  [[ "$(cat "$MOCK_DIR/first.answer")" == "{\"run\": \"$a\"} 200" ]] || { cat "$MOCK_DIR/first.answer"; return 1; }
  wait_for_snapshot '.runs[0].status == "done" and .runs[0].providers[0].state == "complete"'
  rm "$MOCK_DIR/bash"
}

@test "a frame whose image is not a file on disk is gone in the snapshot, turning as the file goes and comes back, and each file says whether anything is at its path" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1
  printf 'png' > "$out/here-gemini.png"
  printf 'png' > "$out/later-openai.png"
  ln -s "$out/nowhere.png" "$out/dangling-xai.png"
  write_run "$a" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/here-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out/later-openai.png\nxai\tcomplete\t1000\tmodel-c\t$out/dangling-xai.png\nopenrouter\tcomplete\t1000\tmodel-d\t$out/never-openrouter.png\n" done
  start_gallery
  wait_for_snapshot '.runs | length == 1'
  # A dangling symlink serves no image, so its frame is gone, yet a delete would still find the link there.
  [[ "$(jq -c '.runs[0].providers | map({(.name): .gone}) | add' <<< "$SNAPSHOT")" == \
    '{"gemini":false,"openai":false,"openrouter":true,"xai":true}' ]] || { echo "$SNAPSHOT"; return 1; }
  [[ "$(jq -c '.runs[0].files | map({(.provider): .on_disk}) | add' <<< "$SNAPSHOT")" == \
    '{"gemini":true,"openai":true,"openrouter":false,"xai":true}' ]] || { echo "$SNAPSHOT"; return 1; }
  # A file deleted by hand changes none of the run's own files, and the page still hears of it.
  rm "$out/later-openai.png"
  wait_for_snapshot '.runs[0].providers[1].gone == true and .runs[0].files[1].on_disk == false'
  printf 'png' > "$out/later-openai.png"
  wait_for_snapshot '.runs[0].providers[1].gone == false and .runs[0].files[1].on_disk == true'
  # A relative path names no file the server can find, so whether a file is there the server does not
  # say, for the frame or the file: a delete keeps the path, not as gone.
  write_run 20261125T100100Z-00000000b2 "$out" 'gemini\tcomplete\t1000\tmodel-a\trelative-gemini.png\n' done
  wait_for_snapshot '.runs | length == 2'
  [[ "$(jq -c '.runs[0] | [.providers[0].gone, .files[0].on_disk, .files[0].kept]' <<< "$SNAPSHOT")" == '[null,null,"not an absolute path"]' ]] || {
    echo "$SNAPSHOT"; return 1; }
  # Nor can it tell for a file in a folder it cannot read: a delete keeps it, with the reason. Nor
  # whether a symlink into that folder leads to a file, though a delete would find the link there.
  mkdir "$out/locked"
  printf 'png' > "$out/locked/hidden-gemini.png"
  ln -s "$out/locked/hidden-gemini.png" "$out/through-xai.png"
  LOCKED_DIR="$out/locked"
  chmod 0 "$LOCKED_DIR"
  write_run 20261125T100200Z-00000000c3 "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/locked/hidden-gemini.png\nxai\tcomplete\t1000\tmodel-c\t$out/through-xai.png\n" done
  wait_for_snapshot '.runs | length == 3'
  [[ "$(jq -c '.runs[0] | [.providers, .files] | transpose | map([.[0].gone, .[1].on_disk, .[1].kept])' <<< "$SNAPSHOT")" == \
    '[[null,null,"Permission denied"],[null,true,null]]' ]] || {
    echo "$SNAPSHOT"; return 1; }
}

@test "a run is gone once it has ended, nothing holds it, it saved an image and every frame is gone, deleted or failed" {
  local out="${BATS_TEST_TMPDIR}/out" gone="${BATS_TEST_TMPDIR}/out/gone"
  printf 'png' > "$out/here-gemini.png"
  # Gone and failed; failed only, which never saved an image; deleted and gone; one image still here.
  write_run 20261125T100000Z-00000000a1 "$out" "gemini\tcomplete\t1000\tmodel-a\t$gone-gemini.png\nopenai\terror\t\tmodel-b\t\n" done
  write_run 20261125T100100Z-00000000b2 "$out" 'openai\terror\t\tmodel-b\t\n' done
  write_run 20261125T100200Z-00000000c3 "$out" "gemini\tcomplete\t1000\tmodel-a\t$gone-gemini.png\ngemini\tdeleted\t\t\t\nxai\tcomplete\t1000\tmodel-c\t$gone-xai.png\n" done
  write_run 20261125T100300Z-00000000d4 "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/here-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$gone-openai.png\n" done
  # Still held by its process; stopped while a frame was at work; stopped once every frame had ended.
  write_run 20261125T100400Z-00000000e5 "$out" "gemini\tcomplete\t1000\tmodel-a\t$gone-gemini.png\n"
  sleep 60 &
  HOLDER_PID=$!
  LC_ALL=C TZ=UTC0 ps -o lstart= -p "$HOLDER_PID" > "$IMAGE_GALLERY_DIR/runs/20261125T100400Z-00000000e5/active/run-all.$HOLDER_PID"
  write_run 20261125T100500Z-00000000f6 "$out" "gemini\tcomplete\t1000\tmodel-a\t$gone-gemini.png\nopenai\tquerying\t\tmodel-b\t\n"
  write_run 20261125T100600Z-0000000017 "$out" "gemini\tcomplete\t1000\tmodel-a\t$gone-gemini.png\n"
  # A frame that completed without naming a file saved no image.
  write_run 20261125T100700Z-0000000028 "$out" 'gemini\tcomplete\t1000\tmodel-a\t\nopenai\terror\t\tmodel-b\t\n' done
  # Done, yet a process still holds it, as a frame's retry does.
  write_run 20261125T100800Z-0000000039 "$out" "gemini\tcomplete\t1000\tmodel-a\t$gone-gemini.png\n" done
  # A relative path, and a file in a folder the server cannot read: the server cannot tell either is gone.
  write_run 20261125T095900Z-00000000b0 "$out" 'gemini\tcomplete\t1000\tmodel-a\trelative-gemini.png\n' done
  mkdir "$out/locked"
  printf 'png' > "$out/locked/hidden-gemini.png"
  LOCKED_DIR="$out/locked"
  chmod 0 "$LOCKED_DIR"
  write_run 20261125T095800Z-00000000c0 "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/locked/hidden-gemini.png\n" done
  ln -s "$out/locked/hidden-gemini.png" "$out/through-xai.png"
  write_run 20261125T095700Z-00000000d0 "$out" "xai\tcomplete\t1000\tmodel-c\t$out/through-xai.png\n" done
  cp "$IMAGE_GALLERY_DIR/runs/20261125T100400Z-00000000e5/active/run-all.$HOLDER_PID" "$IMAGE_GALLERY_DIR/runs/20261125T100800Z-0000000039/active/"
  start_gallery
  wait_for_snapshot '(.runs | length == 12) and .runs[4].status == "live"'
  [[ "$(jq -c '[.runs[] | [.id[-2:], .gone]]' <<< "$SNAPSHOT")" == \
    '[["39",false],["28",false],["17",true],["f6",false],["e5",false],["d4",false],["c3",true],["b2",false],["a1",true],["b0",false],["c0",false],["d0",false]]' ]] || {
    echo "$SNAPSHOT"; return 1; }
  # The run is gone once its last image is: one deleted by hand turns it.
  rm "$out/here-gemini.png"
  wait_for_snapshot '.runs[5].gone == true'
}

@test "a delete that lists no files removes a gone run from the gallery and leaves every file at its paths on disk, one that came back too" {
  local out="${BATS_TEST_TMPDIR}/out" a=20261125T100000Z-00000000a1 answer
  ln -s "$out/nowhere.png" "$out/dangling-xai.png"
  write_run "$a" "$out" "gemini\tcomplete\t1000\tmodel-a\t$out/lost-gemini.png\nopenai\tcomplete\t1000\tmodel-b\t$out/back-openai.png\nxai\tcomplete\t1000\tmodel-c\t$out/dangling-xai.png\n" done
  start_gallery
  wait_for_snapshot '.runs[0].gone == true'
  # The file comes back after the page last heard the run was gone.
  printf 'png' > "$out/back-openai.png"
  answer=$(delete_runs "{\"runs\": {\"$a\": []}}")
  [[ "$answer" == "{\"deleted\": [{\"id\": \"$a\", \"removed\": [], \"missing\": [], \"kept_files\": [{\"path\": \"$out/lost-gemini.png\", \"reason\": \"the delete did not list it\"}, {\"path\": \"$out/back-openai.png\", \"reason\": \"the delete did not list it\"}, {\"path\": \"$out/dangling-xai.png\", \"reason\": \"the delete did not list it\"}]}], \"kept\": []} 200" ]] || {
    echo "$answer"; return 1; }
  [[ "$(ls "$out" | tr '\n' ' ')" == "back-openai.png dangling-xai.png " ]] || { ls -la "$out"; return 1; }
  [[ -L "$out/dangling-xai.png" && ! -e "$IMAGE_GALLERY_DIR/runs/$a" ]]
  [[ "$(snapshot | jq -c '.runs')" == '[]' ]]
}
