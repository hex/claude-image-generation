// ABOUTME: Draws assets/gallery-run.svg from the real gallery page, replaying one run with saved pictures.
// ABOUTME: SHOTS=<folder> also saves a screenshot of each step. Usage: node assets/capture/gallery-run.mjs <gemini.png> <openai.png> <xai.png> (macOS, needs Chrome and python3 3.9+)
import {execFileSync, spawn} from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const repo = path.resolve(import.meta.dirname, '../..');
const CHROME = process.env.CHROME_BIN || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const PROVIDERS = ['gemini', 'openai', 'xai'];
const PROMPT = 'a white cat at the wheel of a red Mazda';
const [WIDTH, HEIGHT] = [1080, 660];
// Presses of the page's - key: small enough for the three frames to show together.
const SMALLER = 4;
const pictures = process.argv.slice(2);
if (pictures.length !== 3) throw new Error('give three pictures, for ' + PROVIDERS.join(', '));

const work = fs.mkdtempSync(path.join(os.tmpdir(), 'gallery-run.'));
const root = path.join(work, 'gallery');
const project = path.join(work, 'red-cars');
fs.mkdirSync(path.join(root, 'runs'), {recursive: true, mode: 0o700});
fs.chmodSync(root, 0o700);
fs.mkdirSync(project);
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
const saved = (name) => path.join(project, 'white-cat-' + name + '.png');
const embedded = {};
PROVIDERS.forEach((name, i) => {
  fs.copyFileSync(pictures[i], saved(name));
  const jpeg = path.join(work, name + '.jpg');
  execFileSync('sips', ['-s', 'format', 'jpeg', '-s', 'formatOptions', '60', '-Z', name === 'xai' ? '900' : '520',
    saved(name), '--out', jpeg], {stdio: 'ignore'});
  const size = execFileSync('sips', ['-g', 'pixelWidth', '-g', 'pixelHeight', jpeg], {encoding: 'utf8'}).match(/\d+$/gm);
  embedded[name] = {width: +size[0], height: +size[1], data: fs.readFileSync(jpeg).toString('base64')};
});

// The run, held by this process as run-all.sh holds one: its token names the pid and when it started.
const now = new Date().toISOString();
const run = path.join(root, 'runs', now.replace(/[-:]|\.\d+/g, '') + '-00000000a1');
for (const dir of ['active', 'errors']) fs.mkdirSync(path.join(run, dir), {recursive: true});
const started = execFileSync('ps', ['-o', 'lstart=', '-p', String(process.pid)],
  {encoding: 'utf8', env: {...process.env, LC_ALL: 'C', TZ: 'UTC0'}}).trim().split(/\s+/).join(' ');
fs.writeFileSync(path.join(run, 'active', 'gallery.' + process.pid), started + '\n');
fs.writeFileSync(path.join(run, 'meta.json'), JSON.stringify({prompt: PROMPT, cwd: project,
  started_at: now.replace(/\.\d+/, ''), providers: PROVIDERS, arguments: {mode: 'generate',
    output_base: path.join(project, 'white-cat'), input_images: [], extras: {gemini: '', openai: '', xai: '', openrouter: ''}}}));
const record = (name, state, ms = '', file = '') =>
  fs.appendFileSync(path.join(run, 'status'), [name, state, ms, '', file].join('\t') + '\n');
const offer = path.join(run, 'retry-offer');

const STEPS = [
  {seconds: 1.8, act: () => PROVIDERS.forEach((name) => record(name, 'querying'))},
  {seconds: 1.8, act: () => record('gemini', 'complete', '9000', saved('gemini'))},
  {seconds: 2.6, act: () => {
    record('openai', 'complete', '21000', saved('openai'));
    fs.writeFileSync(path.join(run, 'errors', 'xai.txt'), 'xAI API returned HTTP 503: Service temporarily unavailable\n');
    record('xai', 'error');
    fs.writeFileSync(offer, '45\nxai\n');
  }},
  {seconds: 1.8, act: () => { fs.rmSync(offer); record('xai', 'querying'); }},
  {seconds: 4.5, act: () => {
    record('xai', 'complete', '7000', saved('xai'));
    fs.rmSync(path.join(run, 'active', 'gallery.' + process.pid));
    fs.writeFileSync(path.join(run, '.done'), '');
  }},
];

// Runs in the page: its boxes, pictures, icons and text as SVG markup, in paint order.
function drawPage(theme) {
  let clips = 0;
  const out = [];
  const n = (v) => +v.toFixed(2);
  const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;');
  const canvas = document.createElement('canvas').getContext('2d');
  const accent = (cs) => (cs.accentColor === 'auto' ? '#2563eb' : cs.accentColor);
  const seen = (color) => color && color !== 'transparent' && !/(, 0\)|\/ 0\))$/.test(color);
  const radius = (cs, r) => { const v = parseFloat(cs.borderTopLeftRadius) || 0;
    return Math.min(cs.borderTopLeftRadius.endsWith('%') ? r.width * v / 100 : v, r.width / 2, r.height / 2); };
  const rect = (x, y, w, h, rx, paint) => out.push('<rect x="' + n(x) + '" y="' + n(y) + '" width="' + n(w) + '" height="' + n(h) + '"'
    + (rx ? ' rx="' + n(rx) + '"' : '') + ' ' + paint + '/>');
  const ring = (cs, r, rx) => {
    for (const shadow of cs.boxShadow.match(/(?:rgba?|color|oklab)\([^)]*\)[^,]*/g) || []) {
      const m = shadow.match(/^(.*\)) 0px 0px 0px ([\d.]+)px( inset)?/);
      if (!m || !seen(m[1])) continue;
      const half = (m[3] ? -1 : 1) * m[2] / 2;
      rect(r.left - half, r.top - half, r.width + 2 * half, r.height + 2 * half, Math.max(0, rx + half), 'fill="none" stroke="' + m[1] + '" stroke-width="' + m[2] + '"');
    }
  };
  const words = (text, x, baseline, width, cs) => out.push('<text x="' + n(x) + '" y="' + n(baseline) + '" font-size="' + parseFloat(cs.fontSize)
    + '" font-weight="' + cs.fontWeight + '" fill="' + cs.color + '"' + (/mono/i.test(cs.fontFamily) ? ' class="m"' : '')
    + (width > 4 && text.length > 1 ? ' textLength="' + n(width) + '"' : '') + '>' + esc(text) + '</text>');
  const baselineOf = (r, cs) => { canvas.font = cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily; const m = canvas.measureText('x');
    return r.top + (r.height - m.fontBoundingBoxAscent - m.fontBoundingBoxDescent) / 2 + m.fontBoundingBoxAscent; };
  const textNode = (node, cs, parent) => {
    const lines = [];
    const range = document.createRange();
    if (cs.writingMode.startsWith('vertical')) {
      range.selectNodeContents(node);
      const r = range.getBoundingClientRect();
      canvas.font = cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily;
      const m = canvas.measureText('x');
      const x = r.right - (r.width - m.fontBoundingBoxAscent - m.fontBoundingBoxDescent) / 2 - m.fontBoundingBoxAscent;
      out.push('<g transform="translate(' + n(x) + ' ' + n(r.top) + ') rotate(90)">');
      const room = parent.getBoundingClientRect().bottom - r.top;
      let text = node.data.replace(/\s+/g, ' '), length = r.height;
      if (r.height > room + 1) {
        while (text && canvas.measureText(text + '…').width > room) text = text.slice(0, -1);
        text = text.trimEnd() + '…'; length = 0;
      }
      words(text, 0, 0, length, cs);
      out.push('</g>');
      return;
    }
    for (let i = 0; i < node.length; i++) {
      range.setStart(node, i); range.setEnd(node, i + 1);
      const r = range.getClientRects()[0];
      if (!r) continue;
      const last = lines[lines.length - 1];
      if (last && Math.abs(last.top - r.top) < 3) { last.text += node.data[i]; last.right = r.right; }
      else lines.push({text: node.data[i], left: r.left, right: r.right, top: r.top, height: r.height});
    }
    const box = parent.getBoundingClientRect();
    for (const line of lines) {
      let text = line.text.replace(/\s+/g, ' ').trimEnd();
      if (!text.trim() || line.top > innerHeight) continue;
      if (cs.textTransform === 'uppercase') text = text.toUpperCase();
      let width = line.right - line.left;
      if (cs.textOverflow === 'ellipsis' && line.right > box.right + 1) {
        canvas.font = cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily;
        while (text && canvas.measureText(text + '…').width > box.right - line.left) text = text.slice(0, -1);
        text = text.trimEnd() + '…'; width = 0;
      }
      words(text, line.left, baselineOf(line, cs), width, cs);
    }
  };
  const pseudo = (el, which) => {
    const cs = getComputedStyle(el, which);
    if (cs.content === 'none' || cs.content === 'normal' || cs.display === 'none') return;
    const r = el.getBoundingClientRect(), own = getComputedStyle(el), text = cs.content.replace(/^"|"$/g, '');
    if (text) { words(text, which === '::before' ? r.left : r.right - parseFloat(cs.width || 0), baselineOf(r, cs), 0, cs); return; }
    const w = parseFloat(cs.width), h = parseFloat(cs.height);
    if (!(w > 0 && h > 0) || w > 40) return;
    const range = document.createRange();
    range.selectNodeContents(el);
    const content = range.getBoundingClientRect();
    const left = content.width ? content.left - (parseFloat(own.columnGap) || 0) - w : r.left + (r.width - w) / 2;
    const box = {left, top: r.top + (r.height - h) / 2, width: w, height: h};
    if (seen(cs.backgroundColor)) rect(box.left, box.top, w, h, radius(cs, box), 'fill="' + cs.backgroundColor + '"');
    ring(cs, box, radius(cs, box));
  };
  const icon = (el, r) => {
    const copy = el.cloneNode(true);
    const from = [el, ...el.querySelectorAll('*')], to = [copy, ...copy.querySelectorAll('*')];
    from.forEach((source, i) => { const s = getComputedStyle(source);
      for (const key of ['fill', 'stroke', 'stroke-width', 'opacity']) if (!(key === 'opacity' && s.opacity === '1')) to[i].setAttribute(key, s.getPropertyValue(key));
      for (const key of ['class', 'style', 'aria-hidden']) to[i].removeAttribute(key); });
    for (const [key, value] of [['x', r.left], ['y', r.top], ['width', r.width], ['height', r.height]]) copy.setAttribute(key, n(value));
    out.push(new XMLSerializer().serializeToString(copy).replace(/ xmlns="[^"]*"/, ''));
  };
  const draw = (el) => {
    const cs = getComputedStyle(el);
    if (cs.display === 'none' || cs.visibility === 'hidden' || cs.opacity === '0' || el.matches('.sr, .skip, script, link')) return;
    const r = el.getBoundingClientRect();
    if (cs.display !== 'contents' && (r.top > innerHeight || r.bottom < 0) && r.height) return;
    const faded = cs.opacity !== '1';
    if (faded) out.push('<g opacity="' + cs.opacity + '">');
    const rx = radius(cs, r);
    if (el.tagName === 'svg') { icon(el, r); if (faded) out.push('</g>'); return; }
    if (seen(cs.backgroundColor) && el !== document.body && el.tagName !== 'INPUT') rect(r.left, r.top, r.width, r.height, rx, 'fill="' + cs.backgroundColor + '"');
    ring(cs, r, rx);
    const sides = ['Top', 'Right', 'Bottom', 'Left'].map((s) => [parseFloat(cs['border' + s + 'Width']), cs['border' + s + 'Color']]);
    if (sides.every(([w, c]) => w && seen(c) && c === sides[0][1])) {
      const w = sides[0][0];
      rect(r.left + w / 2, r.top + w / 2, r.width - w, r.height - w, Math.max(0, rx - w / 2), 'fill="none" stroke="' + sides[0][1] + '" stroke-width="' + w + '"');
    } else {
      const [t, , b] = sides;
      if (t[0] && seen(t[1])) rect(r.left, r.top, r.width, t[0], 0, 'fill="' + t[1] + '"');
      if (b[0] && seen(b[1])) rect(r.left, r.bottom - b[0], r.width, b[0], 0, 'fill="' + b[1] + '"');
    }
    if (el.tagName === 'IMG' && el.naturalWidth) {
      const name = ['gemini', 'openai', 'xai'].find((p) => el.currentSrc.includes('/' + p));
      if (!name) throw new Error('unknown picture in the page');
      out.push('<use href="#' + name + (cs.objectFit === 'cover' ? '-cover' : '') + '" x="' + n(r.left) + '" y="' + n(r.top) + '" width="' + n(r.width) + '" height="' + n(r.height) + '"/>');
    }
    if (el.type === 'checkbox' && el.checked) {
      rect(r.left, r.top, r.width, r.height, 3.5, 'fill="' + accent(cs) + '"');
      out.push('<path d="M4 8.2l2.7 2.7L12 5.4" transform="translate(' + n(r.left) + ' ' + n(r.top) + ') scale(' + n(r.width / 16) + ')" fill="none" stroke="'
        + (theme === 'dark' ? '#121213' : '#fff') + '" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>');
    }
    if (el.type === 'range') {
      const at = r.left + 8 + (r.width - 16) * (el.value - el.min) / (el.max - el.min), mid = r.top + r.height / 2;
      rect(r.left, mid - 3, r.width, 6, 3, 'fill="#808080" opacity=".35"');
      rect(r.left, mid - 3, at - r.left, 6, 3, 'fill="' + accent(cs) + '"');
      out.push('<circle cx="' + n(at) + '" cy="' + n(mid) + '" r="7" fill="' + accent(cs) + '"/>');
    }
    const clipped = cs.overflowX !== 'visible' && r.width && el !== document.body && cs.display !== 'inline';
    if (clipped) {
      const id = theme + document.querySelectorAll('.plate').length + 'STEP' + clips++;
      out.push('<clipPath id="' + id + '"><rect x="' + n(r.left) + '" y="' + n(r.top) + '" width="' + n(r.width) + '" height="' + n(r.height) + '" rx="' + n(rx) + '"/></clipPath><g clip-path="url(#' + id + ')">');
    }
    pseudo(el, '::before');
    const order = (c) => (c.nodeType === 1 && parseInt(getComputedStyle(c).zIndex)) || 0;
    for (const child of [...el.childNodes].map((c, i) => [c, order(c), i]).sort((a, b) => a[1] - b[1] || a[2] - b[2]).map((c) => c[0])) {
      if (child.nodeType === 1) draw(child);
      else if (child.nodeType === 3 && child.data.trim()) textNode(child, cs, el);
    }
    pseudo(el, '::after');
    if (clipped) out.push('</g>');
    if (faded) out.push('</g>');
  };
  const ground = getComputedStyle(document.body).backgroundColor;
  rect(0, 0, innerWidth, innerHeight, 0, 'fill="' + (seen(ground) ? ground : getComputedStyle(document.documentElement).backgroundColor) + '"');
  draw(document.body);
  return out.join('');
}

// Chrome over a pipe: no debug port.
const chrome = spawn(CHROME, ['--headless=new', '--remote-debugging-pipe', '--user-data-dir=' + path.join(work, 'chrome'), '--no-first-run',
  '--use-mock-keychain', '--password-store=basic', '--disable-background-networking', '--disable-component-update', '--disable-sync', 'about:blank'],
{stdio: ['ignore', 'ignore', 'ignore', 'pipe', 'pipe']});
const waiting = new Map();
let calls = 0, unread = '';
chrome.stdio[4].on('data', (chunk) => {
  const parts = (unread + chunk).split('\0');
  unread = parts.pop();
  for (const part of parts) {
    const message = JSON.parse(part);
    if (!waiting.has(message.id)) continue;
    const [done, fail] = waiting.get(message.id);
    waiting.delete(message.id);
    message.error ? fail(new Error(message.error.message)) : done(message.result);
  }
});
const cdp = (method, params = {}, sessionId) => new Promise((done, fail) => {
  waiting.set(++calls, [done, fail]);
  chrome.stdio[3].write(JSON.stringify({id: calls, method, params, sessionId}) + '\0');
});

const env = {...process.env, IMAGE_GALLERY_NO_OPEN: '1', IMAGE_GALLERY_DIR: root};
for (const key of Object.keys(env)) if (/API_KEY/.test(key)) delete env[key];
const server = path.join(repo, 'scripts/gallery-server.py');
let serverPid;
try {
  execFileSync('python3', ['-I', server, 'ensure', '--root', root], {env, stdio: 'inherit'});
  const port = fs.readFileSync(path.join(root, 'last-port'), 'utf8').trim();
  const token = fs.readFileSync(path.join(root, 'token'), 'utf8').trim();
  serverPid = execFileSync('lsof', ['-t', '-nP', '-iTCP:' + port, '-sTCP:LISTEN'], {encoding: 'utf8'}).trim();
  const pages = {};
  for (const theme of ['light', 'dark']) {
    const {targetId} = await cdp('Target.createTarget', {url: 'about:blank'});
    const {sessionId} = await cdp('Target.attachToTarget', {targetId, flatten: true});
    await cdp('Emulation.setDeviceMetricsOverride', {width: WIDTH, height: HEIGHT, deviceScaleFactor: 2, mobile: false}, sessionId);
    await cdp('Emulation.setEmulatedMedia', {features: [{name: 'prefers-color-scheme', value: theme}, {name: 'prefers-reduced-motion', value: 'reduce'}]}, sessionId);
    await cdp('Page.navigate', {url: 'http://127.0.0.1:' + port + '/' + token + '/'}, sessionId);
    pages[theme] = sessionId;
  }
  await sleep(1500);
  for (const page of Object.values(pages)) for (let i = 0; i < SMALLER; i++) {
    for (const type of ['keyDown', 'keyUp']) await cdp('Input.dispatchKeyEvent', {type, key: '-', code: 'Minus', text: type === 'keyDown' ? '-' : undefined}, page);
  }
  const frames = [];
  for (const [i, step] of STEPS.entries()) {
    step.act();
    await sleep(2000);
    for (const theme of ['light', 'dark']) {
      // A screenshot makes a tab in the background lay out and load its pictures.
      for (let tries = 0; ; tries++) {
        await cdp('Page.captureScreenshot', {format: 'png'}, pages[theme]);
        const {result: loaded} = await cdp('Runtime.evaluate', {returnByValue: true, expression:
          "[...document.images].filter((i) => i.getAttribute('src') && i.getClientRects().length).every((i) => i.complete && i.naturalWidth)"}, pages[theme]);
        if (loaded.value) break;
        if (tries === 40) throw new Error('step ' + i + ': a picture never loaded');
        await sleep(250);
      }
      await sleep(400);
      const shot = await cdp('Page.captureScreenshot', {format: 'png'}, pages[theme]);
      if (process.env.SHOTS) fs.writeFileSync(path.join(process.env.SHOTS, 'page-' + i + '-' + theme + '.png'), Buffer.from(shot.data, 'base64'));
      const {result, exceptionDetails} = await cdp('Runtime.evaluate', {expression: '(' + drawPage + ')("' + theme + '")', returnByValue: true}, pages[theme]);
      if (exceptionDetails) throw new Error(exceptionDetails.exception.description);
      frames.push({i, theme, markup: result.value.replaceAll('STEP', '-' + i + '-')});
    }
  }
  const total = STEPS.reduce((sum, step) => sum + step.seconds, 0);
  let at = 0;
  const rules = STEPS.map((step, i) => {
    const from = (at / total * 100).toFixed(2), to = ((at += step.seconds) / total * 100).toFixed(2);
    const last = i === STEPS.length - 1;
    return '@keyframes s' + i + '{0%{visibility:' + (i ? 'hidden' : 'visible') + '}' + (i ? from + '%{visibility:visible}' : '') + (last ? '' : to + '%,100%{visibility:hidden}') + '}'
      + '.s' + i + '{visibility:' + (last ? 'visible' : 'hidden') + ';animation:s' + i + ' ' + total + 's step-end infinite}';
  }).join('');
  const symbols = PROVIDERS.map((name) => { const {width, height, data} = embedded[name];
    const image = '<image width="' + width + '" height="' + height + '" href="data:image/jpeg;base64,' + data + '"/>';
    return '<symbol id="' + name + '" viewBox="0 0 ' + width + ' ' + height + '">' + image.replace('<image', '<image id="' + name + '-file"') + '</symbol>'
      + '<symbol id="' + name + '-cover" viewBox="0 0 ' + width + ' ' + height + '" preserveAspectRatio="xMidYMid slice"><use href="#' + name + '-file"/></symbol>'; }).join('');
  const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ' + WIDTH + ' ' + HEIGHT + '" width="' + WIDTH + '" height="' + HEIGHT + '" role="img" aria-labelledby="title desc">'
    + '<title id="title">The browser gallery</title><desc id="desc">One prompt on Gemini, OpenAI and xAI: each frame fills in as its picture arrives, xAI fails once and a retry fills its frame. Drawn from the real page, with saved pictures and staged times.</desc>'
    + '<style>text{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;white-space:pre}.m{font-family:ui-monospace,"SF Mono",Menlo,Consolas,monospace}.dark{display:none}'
    + '@media(prefers-color-scheme:dark){.light{display:none}.dark{display:inline}}' + rules
    + '@media(prefers-reduced-motion:reduce){[class^=s]{animation:none}}</style>'
    + '<defs>' + symbols + '<clipPath id="page"><rect width="' + WIDTH + '" height="' + HEIGHT + '" rx="12"/></clipPath></defs><g clip-path="url(#page)">'
    + ['light', 'dark'].map((theme) => '<g class="' + theme + '">' + frames.filter((f) => f.theme === theme).map((f) => '<g class="s' + f.i + '">' + f.markup + '</g>').join('') + '</g>').join('')
    + '</g><rect x=".5" y=".5" width="' + (WIDTH - 1) + '" height="' + (HEIGHT - 1) + '" rx="12" fill="none" stroke="#808080" stroke-opacity=".35"/></svg>\n';
  if (svg.includes(token) || svg.includes(os.homedir())) throw new Error('the SVG holds the page token or a home folder path');
  fs.writeFileSync(path.join(repo, 'assets/gallery-run.svg'), svg);
  console.log('assets/gallery-run.svg: ' + svg.length + ' bytes, ' + frames.length + ' frames');
} finally {
  const gone = new Promise((done) => chrome.once('exit', done));
  chrome.kill();
  await gone;
  if (serverPid) process.kill(Number(serverPid));
  await sleep(500);
  fs.rmSync(work, {recursive: true, force: true, maxRetries: 5});
}
