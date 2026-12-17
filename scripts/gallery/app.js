'use strict';

// The gallery as a wall: the runs to show (runShown) and their frames to show (frameShown), newest
// run first, in justified rows, each run marked by a spine, and those runs again in a filmstrip along
// the foot. A click selects a frame, which the inspector on the right shows large with its prompt,
// facts and actions; a double-click, Enter or Space opens it in the loupe. Every value from a
// run goes into the page as text (textContent) or as an attribute set through the DOM, never as
// HTML. Strips are kept by run id and frames by provider name, so a snapshot rebuilds only the parts
// that changed and an image already shown never reloads.

// The version of the server that served this script, which that server writes in here.
const PAGE_VERSION = '';
// The server version this tab last reloaded to catch up with, kept across the reload.
const RELOAD_KEY = 'gallery-reloaded-for';
const SVG_NS = 'http://www.w3.org/2000/svg';
// Phosphor regular icons, the path data read out of @phosphor-icons/core 2.1.1 (assets/regular).
const ICONS = {
  'folder-open': 'M245,110.64A16,16,0,0,0,232,104H216V88a16,16,0,0,0-16-16H130.67L102.94,51.2a16.14,16.14,0,0,0-9.6-3.2H40A16,16,0,0,0,24,64V208h0a8,8,0,0,0,8,8H211.1a8,8,0,0,0,7.59-5.47l28.49-85.47A16.05,16.05,0,0,0,245,110.64ZM93.34,64,123.2,86.4A8,8,0,0,0,128,88h72v16H69.77a16,16,0,0,0-15.18,10.94L40,158.7V64Zm112,136H43.1l26.67-80H232Z',
  'arrows-out': 'M216,48V96a8,8,0,0,1-16,0V67.31l-42.34,42.35a8,8,0,0,1-11.32-11.32L188.69,56H160a8,8,0,0,1,0-16h48A8,8,0,0,1,216,48ZM98.34,146.34,56,188.69V160a8,8,0,0,0-16,0v48a8,8,0,0,0,8,8H96a8,8,0,0,0,0-16H67.31l42.35-42.34a8,8,0,0,0-11.32-11.32ZM208,152a8,8,0,0,0-8,8v28.69l-42.34-42.35a8,8,0,0,0-11.32,11.32L188.69,200H160a8,8,0,0,0,0,16h48a8,8,0,0,0,8-8V160A8,8,0,0,0,208,152ZM67.31,56H96a8,8,0,0,0,0-16H48a8,8,0,0,0-8,8V96a8,8,0,0,0,16,0V67.31l42.34,42.35a8,8,0,0,0,11.32-11.32Z',
  'trash': 'M216,48H176V40a24,24,0,0,0-24-24H104A24,24,0,0,0,80,40v8H40a8,8,0,0,0,0,16h8V208a16,16,0,0,0,16,16H192a16,16,0,0,0,16-16V64h8a8,8,0,0,0,0-16ZM96,40a8,8,0,0,1,8-8h48a8,8,0,0,1,8,8v8H96Zm96,168H64V64H192ZM112,104v64a8,8,0,0,1-16,0V104a8,8,0,0,1,16,0Zm48,0v64a8,8,0,0,1-16,0V104a8,8,0,0,1,16,0Z',
  'pencil-simple': 'M227.31,73.37,182.63,28.68a16,16,0,0,0-22.63,0L36.69,152A15.86,15.86,0,0,0,32,163.31V208a16,16,0,0,0,16,16H92.69A15.86,15.86,0,0,0,104,219.31L227.31,96a16,16,0,0,0,0-22.63ZM92.69,208H48V163.31l88-88L180.69,120ZM192,108.68,147.31,64l24-24L216,84.68Z',
  'x': 'M205.66,194.34a8,8,0,0,1-11.32,11.32L128,139.31,61.66,205.66a8,8,0,0,1-11.32-11.32L116.69,128,50.34,61.66A8,8,0,0,1,61.66,50.34L128,116.69l66.34-66.35a8,8,0,0,1,11.32,11.32L139.31,128Z',
};
// Icons drawn for this page on the same 256 square, in the line weight of the ones above: two
// overlapping squares for copy, a circle half filled for grayscale, and a triangle and its outline
// either side of a dashed line for flip.
const DRAWN_ICONS = {
  'copy': 'M40,88H168V216H40ZM56,104V200H152V104ZM88,40H216V168H168V152H200V56H104V88H88Z',
  'circle-half': 'M128,32A96,96,0,1,1,128,224A96,96,0,1,1,128,32ZM128,48A80,80,0,1,0,128,208A80,80,0,1,0,128,48ZM128,48V208A80,80,0,0,1,128,48Z',
  'flip-horizontal': 'M112,56V200H24ZM144,56L232,200H144ZM160,112V184H204ZM120,24H136V56H120ZM120,88H136V120H120ZM120,152H136V184H120ZM120,216H136V240H120Z',
};

// Providers' own marks as path data on a 24 by 24 square. Gemini's and OpenRouter's are read out of
// Simple Icons 16.40.0 (icons/<slug>.svg: googlegemini, openrouter). OpenAI's is the Blossom from
// openai.com/brand, and xAI's is the SpaceX symbol from spacexsi.com/brand, where x.ai now leads;
// each was scaled and centred to fit the square.
const PROVIDER_MARKS = new Map([
  ['gemini', 'M11.04 19.32Q12 21.51 12 24q0-2.49.93-4.68.96-2.19 2.58-3.81t3.81-2.55Q21.51 12 24 12q-2.49 0-4.68-.93a12.3 12.3 0 0 1-3.81-2.58 12.3 12.3 0 0 1-2.58-3.81Q12 2.49 12 0q0 2.49-.96 4.68-.93 2.19-2.55 3.81a12.3 12.3 0 0 1-3.81 2.58Q2.49 12 0 12q2.49 0 4.68.96 2.19.93 3.81 2.55t2.55 3.81'],
  ['openai', 'M9.207 8.763V6.505C9.207 6.315 9.278 6.172 9.444 6.077L13.984 3.463C14.602 3.106 15.339 2.94 16.099 2.94C18.951 2.94 20.758 5.15 20.758 7.503C20.758 7.67 20.758 7.86 20.734 8.05L16.028 5.293C15.743 5.127 15.457 5.127 15.172 5.293L9.207 8.763ZM19.807 17.557V12.162C19.807 11.829 19.664 11.591 19.379 11.425L13.413 7.955L15.362 6.838C15.529 6.743 15.671 6.743 15.838 6.838L20.377 9.452C21.685 10.213 22.564 11.829 22.564 13.397C22.564 15.204 21.495 16.868 19.807 17.557V17.557ZM7.804 12.803L5.855 11.663C5.689 11.568 5.618 11.425 5.618 11.235V6.006C5.618 3.463 7.567 1.538 10.205 1.538C11.203 1.538 12.13 1.871 12.915 2.465L8.232 5.174C7.947 5.341 7.804 5.578 7.804 5.911V12.804L7.804 12.803ZM11.999 15.228L9.207 13.659V10.332L11.999 8.763L14.792 10.332V13.659L11.999 15.228ZM13.794 22.453C12.795 22.453 11.869 22.12 11.084 21.526L15.766 18.817C16.052 18.65 16.194 18.413 16.194 18.08V11.187L18.167 12.328C18.333 12.423 18.405 12.566 18.405 12.756V17.985C18.405 20.528 16.432 22.453 13.794 22.453V22.453ZM8.161 17.153L3.621 14.539C2.314 13.778 1.434 12.162 1.434 10.593C1.434 8.763 2.528 7.123 4.215 6.434V11.853C4.215 12.186 4.358 12.423 4.643 12.59L10.585 16.036L8.636 17.153C8.47 17.248 8.327 17.248 8.161 17.153ZM7.9 21.051C5.214 21.051 3.241 19.031 3.241 16.535C3.241 16.345 3.265 16.155 3.288 15.965L7.971 18.674C8.256 18.841 8.541 18.841 8.826 18.674L14.792 15.228V17.486C14.792 17.676 14.721 17.819 14.554 17.914L10.015 20.528C9.397 20.885 8.66 21.051 7.899 21.051H7.9ZM13.794 23.879C16.67 23.879 19.07 21.835 19.617 19.126C22.279 18.436 23.99 15.941 23.99 13.398C23.99 11.734 23.277 10.118 21.994 8.953C22.113 8.454 22.184 7.955 22.184 7.456C22.184 4.057 19.427 1.514 16.242 1.514C15.6 1.514 14.982 1.609 14.364 1.823C13.295 0.777 11.821 0.111 10.205 0.111C7.329 0.111 4.929 2.155 4.382 4.865C1.72 5.554 0.008 8.05 0.008 10.593C0.008 12.257 0.721 13.873 2.005 15.038C1.886 15.537 1.815 16.036 1.815 16.535C1.815 19.934 4.572 22.477 7.757 22.477C8.398 22.477 9.016 22.382 9.634 22.168C10.704 23.214 12.178 23.879 13.794 23.879Z'],
  ['xai', 'M23.951 7.402V7.41C21.19 7.635 10.34 8.977 2.816 16.522H0.023L0.335 16.212C1.91 14.695 8.876 8.262 23.95 7.401L23.951 7.402ZM10.773 16.521H8.009L5.553 14.736H5.554C6.007 14.383 6.486 14.029 6.95 13.711L10.773 16.521ZM4.955 12.168C4.456 12.462 3.913 12.802 3.445 13.115L0.203 10.748H2.964L4.955 12.168Z'],
  ['openrouter', 'M16.778 1.844v1.919q-.569-.026-1.138-.032-.708-.008-1.415.037c-1.93.126-4.023.728-6.149 2.237-2.911 2.066-2.731 1.95-4.14 2.75-.396.223-1.342.574-2.185.798-.841.225-1.753.333-1.751.333v4.229s.768.108 1.61.333c.842.224 1.789.575 2.185.799 1.41.798 1.228.683 4.14 2.75 2.126 1.509 4.22 2.11 6.148 2.236.88.058 1.716.041 2.555.005v1.918l7.222-4.168-7.222-4.17v2.176c-.86.038-1.611.065-2.278.021-1.364-.09-2.417-.357-3.979-1.465-2.244-1.593-2.866-2.027-3.68-2.508.889-.518 1.449-.906 3.822-2.59 1.56-1.109 2.614-1.377 3.978-1.466.667-.044 1.418-.017 2.278.02v2.176L24 6.014Z'],
]);

const stripList = document.getElementById('strip-list');
const empty = document.getElementById('empty');
const sessionList = document.getElementById('sessions');
const providerToggles = document.getElementById('provider-toggles');
const here = document.getElementById('here');
const runCount = document.getElementById('run-count');
const fresh = document.getElementById('fresh');
const loupe = document.getElementById('loupe');
const loupeStage = document.getElementById('loupe-stage');
const loupeImage = document.getElementById('loupe-image');
const loupePrint = document.getElementById('loupe-print');
const loupePrompt = document.getElementById('loupe-prompt');
const themeInputs = [...document.querySelectorAll('.theme input')];
const deleteProject = document.getElementById('delete-project');
const clearGone = document.getElementById('clear-gone');
const confirmDialog = document.getElementById('confirm');
const confirmTitle = document.getElementById('confirm-title');
const confirmBody = document.getElementById('confirm-body');
const confirmFiles = document.getElementById('confirm-files');
const confirmCancel = document.getElementById('confirm-cancel');
const confirmDelete = document.getElementById('confirm-delete');
const frameSizeInput = document.getElementById('frame-size');
const toastRegion = document.getElementById('toasts');
const toastErrors = document.getElementById('toast-errors');
const toastNews = document.getElementById('toast-news');
const inspectorEditor = document.getElementById('inspector-editor');
const inspector = document.querySelector('.inspector');
const inspectorBar = inspector.querySelector('.pane-title');
const inspectorCollapse = document.getElementById('inspector-collapse');
const inspectorPill = document.getElementById('inspector-pill');
const inspectorPillImage = document.getElementById('inspector-pill-image');
const rail = document.getElementById('rail');
const railCollapse = document.getElementById('rail-collapse');
const railPill = document.getElementById('rail-pill');
const railPillProject = document.getElementById('rail-pill-project');
const film = document.getElementById('film');
const filmList = document.getElementById('film-list');

// The four providers run-all.sh can run, in the order a run's frames show in, with the names the
// page shows. A frame of any other provider comes after them.
const PROVIDERS = [['gemini', 'Gemini'], ['openai', 'OpenAI'], ['xai', 'xAI'], ['openrouter', 'OpenRouter']];
const PROVIDER_NAMES = new Map(PROVIDERS);
// The aspect ratios the editor offers: each one some provider's model draws. A run that recorded
// another, as the generate tool allows, offers its own as well.
const ASPECT_RATIOS = ['1:1', '2:3', '3:2', '3:4', '4:3', '4:5', '5:4', '9:16', '16:9', '21:9', '1:2', '2:1',
  '9:19.5', '19.5:9', '9:20', '20:9', '5:2', '1:4', '4:1', '1:8', '8:1'];
const SIZE_TIERS = ['1K', '2K', '4K'];
const GROUP_KEY = 'gallery-group';
const THEME_KEY = 'gallery-theme';
const PROVIDERS_OFF_KEY = 'gallery-providers-off';
const FRAME_SIZE_KEY = 'gallery-frame-size';
const SHAPES_KEY = 'gallery-image-shapes';
const RAIL_KEY = 'gallery-rail';
const INSPECTOR_KEY = 'gallery-inspector';
const INSPECTOR_AT_KEY = 'gallery-inspector-at';
// How many images' shapes the browser keeps: more than the server's 200 runs of four.
const SHAPES_MOST = 1000;
// The widest and the tallest shape a frame lays out at, width over height and its inverse: an
// image of a more extreme shape letterboxes onto the matte.
const RATIO_MOST = 4;
// The row height the Image size slider starts at (the slider's "size", as the saved key says).
const FRAME_SIZE_DEFAULT = 272;
// The slider's least height and its step. Its greatest stands for the runs column's width, one
// square image across.
const FRAME_SIZE_MIN = 96;
const FRAME_SIZE_STEP = 16;
// The largest saved size the page takes, wider than any runs column: a size saved in a wide window
// comes back whole when the window is wide again.
const FRAME_SIZE_MOST = 8192;
// Rows lower than this show less text: a failed frame only its status, no model line, no prompt.
const SMALL_FRAME = 200;
// A wheel event multiplies a size by e to the minus its pixels times a rate, counting at most so
// many pixels. A pinch arrives as a wheel event with ctrlKey set, as Ctrl+wheel does, in small
// steps of its own: PINCH_ZOOM follows the fingers and PINCH_MOST makes a Ctrl+wheel notch a step.
// Any other wheel event goes by WHEEL_ZOOM, so a trackpad swipe of a few hundred pixels zooms
// about twice and a mouse wheel's notch about a fifth.
const PINCH_ZOOM = 0.01;
const PINCH_MOST = 25;
const WHEEL_ZOOM = 0.002;
const WHEEL_MOST = 100;

const ON_MAC = /Mac/.test(navigator.platform);
const REVEAL_LABEL = ON_MAC ? 'Reveal in Finder' : 'Show in folder';
const RESEND_KEYS = ON_MAC ? '\u2318\u21a9' : 'Ctrl+\u21a9';
const COPY_KEYS = ON_MAC ? '\u2318C' : 'Ctrl+C';
const NO_RUNS = 'No image runs yet. Images from Claude Code show up here while they generate.';
const TITLE = 'Gallery \u00b7 Image Generation';
const LOUPE_MS = 200;
// How far the loupe zooms in: to this many times the image's actual size, one image pixel to eight
// pixels of the screen.
const LOUPE_ZOOM_MOST = 8;
// How far Shift and an arrow key move an image larger than the loupe: a tenth of the room it has.
const LOUPE_PAN_STEP = 0.1;
// How long a toast that reports no error stays: that a resend started, that a copy went to the
// clipboard, that the page is live again, that \ hid the panels.
const RESEND_TOAST_MS = 10000;
const COPY_TOAST_MS = 4000;
const LIVE_TOAST_MS = 3000;
const PANELS_TOAST_MS = 4000;
// How long a toast takes to come in or go, and how many capped toasts show at once: past that the
// oldest of them goes.
const TOAST_MS = 160;
const TOASTS_MOST = 4;
// How much of a prompt a toast quotes to name its run.
const RUN_LABEL_CHARS = 40;
// The lines the editor's prompt grows to with its text before it scrolls.
const EDITOR_ROWS = 16;
// The room the filmstrip leaves beside the current run's item when it scrolls it into view.
const FILM_MARGIN = 12;
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)');
const clock = new Intl.DateTimeFormat(undefined, { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
const dayAndClock = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' });
// When a run started, in full, as the inspector gives it.
const fullStamp = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' });

// run id -> { run, node, headKey, spine, spineAt, slot, frameList, frames: Map(provider -> { key, node }), roundSeen, editor, film }
const strips = new Map();
// The selected frame, { runId, name }, or null when no frame is in view; name is null for a run that
// has no frames, whose slot stands in for a frame. Kept by identity, never by node, since a snapshot
// can replace a frame's node. selectionIndex is its place among the frames in view, where the
// selection falls back to when its frame leaves the view.
let selection = null;
let selectionIndex = 0;
// What the inspector last drew, so a snapshot that changes nothing it shows leaves it, and the focus
// in it, alone. The inspector's two parts are replaced whole when it changes.
let inspectorKey = null;
// The frame the inspector shows, its run's id and provider, which decides whether the focus in it
// stays on the same control when it is redrawn.
let inspectorSubject = null;
let inspectorTop = document.getElementById('inspector-top');
let inspectorBottom = document.getElementById('inspector-bottom');
// Each image's size in pixels, by its address, once the inspector's preview of it has loaded.
const pixelSizes = new Map();
// The run whose item the filmstrip last scrolled into view.
let filmShows = null;
let runs = [];
let railKey = '';
let unseen = 0;
let firstSnapshot = true;
let loupeAt = null;
// True from openLoupe to closeLoupe. The open class, which fades the loupe in, follows two animation
// frames after the loupe shows; loupeOpening is the frame still to come.
let loupeOpen = false;
let loupeOpening = 0;
let loupeClosing = 0;
// The loupe's zoom, 1 at the size that fits, and how far the zoomed image is moved from where it
// sits fitted, in CSS pixels. Every image opens fitted.
let loupeZoom = { scale: 1, x: 0, y: 0 };
// Grayscale and flipped stay on from image to image until the loupe closes.
const loupeLook = { gray: false, flipped: false };
// A drag that pans the zoomed image: the pointer's last place and whether it has moved.
let loupeDrag = null;
// A pinch in Safari over the loupe: the zoom it started at, or null.
let loupeGesture = null;
// What the open delete dialog asks to delete: { ids, listed, empties, busy }, or null. listed maps
// each run id to the paths of the files the dialog said go with that run. empties is true when the
// runs are every run of the project in view, so the page goes back to All projects once they go.
let deleting = null;

function el(tag, attrs, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attrs || {})) {
    if (key === 'class') node.className = value;
    else if (key === 'text') node.textContent = value;
    else node.setAttribute(key, value);
  }
  for (const child of children) if (child) node.append(child);
  return node;
}

function icon(name) {
  return pathIcon(ICONS[name] || DRAWN_ICONS[name], 256);
}

// A provider's mark, which app.css sizes to the text beside it, or null for a provider with none.
function providerMark(name) {
  if (!PROVIDER_MARKS.has(name)) return null;
  const svg = pathIcon(PROVIDER_MARKS.get(name), 24);
  svg.setAttribute('class', 'provider-mark');
  return svg;
}

// One path, drawn in the text's color on a square of side size, hidden from screen readers.
function pathIcon(d, size) {
  const svg = document.createElementNS(SVG_NS, 'svg');
  svg.setAttribute('viewBox', '0 0 ' + size + ' ' + size);
  svg.setAttribute('fill', 'currentColor');
  svg.setAttribute('aria-hidden', 'true');
  const path = document.createElementNS(SVG_NS, 'path');
  path.setAttribute('d', d);
  svg.append(path);
  return svg;
}

// Auto leaves the color scheme to the system, through the stylesheet; Light and Dark pin it.
function applyTheme(choice) {
  if (choice === 'auto') delete document.documentElement.dataset.theme;
  else document.documentElement.dataset.theme = choice;
  for (const input of themeInputs) input.checked = input.value === choice;
}

// A browser that blocks site data throws on any use of localStorage. The page then starts on Auto,
// and a theme chosen on it lasts until the page reloads.
function savedTheme() {
  try {
    const saved = localStorage.getItem(THEME_KEY);
    return saved === 'light' || saved === 'dark' ? saved : 'auto';
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
    return 'auto';
  }
}

function rememberTheme(choice) {
  try {
    if (choice === 'auto') localStorage.removeItem(THEME_KEY);
    else localStorage.setItem(THEME_KEY, choice);
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

applyTheme(savedTheme());

// A browser that blocks site data starts with run spines and keeps a choice until reload.
function savedGroup() {
  try {
    return localStorage.getItem(GROUP_KEY) === 'day' ? 'day' : 'run';
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
    return 'run';
  }
}

function rememberGroup(choice) {
  try {
    if (choice === 'run') localStorage.removeItem(GROUP_KEY);
    else localStorage.setItem(GROUP_KEY, choice);
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

let grouping = savedGroup();
const dayGroups = new Map();
const groupInputs = document.querySelectorAll('input[name="group"]');
for (const input of groupInputs) input.checked = input.value === grouping;


// The providers turned off under Providers in the rail. Their frames hide, and so does a run left
// with no frame to show; deletes still act on whole runs. A provider outside the four has no toggle
// and always shows.
const providersOff = savedProvidersOff();

// A browser that blocks site data throws on any use of localStorage. The page then starts with every
// provider on, and a choice made on it lasts until the page reloads.
function savedProvidersOff() {
  try {
    const saved = localStorage.getItem(PROVIDERS_OFF_KEY) || '';
    return new Set(saved.split(',').filter(name => PROVIDER_NAMES.has(name)));
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
    return new Set();
  }
}

function rememberProvidersOff() {
  try {
    if (providersOff.size) localStorage.setItem(PROVIDERS_OFF_KEY, [...providersOff].join(','));
    else localStorage.removeItem(PROVIDERS_OFF_KEY);
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

function providerShown(name) {
  return !providersOff.has(name);
}

// A frame the wall and the filmstrip show: one from a provider turned on whose image is neither gone
// nor deleted. One whose image the server cannot tell is there (gone null) shows, saying so.
function frameShown(card) {
  return providerShown(card.name) && card.gone !== true && card.state !== 'deleted';
}

// A run with a frame to show. A gone run hides whole, its failed frames too, as Clear counts it; one
// with no frames, which has nothing to hide, counts as shown.
function runHasShownFrame(run) {
  return !run.gone && (!run.providers.length || run.providers.some(frameShown));
}

// A run in view: one of the project the rail picked (selected, or null for All projects) with a frame
// to show.
function runShown(run, selected) {
  return (selected === null || run.cwd === selected) && runHasShownFrame(run);
}

function setText(node, text) {
  if (node.textContent !== text) node.textContent = text;
}

function providerName(name) {
  return PROVIDER_NAMES.get(name) || name;
}

// A provider's place among the four, 1 to 4, or 0 for a provider outside them.
function providerRank(name) {
  return PROVIDERS.findIndex(([key]) => key === name) + 1;
}

// The providers' cards in the order of the four; any other provider after them.
function inProviderOrder(cards) {
  const order = card => providerRank(card.name) || PROVIDERS.length + 1;
  return [...cards].sort((a, b) => order(a) - order(b));
}

function seconds(ms) {
  return /^[0-9]+$/.test(ms) ? (Number(ms) / 1000).toFixed(1) + ' s' : '';
}

// "just now" and "4 min ago" within the hour, the clock within the day, then the date and the clock.
function relative(iso) {
  const at = new Date(iso);
  if (Number.isNaN(at.getTime())) return '';
  const minutes = Math.floor((Date.now() - at.getTime()) / 60000);
  if (minutes < 1) return 'just now';
  if (minutes < 60) return minutes + ' min ago';
  if (minutes < 24 * 60) return clock.format(at);
  return dayAndClock.format(at);
}

// "Updated 10 s ago", from when a live run last moved, as the sidebar's recency line reads.
function updatedAgo(ms) {
  const seconds = Math.max(0, Math.floor((Date.now() - ms) / 1000));
  const age = seconds < 60 ? seconds + ' s' : seconds < 3600 ? Math.floor(seconds / 60) + ' min' : Math.floor(seconds / 3600) + ' h';
  return 'Updated ' + age + ' ago';
}

// The time since a frame's round began, as its caption counts it while it works: "18 s" within the
// minute, then "4:02".
function elapsed(since) {
  if (Number.isNaN(since)) return '';
  const spent = Math.max(0, Math.floor((Date.now() - since) / 1000));
  return spent < 60 ? spent + ' s' : Math.floor(spent / 60) + ':' + String(spent % 60).padStart(2, '0');
}

// The time left on a retry offer, as m:ss.
function timeLeft(endsMs) {
  const left = Math.max(0, Math.ceil((endsMs - Date.now()) / 1000));
  return Math.floor(left / 60) + ':' + String(left % 60).padStart(2, '0');
}

function imageUrl(run, card) {
  return 'img/' + [run.id, card.name, String(card.image.n)].map(encodeURIComponent).join('/');
}

// A refusal shows as an error toast from source, a run's or a frame's { key, about }, and a new
// request takes back the one it showed before. unanswered is the error when no answer comes back: a
// request cut off with the server it reached may still have done its work.
async function post(url, button, source, unanswered = 'Could not reach the gallery server.') {
  button.disabled = true;
  button.setAttribute('aria-busy', 'true');
  dismissToast(source.key);
  try {
    const response = await fetch(url, { method: 'POST' });
    const answer = await response.json().catch(() => ({}));
    if (!response.ok) toast(source.key, answer.error || 'The server answered ' + response.status + '.', { about: source.about, error: true });
  } catch (error) {
    toast(source.key, unanswered, { about: source.about, error: true });
  } finally {
    button.disabled = false;
    button.removeAttribute('aria-busy');
  }
}

// sourceOf gives null once the image's run has left the page, and the click then does nothing.
function revealButton(urlOf, sourceOf) {
  const button = el('button', { type: 'button', class: 'act', 'aria-label': REVEAL_LABEL, 'data-key': 'reveal' }, icon('folder-open'));
  button.addEventListener('click', () => {
    const source = sourceOf();
    if (source) post(urlOf().replace(/^img\//, 'reveal/'), button, source);
  });
  return button;
}

function fullSizeLink(url) {
  return el('a', { class: 'act', href: url, target: '_blank', rel: 'noopener', 'aria-label': 'Open full size', 'data-key': 'full' }, icon('arrows-out'));
}

// ── Frames ───────────────────────────────────────────────────────

// When a frame's round began: the run's start for the first round, the moment this page first saw
// a later one.
function roundBegan(run, card, entry) {
  const round = card.name + '/' + card.round;
  if (!entry.roundSeen.has(round)) entry.roundSeen.set(round, card.round > 0 ? Date.now() : Date.parse(run.started_at));
  return entry.roundSeen.get(round);
}

// "Attempt 3 of 4" from a retrying record's "2/3", which counts retries: retry 2 of at most 3 is
// the third request of at most four.
function retryWords(attempt) {
  const match = /^([0-9]+)\/([0-9]+)$/.exec(attempt);
  return match ? 'Attempt ' + (Number(match[1]) + 1) + ' of ' + (Number(match[2]) + 1) : '';
}

// A frame at work: what it is doing, in the middle, over the usual time or the retry under way, and
// a rule along its foot that fills over the usual time from when its round began. No usual time,
// no rule.
function waitingPlate(run, card, frame) {
  const retrying = card.state === 'retrying';
  const label = retrying ? 'Retrying' : card.state === 'waiting' ? 'Waiting' : 'Generating';
  const sub = retrying ? retryWords(card.attempt) : card.usual_ms ? 'usually ~' + Math.round(card.usual_ms / 1000) + ' s' : '';
  const parts = [el('span', { class: 'pending' },
    el('span', { class: 'pending-label', text: label }),
    sub ? el('span', { class: 'pending-sub', text: sub }) : null)];
  if (!card.usual_ms) return parts;
  const began = roundBegan(run, card, frame.entry);
  const spent = Number.isNaN(began) ? 0 : Math.max(0, Date.now() - began);
  const bar = el('span', { class: 'bar', 'aria-hidden': 'true' });
  bar.style.setProperty('--usual', card.usual_ms + 'ms');
  bar.style.setProperty('--delay', -spent + 'ms');
  bar.style.setProperty('--at', String(Math.min(0.92, spent / card.usual_ms)));
  parts.push(bar);
  return parts;
}

// A provider can finish without naming a file; its frame then stays empty. A frame whose image the
// server says is gone draws as gone without asking for it; one whose image fails to load turns so.
// One whose image the server cannot tell is there, which its image route refuses too, says it can't
// be shown; its delete dialog lists the file as kept with the reason, or a symlink as the link it removes.
// The image sits in the frame's button, which selects it; a drag on it takes the image out.
function imagePlate(run, card, frame) {
  if (!card.image) return [];
  if (card.gone) return gonePlate(run, card, frame);
  if (card.gone === null) return barPlate(run, card, frame, MISSING_WORDS.unknown);
  const url = imageUrl(run, card);
  const image = el('img', { alt: providerName(card.name) + ' image for: ' + run.prompt, loading: 'lazy', decoding: 'async' });
  image.addEventListener('load', () => {
    image.classList.add('shown');
    learnShape(url, image, frame.node);
  }, { once: true });
  image.addEventListener('error', () => {
    frame.plate.replaceChildren(...gonePlate(run, card, frame));
    renderInspector();
  }, { once: true });
  image.src = url;
  return [image];
}

// A frame whose image is no longer on disk says so on its plate.
function gonePlate(run, card, frame) {
  return barPlate(run, card, frame, MISSING_WORDS.gone);
}

// What a frame with no image to show says on its plate and in the inspector.
const MISSING_WORDS = { gone: 'moved or deleted', unknown: 'can\u2019t be shown' };

// A frame with no image to show: text on its plate saying why. The missing class keeps the loupe
// off it; its delete is in the inspector.
function barPlate(run, card, frame, text) {
  frame.node.classList.add('missing');
  frame.plate.setAttribute('aria-label', providerName(card.name) + ': ' + text);
  return [el('span', { class: 'gone', text })];
}

// A JSON string's contents as text; as written, when they do not parse.
function jsonText(contents) {
  try {
    return JSON.parse('"' + contents + '"');
  } catch (error) {
    return contents;
  }
}

// A provider's error file, read for its plate. The provider scripts write "<Provider> API returned
// HTTP <status>: <message>", the message being the API's error.message or, when it has none, the
// whole response body, sometimes ending "(after N retries)"; their other failures are free text
// with no status. The server cuts a long file short, so a body here can be partial JSON and is read
// by pattern, not parsed. Gives the status and any error code the text names ("Error" when it names
// no status), the message without the prefix, and the whole text.
function readError(text) {
  const full = text.trim();
  const status = /\bHTTP ([0-9]{3})\b/.exec(full);
  const code = /"code"\s*:\s*"([A-Za-z][\w.-]*)"/.exec(full);
  let summary = full.split(/\n\s*\n/)[0].replace(/^[^\n]*?\bHTTP [0-9]{3}\)?:\s*/, '');
  const message = /"(?:message|error)"\s*:\s*"((?:[^"\\]|\\.)*)"/.exec(summary);
  if (/^[{[]/.test(summary) && message) summary = jsonText(message[1]);
  summary = summary.trim();
  return {
    code: [status ? 'HTTP ' + status[1] : 'Error', code ? code[1] : null].filter(Boolean).join(' \u00b7 '),
    summary: summary.charAt(0).toUpperCase() + summary.slice(1),
    full,
  };
}

// A failed frame's plate: the status and code, and the message cut to a few lines. Its Retry and the
// whole error text are in the inspector.
function errorPlate(run, card, frame) {
  const error = readError(card.error || '');
  frame.plate.title = error.summary || error.code;
  const message = error.summary
    ? el('span', { class: 'message', text: error.summary })
    : el('span', { class: 'message quiet', text: 'The provider saved no error text.' });
  return [el('span', { class: 'failure' }, el('span', { class: 'code', text: error.code }), message)];
}

// The seconds a frame at work has been at it, counted up by the page's clock.
function elapsedSecs(run, card, entry) {
  const began = roundBegan(run, card, entry);
  return el('span', { class: 'secs', 'data-since': String(began), text: elapsed(began) });
}

// What each frame state draws on its plate and at the right of its caption.
const FRAME_STATES = {
  waiting: { plate: waitingPlate, secs: elapsedSecs },
  querying: { plate: waitingPlate, secs: elapsedSecs },
  retrying: { plate: waitingPlate, secs: elapsedSecs },
  complete: { plate: imagePlate, secs: (run, card) => el('span', { class: 'secs', text: seconds(card.ms) }) },
  error: { plate: errorPlate, secs: () => el('span', { class: 'secs', text: 'Failed' }) },
  interrupted: { plate: () => [el('span', { class: 'stopped-label', text: 'Stopped' })], secs: () => el('span', { class: 'secs' }) },
  deleted: { plate: () => [], secs: () => el('span', { class: 'secs' }) },
};

function frameState(run, card) {
  const state = FRAME_STATES[card.state];
  if (!state) throw new Error('unknown frame state "' + card.state + '" for ' + card.name + ' in run ' + run.id);
  return state;
}

// The loupe's facts line for a frame with an image: provider, model, seconds.
function printParts(run, card) {
  return [
    el('span', { class: 'provider', text: providerName(card.name) }),
    card.model ? el('span', { class: 'model', text: card.model }) : null,
    card.ms ? el('span', { text: seconds(card.ms) }) : null,
  ].filter(Boolean);
}

// What a frame's plate says to a screen reader when it shows no image, by its state.
const FRAME_WORDS = {
  waiting: 'waiting',
  querying: 'generating',
  retrying: 'retrying',
  complete: 'no image',
  error: 'failed',
  interrupted: 'stopped',
  deleted: 'deleted',
};

// A frame: its plate at the frame's shape, one button that selects the frame, holding what its state
// draws, and its caption, on the plate of a frame without an image and in the veil of one with an
// image. Only the selected frame's plate is a tab stop (showSelection); the arrow keys move between
// them.
function frameNode(run, card, entry) {
  const plate = el('button', { type: 'button', class: 'plate', 'data-key': 'pick', tabindex: '-1' });
  const node = el('li', { class: 'frame', 'data-state': card.state, 'data-provider': card.name });
  node.style.setProperty('--ratio', String(frameRatio(run, card)));
  const frame = { node, plate, entry };
  const state = frameState(run, card);
  plate.setAttribute('aria-label', providerName(card.name) + ': ' + FRAME_WORDS[card.state]);
  plate.append(...state.plate(run, card, frame));
  if (plate.querySelector('img')) plate.removeAttribute('aria-label');
  const caption = el('p', { class: 'caption' },
    el('span', { class: 'provider' }, providerMark(card.name), providerName(card.name)),
    state.secs(run, card, entry),
    card.model ? el('span', { class: 'model', text: card.model }) : null);
  const imaged = card.state === 'complete' && card.image && card.gone !== null && !card.gone;
  node.append(el('div', { class: 'tile' }, plate, imaged ? el('div', { class: 'veil' }, caption) : caption));
  return node;
}

function hasImage(entry, card) {
  return card.state === 'complete' && card.image && !entry.frames.get(card.name).node.classList.contains('missing');
}

// ── Runs ─────────────────────────────────────────────────────────

// A run's state, as the dot and word that open its line say it. A finished run failed when no
// provider brought back an image and at least one said why; one with any image, a deleted one
// included, is done, its failed frames marked on their own.
const RUN_STATES = {
  working: { word: 'Working' },
  done: { word: 'Done' },
  failed: { word: 'Failed' },
  stopped: { word: 'Stopped' },
};

function runState(run) {
  if (run.status === 'live') return 'working';
  if (run.status === 'interrupted') return 'stopped';
  if (run.status !== 'done') throw new Error('unknown run status "' + run.status + '" for run ' + run.id);
  const imaged = run.providers.some(card => card.image || card.state === 'deleted');
  const failed = run.providers.some(card => card.state === 'error') && !imaged;
  return failed ? 'failed' : 'done';
}

// The run's offer to retry its failed providers, at the top of the inspector while it lasts: it ends
// within seconds, so it shows before anything else of the run.
function offerNode(run) {
  return run.retry && run.retry.length ? el('div', { class: 'tools' }, retryOffer(run)) : null;
}

// The offer to retry a run's failed providers, with the time left on it.
function retryOffer(run) {
  const left = run.retry_seconds && run.retry_ends_ms
    ? el('span', { class: 'left', 'data-ends': String(run.retry_ends_ms), text: timeLeft(run.retry_ends_ms) })
    : null;
  const button = el('button', { type: 'button', class: 'retry', 'data-key': 'retry', 'aria-label': 'Retry failed: ' + run.retry.map(providerName).join(', ') + ' \u00b7 ' + runLabel(run) },
    el('span', { text: 'Retry failed' }), left);
  button.addEventListener('click', () => post('retry/' + encodeURIComponent(run.id), button, { key: 'run:' + run.id, about: runLabel(run) }));
  return el('span', { class: 'offer' }, button);
}

// Every copy, of a prompt or of an image, reports in the one copy toast, so the newest says what the
// clipboard holds.
async function copyPrompt(entry) {
  const about = runLabel(entry.run);
  try {
    await navigator.clipboard.writeText(entry.run.prompt);
    toast('copy', 'Copied the prompt.', { about, lasts: COPY_TOAST_MS });
  } catch (error) {
    toast('copy', 'Could not copy the prompt: ' + error.message, { about, error: true });
  }
}

// Replaces a node, keeping keyboard focus on the control of the same data-key in its successor.
function swap(old, next) {
  const focused = old.contains(document.activeElement) && document.activeElement.dataset.key;
  old.replaceWith(next);
  if (focused) {
    const again = next.querySelector('[data-key="' + CSS.escape(focused) + '"]');
    if (again) again.focus();
  }
}

// A run: its spine, its retry offer for Day mode, the slot that stands in for a frame while the run
// has none, and its frames. The spine stands over the wall, so it is never redrawn with a frame. A
// click on the spine selects the run's first frame in view.
function newStrip(run) {
  const frameList = el('ol', { class: 'frames' });
  const node = el('li', { class: 'strip', 'data-id': run.id });
  const spine = el('button', { type: 'button', class: 'spine', tabindex: '-1', 'data-key': 'spine' });
  const dayOffer = el('div', { class: 'day-offer', hidden: '' });
  const slot = el('div', { class: 'run-slot', hidden: '' },
    el('button', { type: 'button', class: 'plate', 'data-key': 'pick', tabindex: '-1' }, el('span', { class: 'gone', text: 'No frames' })));
  const entry = { run, node, headKey: '', spine, spineAt: { left: 0, top: 0, height: 0 }, dayOffer, slot, frameList,
    frames: new Map(), roundSeen: new Map(), editor: null, film: newFilmItem(run) };
  node.append(el('article', { 'aria-label': runLabel(run) }, spine, dayOffer, slot, frameList));
  spine.addEventListener('click', () => selectRun(entry, {}));
  entry.film.pick.addEventListener('click', () => selectRun(entry, { scroll: 'run', focus: 'film' }));
  updateStrip(entry, run);
  return entry;
}

function updateStrip(entry, run) {
  entry.run = run;
  const state = runState(run);
  entry.node.dataset.state = state;
  const headKey = JSON.stringify([state, run.prompt, run.session, run.cwd, run.started_at, run.retry, run.retry_ends_ms, run.problem, run.resendable]);
  if (headKey !== entry.headKey) {
    entry.headKey = headKey;
    drawSpine(entry, run, state);
    drawDayOffer(entry, run);
    if (entry.editor && !run.resendable) closeEditor(entry);
  }
  const seen = new Set();
  let previous = null;
  for (const card of inProviderOrder(run.providers)) {
    seen.add(card.name);
    const key = JSON.stringify(card);
    let frame = entry.frames.get(card.name);
    if (!frame || frame.key !== key) {
      const node = frameNode(run, card, entry);
      if (frame) swap(frame.node, node);
      frame = { key, node };
      entry.frames.set(card.name, frame);
    }
    const slot = previous ? previous.nextSibling : entry.frameList.firstChild;
    if (slot !== frame.node) entry.frameList.insertBefore(frame.node, slot);
    previous = frame.node;
  }
  for (const [name, frame] of entry.frames) {
    if (!seen.has(name)) {
      frame.node.remove();
      entry.frames.delete(name);
    }
  }
  updateFilmItem(entry);
}

// ── Filmstrip ────────────────────────────────────────────────────

// A run's place in the filmstrip: one button that selects the run's first frame, holding a thumbnail
// per frame over the run's state and when it started. Only the current run's button is a tab stop.
function newFilmItem(run) {
  const thumbs = el('span', { class: 'film-thumbs' });
  const line = el('span', { class: 'film-line' });
  const pick = el('button', { type: 'button', class: 'film-pick', tabindex: '-1', 'data-key': 'film' }, thumbs, line);
  return { node: el('li', { class: 'film-run', 'data-id': run.id }, pick), pick, thumbs, line, key: '' };
}

// Redraws a run's filmstrip button when its state, its prompt or a frame's image changes. The button
// is named by the run's prompt and state; its thumbnails are decoration.
function updateFilmItem(entry) {
  const run = entry.run;
  const state = runState(run);
  const cards = inProviderOrder(run.providers);
  const key = JSON.stringify([state, run.prompt, run.session, run.started_at, cards.map(card => [card.name, card.state, card.image ? card.image.n : null, card.gone])]);
  if (key === entry.film.key) return;
  entry.film.key = key;
  entry.film.pick.setAttribute('aria-label', runLabel(run) + ', ' + RUN_STATES[state].word);
  entry.film.pick.title = run.prompt || run.session || run.id;
  entry.film.thumbs.replaceChildren(...cards.map(card => filmThumb(run, card)));
  const when = relative(run.started_at);
  entry.film.line.replaceChildren(...[
    el('span', { class: 'film-state ' + state, text: state === 'done' ? '' : RUN_STATES[state].word }),
    when ? el('time', { class: 'when', datetime: run.started_at, text: when }) : null,
  ].filter(Boolean));
}

// A frame in the filmstrip: its image, cropped to the square, or a mark for a frame without one: a
// dot while it works, a cross when it failed, hatching when it stopped and a dash when its image
// cannot be shown or fails to load. It shows while its frame does (frameShown). The image drags out
// as itself, as the wall's do (the dragstart handler).
function filmThumb(run, card) {
  const thumb = el('span', { class: 'thumb', 'data-provider': card.name, 'data-state': card.state });
  thumb.hidden = !frameShown(card);
  if (card.state === 'error') thumb.append(icon('x'));
  if (card.state !== 'complete' || !card.image) return thumb;
  if (card.gone || card.gone === null) {
    thumb.classList.add('missing');
    return thumb;
  }
  const image = el('img', { alt: '', loading: 'lazy', decoding: 'async' });
  image.addEventListener('error', () => {
    image.remove();
    thumb.classList.add('missing');
  }, { once: true });
  image.src = imageUrl(run, card);
  thumb.append(image);
  return thumb;
}

// Scrolls the filmstrip across just far enough to show a run's item.
function keepInFilm(entry) {
  const box = entry.film.node.getBoundingClientRect();
  const strip = film.getBoundingClientRect();
  if (box.left < strip.left) film.scrollLeft -= strip.left - box.left + FILM_MARGIN;
  else if (box.right > strip.right) film.scrollLeft += box.right - strip.right + FILM_MARGIN;
}

// The filmstrip's height, which the frames' scroll margin and the toasts keep clear of; none while it
// is hidden.
new ResizeObserver(() => document.documentElement.style.setProperty('--film-height', film.offsetHeight + 'px')).observe(film);

// A mouse wheel turned over the filmstrip scrolls it across, as a trackpad's sideways swipe and
// Shift+wheel do already, while it has more runs than it shows.
film.addEventListener('wheel', event => {
  if (event.ctrlKey || event.metaKey || event.shiftKey || event.deltaX || !event.deltaY || film.scrollWidth <= film.clientWidth) return;
  event.preventDefault();
  film.scrollLeft += event.deltaY * (event.deltaMode === WheelEvent.DOM_DELTA_LINE ? 16 : event.deltaMode === WheelEvent.DOM_DELTA_PAGE ? film.clientWidth : 1);
}, { passive: false });

// Left and Right in the filmstrip step to the newer and the older run, the focus staying in the strip.
const FILM_KEYS = { ArrowLeft: -1, ArrowRight: 1 };
filmList.addEventListener('keydown', event => {
  const step = FILM_KEYS[event.key];
  if (!step || event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return;
  event.preventDefault();
  stepRun(step);
});

// ── Wall ─────────────────────────────────────────────────────────

// The shapes of the images this browser has loaded, width over height, by image address (img/,
// the run, the provider and the image's number: no token), kept across reloads so a wall drawn again
// lays out at once. The newest SHAPES_MOST are kept.
const shapes = savedShapes();
// Frames whose image just told its shape, waiting for the next animation frame to take it.
const shapesToApply = new Map();

// A browser that blocks site data throws on any use of localStorage; one whose saved shapes do not
// parse starts with none. Either way the wall lays out from the shapes the runs asked for until
// each image loads.
function savedShapes() {
  try {
    const saved = JSON.parse(localStorage.getItem(SHAPES_KEY) || '{}');
    if (typeof saved !== 'object' || saved === null || Array.isArray(saved)) return new Map();
    return new Map(Object.entries(saved).filter(([, ratio]) => typeof ratio === 'number' && ratio > 0 && Number.isFinite(ratio)));
  } catch (error) {
    if (!(error instanceof DOMException) && !(error instanceof SyntaxError)) throw error;
    return new Map();
  }
}

function rememberShapes() {
  for (const url of [...shapes.keys()].slice(0, -SHAPES_MOST)) shapes.delete(url);
  try {
    localStorage.setItem(SHAPES_KEY, JSON.stringify(Object.fromEntries(shapes)));
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

// A run's aspect ratio, "16:9", as width over height, or null when it recorded none.
function askedRatio(text) {
  const match = /^([0-9]+(?:\.[0-9]+)?):([0-9]+(?:\.[0-9]+)?)$/.exec(text || '');
  return match && Number(match[1]) > 0 && Number(match[2]) > 0 ? Number(match[1]) / Number(match[2]) : null;
}

function boundedRatio(ratio) {
  return Math.min(RATIO_MOST, Math.max(1 / RATIO_MOST, ratio));
}

// The shape a frame lays out at: its image's own once this browser has seen it, else the run's
// aspect ratio, else square. A frame that shows text instead of an image is at least square, so the
// text has room.
function frameRatio(run, card) {
  const learned = card.image ? shapes.get(imageUrl(run, card)) : undefined;
  const ratio = boundedRatio(learned || askedRatio(run.aspect_ratio) || 1);
  const pending = card.state === 'waiting' || card.state === 'querying' || card.state === 'retrying';
  const imaged = card.state === 'complete' && card.image && card.gone !== null && !card.gone;
  return pending || imaged ? ratio : Math.max(1, ratio);
}

// Takes the shape an image showed once it loaded, for its node (its frame on the wall, or the
// inspector's preview of it) and for the next time.
function learnShape(url, image, node) {
  const ratio = image.naturalWidth / image.naturalHeight;
  if (!(ratio > 0 && Number.isFinite(ratio))) return;
  shapes.delete(url);
  shapes.set(url, ratio);
  if (!shapesToApply.size) requestAnimationFrame(applyShapes);
  shapesToApply.set(node, boundedRatio(ratio));
}

// Every shape learned since the last frame in one layout, keeping in place what is on screen.
function applyShapes() {
  const anchor = scrollAnchor();
  for (const [node, ratio] of shapesToApply) node.style.setProperty('--ratio', String(ratio));
  shapesToApply.clear();
  rememberShapes();
  layWall();
  keepPlace(anchor);
}

// A run's first frame the filters show, or null when they show none.
function leadOf(entry) {
  for (const node of entry.frameList.children) if (!node.hidden) return node;
  return null;
}

// Gives each run in view its lead, the frame (or the slot of a run that shows none) that holds its
// spine, then stands each spine in its lead's room, as tall as the lead. In Day mode only a run whose
// retry offer shows has a room, and the offer stands in it: inside the lead, the row cannot wrap
// between them. All the classes first, then all the reads, then all the writes: one layout.
function layWall() {
  const leads = [];
  for (const entry of strips.values()) {
    if (entry.node.hidden) continue;
    const lead = leadOf(entry);
    entry.slot.hidden = lead !== null;
    const roomy = grouping === 'run' || !entry.dayOffer.hidden;
    for (const node of entry.frameList.children) node.classList.toggle('lead', roomy && node === lead);
    if (roomy) leads.push([entry, lead || entry.slot]);
  }
  if (!leads.length) return;
  const list = stripList.getBoundingClientRect();
  const boxes = leads.map(([entry, lead]) => [entry, lead.getBoundingClientRect()]);
  for (const [entry, box] of boxes) {
    entry.spineAt = { left: box.left - list.left, top: box.top - list.top, height: box.height };
    const stand = grouping === 'run' ? entry.spine : entry.dayOffer;
    stand.style.left = entry.spineAt.left + 'px';
    stand.style.top = entry.spineAt.top + 'px';
    stand.style.height = entry.spineAt.height + 'px';
  }
}

// The spine's contents: the state's mark, the retry offer with its time left while it is open, when
// the run started (which the page's clock keeps current) and the start of the prompt, which the
// stylesheet cuts to the spine's length. Its name says the same in words.
function drawSpine(entry, run, state) {
  const offered = Boolean(run.retry && run.retry.length);
  const when = relative(run.started_at);
  entry.spine.className = 'spine ' + state + (offered ? ' offer' : '');
  entry.spine.setAttribute('aria-label', RUN_STATES[state].word + ' run ' + runLabel(run) + (offered ? ', retry offered' : ''));
  entry.spine.replaceChildren(...[
    el('span', { class: 'dot', 'aria-hidden': 'true' }),
    offered ? el('span', { class: 'spine-offer' }, 'Retry ',
      run.retry_seconds && run.retry_ends_ms ? el('span', { class: 'left', 'data-ends': String(run.retry_ends_ms), text: timeLeft(run.retry_ends_ms) }) : null) : null,
    when ? el('time', { class: 'when', datetime: run.started_at, text: when }) : null,
    el('span', { class: 'words', text: run.prompt ? run.prompt.replace(/\s+/g, ' ').trim() : run.session || run.id }),
  ].filter(Boolean));
}

// The run's retry offer in Day mode, where no spine shows: the inspector's Retry failed button with
// its time left, in the room of the run's first frame where the spine stands in Run mode (layWall), so
// the offer is seen and pressed without selecting the run. arrangeRuns shows it in Day mode alone. A button that had the focus hands it to its successor,
// or, once the offer has closed, to the selected frame.
function drawDayOffer(entry, run) {
  const next = el('div', { class: 'day-offer' }, run.retry && run.retry.length ? retryOffer(run) : null);
  const focused = entry.dayOffer.contains(document.activeElement);
  next.hidden = entry.dayOffer.hidden;
  swap(entry.dayOffer, next);
  entry.dayOffer = next;
  if (focused && !next.contains(document.activeElement)) focusSelected();
}

// ── Resending ────────────────────────────────────────────────────

// Opens the editor that resends a run's prompt in place of the prompt: the prompt to edit, the aspect
// ratio and size tier the run recorded, a chip per provider with the run's own pressed, Cancel and Resend. It sits in the inspector in a slot of its own,
// beside the parts a snapshot redraws, not in them, so what is typed, and the caret, stay alone.
function openEditor(entry) {
  if (entry.editor) {
    entry.editor.prompt.focus();
    return;
  }
  const run = entry.run;
  const prompt = el('textarea', { class: 'editor-prompt', 'aria-label': 'Prompt', rows: '3' });
  prompt.value = run.prompt;
  const own = new Set(run.providers.map(card => card.name));
  const chips = PROVIDERS.map(([key, name]) => el('button', { type: 'button', class: 'chip', 'data-provider': key, 'aria-pressed': String(own.has(key)), text: name }));
  const cancel = el('button', { type: 'button', class: 'cancel', text: 'Cancel' });
  const send = el('button', { type: 'button', class: 'send' }, el('span', { text: 'Resend' }), el('kbd', { 'aria-hidden': 'true', text: RESEND_KEYS }));
  const ratios = run.aspect_ratio && !ASPECT_RATIOS.includes(run.aspect_ratio) ? [run.aspect_ratio, ...ASPECT_RATIOS] : ASPECT_RATIOS;
  const aspectRatio = shapeSelect('editor-ratio-' + run.id, ratios, run.aspect_ratio);
  const size = shapeSelect('editor-size-' + run.id, SIZE_TIERS, run.size);
  const node = el('div', { class: 'editor' },
    prompt,
    el('div', { class: 'editor-shape' },
      el('label', { for: aspectRatio.id, text: 'Aspect ratio' }), aspectRatio,
      el('label', { for: size.id, text: 'Size' }), size),
    el('div', { class: 'editor-bar' }, el('span', { class: 'chips', role: 'group', 'aria-label': 'Providers' }, ...chips), cancel, send),
    el('p', { class: 'editor-note', text: 'Starts a new run in ' + (run.session || run.cwd) + '. Claude won\u2019t see its results.' }));
  const editor = { node, prompt, aspectRatio, size, chips, cancel, send, busy: false };
  for (const chip of chips) {
    chip.addEventListener('click', () => {
      chip.setAttribute('aria-pressed', String(chip.getAttribute('aria-pressed') !== 'true'));
      readyToSend(editor);
    });
  }
  prompt.addEventListener('input', () => {
    fitPrompt(prompt);
    readyToSend(editor);
  });
  node.addEventListener('keydown', event => {
    if (event.key === 'Escape' && !editor.busy) {
      event.preventDefault();
      closeEditor(entry);
    } else if (event.key === 'Enter' && (ON_MAC ? event.metaKey : event.ctrlKey) && !send.disabled) {
      event.preventDefault();
      resend(entry);
    }
  });
  cancel.addEventListener('click', () => closeEditor(entry));
  send.addEventListener('click', () => resend(entry));
  entry.editor = editor;
  readyToSend(editor);
  placeEditor();
  // Sized once it is on the page, which gives it a scroll height; it opens at the prompt's start.
  fitPrompt(prompt);
  prompt.focus();
  prompt.setSelectionRange(0, 0);
  prompt.scrollTop = 0;
}

// Fits the editor's prompt to its text, from the stylesheet's least height up to EDITOR_ROWS lines,
// past which it scrolls. Its box is border-box, so its height counts its padding and border, and its
// scroll height its padding alone.
function fitPrompt(prompt) {
  const style = getComputedStyle(prompt);
  const border = parseFloat(style.borderTopWidth) + parseFloat(style.borderBottomWidth);
  const most = EDITOR_ROWS * parseFloat(style.lineHeight) + parseFloat(style.paddingTop) + parseFloat(style.paddingBottom) + border;
  prompt.style.height = 'auto';
  const wanted = prompt.scrollHeight + border;
  prompt.style.height = Math.min(wanted, most) + 'px';
  prompt.style.overflowY = wanted > most ? 'auto' : 'hidden';
}

// A select of values, the first option the providers' own default, with chosen selected: null
// selects the default.
function shapeSelect(id, values, chosen) {
  const select = el('select', { id, class: 'editor-select' }, el('option', { value: '', text: 'Provider default' }),
    ...values.map(value => el('option', { value, text: value })));
  select.value = chosen || '';
  return select;
}

// Puts the selected run's open editor in the inspector's editor slot in place of its prompt, or
// brings the prompt back. A run's editor stays open while another run is selected, out of the page,
// and comes back with what was typed when its run is selected again. An editor that leaves the slot
// with the focus in it, as when its run leaves the page, leaves the focus on the slot, where the keys
// do nothing, so the rest of what was being typed neither moves the selection nor resizes the rows.
function placeEditor() {
  const entry = selection && strips.get(selection.runId);
  const editor = entry ? entry.editor : null;
  const typing = inspectorEditor.contains(document.activeElement);
  if (editor && editor.node.parentNode !== inspectorEditor) inspectorEditor.replaceChildren(editor.node);
  else if (!editor && inspectorEditor.firstChild) inspectorEditor.replaceChildren();
  if (typing && !inspectorEditor.contains(document.activeElement)) inspectorEditor.focus({ preventScroll: true });
  const prompt = inspectorTop.querySelector('.inspector-prompt');
  if (prompt) prompt.hidden = editor !== null;
  const button = inspectorTop.querySelector('.edit-prompt');
  if (button) button.setAttribute('aria-expanded', String(editor !== null));
}

// The focus, when it was in the editor or dropped with a button the editor disabled, goes to Edit
// prompt, or to the runs when the run can no longer be resent.
function closeEditor(entry) {
  dismissToast('editor:' + entry.run.id);
  const focused = entry.editor.node.contains(document.activeElement) || document.activeElement === document.body;
  entry.editor.node.remove();
  entry.editor = null;
  placeEditor();
  if (!focused) return;
  const button = inspectorTop.querySelector('.edit-prompt');
  (button || document.getElementById('strips')).focus();
}

// Resend waits for a prompt that is not blank and at least one provider, and for no resend in flight.
function readyToSend(editor) {
  const chosen = editor.chips.some(chip => chip.getAttribute('aria-pressed') === 'true');
  editor.send.disabled = editor.busy || !editor.prompt.value.trim() || !chosen;
  editor.cancel.disabled = editor.busy;
}

// Sends the edited prompt, the chosen aspect ratio and size tier, and the chosen providers. The server answers once the new run has started,
// which the next snapshot shows at the top; the editor closes then. When run-all.sh is still starting
// as the server stops waiting, the editor closes too and a toast says the resend started. Otherwise it
// stays open, with the server's reason in an error toast until it closes, so nothing is resent without
// the page saying what became of it.
async function resend(entry) {
  const editor = entry.editor;
  const providers = editor.chips.filter(chip => chip.getAttribute('aria-pressed') === 'true').map(chip => chip.dataset.provider);
  editor.busy = true;
  editor.send.setAttribute('aria-busy', 'true');
  dismissToast('editor:' + entry.run.id);
  readyToSend(editor);
  let failure = null;
  let pending = false;
  try {
    const response = await fetch('resend/' + encodeURIComponent(entry.run.id), {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ prompt: editor.prompt.value, providers, aspect_ratio: editor.aspectRatio.value || null, size: editor.size.value || null }),
    });
    const answer = await response.json().catch(() => ({}));
    if (!response.ok) failure = answer.error || 'The server answered ' + response.status + '.';
    else pending = answer.pending === true;
  } catch (error) {
    failure = 'Could not reach the gallery server.';
  }
  editor.busy = false;
  editor.send.removeAttribute('aria-busy');
  if (entry.editor !== editor) return;
  if (failure === null) {
    closeEditor(entry);
    if (pending) toast('resend:' + entry.run.id, 'The resend started and will appear in the gallery.', { about: runLabel(entry.run), lasts: RESEND_TOAST_MS });
    return;
  }
  toast('editor:' + entry.run.id, failure, { about: runLabel(entry.run), error: true, capped: false });
  readyToSend(editor);
  // Resend was disabled while the request was out, which drops the focus it had; it goes back to the
  // prompt, so Escape and another try work from the keyboard.
  if (document.activeElement === document.body) editor.prompt.focus();
}

// ── Toasts ───────────────────────────────────────────────────────

// key -> { node, text, about, error, lasts, capped, timer }, oldest first. A source shows one toast
// under its own key: the connection, the server's version, a copy, the panels \ hides, a run ('run:',
// 'resend:' and 'editor:' and its id) or a frame ('frame:' and its run's id and provider).
const toasts = new Map();

// A run as a toast names it: its prompt cut short, or its project when it has none.
function runLabel(run) {
  if (!run.prompt) return run.session || run.id;
  const chars = [...run.prompt.replace(/\s+/g, ' ').trim()];
  return '\u201c' + (chars.length > RUN_LABEL_CHARS ? chars.slice(0, RUN_LABEL_CHARS).join('').trimEnd() + '\u2026' : chars.join('')) + '\u201d';
}

// A frame as the source of a toast: its key, and its provider and run to name it by.
function frameSource(run, name) {
  return { key: 'frame:' + run.id + '/' + name, about: providerName(name) + ' \u00b7 ' + runLabel(run) };
}

// Shows text in a toast, in place of the one key showed before. about names the run or frame it
// concerns, if any. An error goes in the alert list, anything else in the status list, which a screen
// reader reads politely. lasts is how long it shows: a number of ms, after which it fades;
// 'until closed', with a button that closes it; or 'until replaced', with no button, for a state
// only its source can end. capped false keeps it out of the TOASTS_MOST that newer toasts push out,
// for a state that holds until its source ends it: the connection, the server's version, a resend
// editor's error. The same text again shows nothing new; a timed toast starts its time over.
function toast(key, text, { about = '', error = false, lasts = 'until closed', capped = true } = {}) {
  const old = toasts.get(key);
  if (old && old.text === text && old.about === about && old.error === error && old.lasts === lasts) {
    restartToastTimer(key, old);
    return;
  }
  const node = el('div', { class: error ? 'toast slab error' : 'toast slab' },
    el('div', { class: 'toast-words' },
      about ? el('span', { class: 'toast-about', text: about }) : null,
      el('span', { class: 'toast-text', text })));
  if (lasts === 'until closed') {
    const close = el('button', { type: 'button', class: 'act toast-close', 'aria-label': 'Dismiss' }, icon('x'));
    close.addEventListener('click', () => dismissToast(key));
    node.append(close);
  }
  const shown = { node, text, about, error, lasts, capped, timer: 0 };
  if (old && old.error === error) {
    // In place, without coming in again; the focus stays on its button, when it had it.
    clearTimeout(old.timer);
    const focused = old.node.contains(document.activeElement);
    old.node.replaceWith(node);
    node.classList.add('shown');
    if (focused) focusAfterToast(node);
  } else {
    const focused = old && old.node.contains(document.activeElement);
    if (old) dismissToast(key);
    (error ? toastErrors : toastNews).append(node);
    requestAnimationFrame(() => requestAnimationFrame(() => node.classList.add('shown')));
    if (focused) focusAfterToast(node);
  }
  toasts.delete(key);
  toasts.set(key, shown);
  restartToastTimer(key, shown);
  const pushable = [...toasts.keys()].filter(each => toasts.get(each).capped);
  for (const oldest of pushable.slice(0, -TOASTS_MOST)) dismissToast(oldest);
}

function restartToastTimer(key, shown) {
  if (typeof shown.lasts !== 'number') return;
  clearTimeout(shown.timer);
  shown.timer = setTimeout(() => dismissToast(key), shown.lasts);
}

// Fades out the toast key shows, if any. The focus, when it was on the toast's button, goes back to
// what the toast shows over.
function dismissToast(key) {
  const shown = toasts.get(key);
  if (!shown) return;
  toasts.delete(key);
  clearTimeout(shown.timer);
  const focused = shown.node.contains(document.activeElement);
  shown.node.classList.remove('shown');
  setTimeout(() => shown.node.remove(), reducedMotion.matches ? 0 : TOAST_MS);
  if (focused) focusAfterToast(null);
}

// Where the focus goes when the toast it was on is replaced or closed: to the new toast's button,
// else to the open dialog, the open loupe or the runs.
function focusAfterToast(node) {
  const close = node && node.querySelector('button');
  if (close) close.focus();
  else if (confirmDialog.open) confirmCancel.focus();
  else if (!loupe.hidden) loupe.focus();
  else document.getElementById('strips').focus({ preventScroll: true });
}

// ── Sessions ─────────────────────────────────────────────────────

function selectedSession() {
  const match = /^#s=(.+)$/.exec(location.hash);
  if (!match) return null;
  try {
    return decodeURIComponent(match[1]);
  } catch (error) {
    return null;
  }
}

function railRow(label, href, count, live, current, key, title) {
  const link = el('a', { class: 'session-row', href, 'data-key': key },
    el('span', { class: live ? 'lamp live' : 'lamp', 'aria-hidden': 'true' }),
    el('span', { class: 'name', text: label }),
    el('span', { class: 'count', text: String(count) }),
    live ? el('span', { class: 'sr', text: ', generating' }) : null);
  if (current) link.setAttribute('aria-current', 'page');
  if (title) link.title = title;
  return el('li', null, link);
}

// One row per session, the one with the newest run first, after "All projects". A session is a working
// directory: two that share a last folder are two rows, told apart by the path in their title. Each
// counts the runs that show, as the page does, and keeps its row at none.
function renderRail() {
  const sessions = new Map();
  for (const run of runs) {
    if (!run.session) continue;
    const session = sessions.get(run.cwd) || { name: run.session, runs: 0, live: false, finished: 0 };
    if (runHasShownFrame(run)) session.runs += 1;
    session.live = session.live || run.status === 'live';
    if (run.status !== 'live') session.finished += 1;
    sessions.set(run.cwd, session);
  }
  const selected = selectedSession();
  const anyLive = runs.some(run => run.status === 'live');
  const shown = runs.filter(runHasShownFrame).length;
  const key = JSON.stringify([selected, shown, anyLive, [...sessions]]);
  if (key === railKey) return;
  railKey = key;
  const focused = sessionList.contains(document.activeElement) && document.activeElement.dataset.key;
  const rows = [railRow('All projects', '#', shown, anyLive, selected === null, 'all')];
  for (const [cwd, session] of sessions) {
    const row = railRow(session.name, '#s=' + encodeURIComponent(cwd), session.runs, session.live, selected === cwd, 'session:' + cwd, cwd);
    if (session.finished) {
      const button = el('button', { type: 'button', class: 'rail-delete', 'data-key': 'delete:' + cwd, 'aria-label': 'Delete ' + session.name + ' runs and images', title: 'Delete project' }, icon('trash'));
      button.addEventListener('click', () => askToDeleteProject(cwd));
      row.append(button);
    }
    rows.push(row);
  }
  sessionList.replaceChildren(...rows);
  if (focused) {
    const again = sessionList.querySelector('[data-key="' + CSS.escape(focused) + '"]');
    if (again) again.focus();
  }
}

function applyFilter() {
  // Read before any node hides: the browser can take the focus off a node once it hides.
  const focused = document.activeElement;
  const selected = selectedSession();
  let shown = 0;
  for (const entry of strips.values()) {
    entry.node.hidden = !runShown(entry.run, selected);
    entry.film.node.hidden = entry.node.hidden;
    if (!entry.node.hidden) shown += 1;
    for (const card of entry.run.providers) entry.frames.get(card.name).node.hidden = !frameShown(card);
    for (const thumb of entry.film.thumbs.children) thumb.hidden = entry.frames.get(thumb.dataset.provider).node.hidden;
  }
  empty.textContent = emptyLine(selected);
  empty.hidden = shown > 0;
  film.hidden = shown === 0;
  const session = selected !== null && runs.find(run => run.cwd === selected);
  here.textContent = selected === null ? 'All projects' : session ? session.session : selected;
  railPillProject.textContent = here.textContent;
  deleteProject.hidden = !runs.some(run => run.cwd === selected && run.status !== 'live');
  const gone = goneRuns().length;
  clearGone.hidden = !gone;
  clearGone.textContent = 'Clear ' + counted(gone, 'gone run') + '\u2026';
  runCount.textContent = shown + (shown === 1 ? ' run' : ' runs');
  layWall();
  ensureSelection();
  showSelection();
  // The focus never stays on a frame or a run that hid, where the keys would stop: it goes to the
  // selected frame, or to the current run's button when it was in the filmstrip, or to the runs while
  // no frame is selected.
  const stranded = (stripList.contains(focused) || film.contains(focused)) && focused.closest('[hidden]');
  if (stranded) {
    if (film.contains(focused) && selection) strips.get(selection.runId).film.pick.focus({ preventScroll: true });
    else focusSelected();
  }
  renderInspector();
  // An open loupe, not one fading out, closes once its frame no longer shows: its run or its frame hid
  // or left the page.
  if (loupeOpen) {
    const node = nodeOf(loupeAt);
    if (!node || node.closest('[hidden]')) closeLoupe();
  }
}

// What the page says when no run is in view: there are none yet, every provider is off, the project
// picked has none, none of its runs would show even with every provider on (each is gone, or each of
// its frames' images is gone or deleted), or none of its runs has a frame from a provider turned on.
function emptyLine(selected) {
  if (!runs.length) return NO_RUNS;
  if (PROVIDERS.every(([key]) => providersOff.has(key))) return 'Every provider is turned off. Turn one on under Providers to see its runs.';
  if (selected !== null && !runs.some(run => run.cwd === selected)) return 'No runs from ' + selected + '.';
  const showsWithEveryProvider = run => !run.gone && (!run.providers.length || run.providers.some(card => card.gone !== true && card.state !== 'deleted'));
  if (!runs.some(run => (selected === null || run.cwd === selected) && showsWithEveryProvider(run))) {
    return 'The images of every run ' + (selected === null ? '' : 'from ' + selected + ' ') + 'are gone: moved or deleted.';
  }
  return 'No runs ' + (selected === null ? '' : 'from ' + selected + ' ') + 'have a frame from the providers turned on.';
}

// A check mark on a 24 by 24 square, centred on it and stroked by app.css, drawn in a pressed provider
// toggle's box.
const CHECK = 'M5.5 12 9.5 16 18.5 7';

// The toggles under Providers in the rail, one per provider, pressed while its frames show, its box
// then checked.
providerToggles.append(...PROVIDERS.map(([key, name]) => {
  const toggle = el('button', { type: 'button', class: 'provider-toggle', 'aria-pressed': String(providerShown(key)) },
    el('span', { class: 'toggle-mark' }, providerMark(key)), el('span', { class: 'toggle-name', text: name }),
    el('span', { class: 'toggle-check' }, pathIcon(CHECK, 24)));
  toggle.addEventListener('click', () => {
    if (providersOff.has(key)) providersOff.delete(key);
    else providersOff.add(key);
    toggle.setAttribute('aria-pressed', String(providerShown(key)));
    rememberProvidersOff();
    applyFilter();
    renderRail();
  });
  return el('li', null, toggle);
}));

// ── Selection ────────────────────────────────────────────────────

// The frame a frame's node stands for, or a frameless run's slot: its run's id and its provider,
// null for the slot.
function cellOf(node) {
  return { runId: node.closest('.strip').dataset.id, name: node.dataset.provider || null };
}

// The node that stands for a cell now, or null once its frame or its run has left the page.
function nodeOf(cell) {
  const entry = strips.get(cell.runId);
  if (!entry) return null;
  if (cell.name === null) return entry.slot;
  const frame = entry.frames.get(cell.name);
  return frame ? frame.node : null;
}

function selectedNode() {
  return selection && nodeOf(selection);
}

// The frames in view, in reading order, with the slot of each run in view that has no frames.
function shownCells() {
  return [...stripList.querySelectorAll('.frame, .run-slot')].filter(node => node.offsetParent !== null);
}

// Keeps the selection on a frame in view: the one chosen, while it shows; else the frame now at its
// place in the order, or the last when fewer show; none when no frame shows. It never moves the focus
// or the scroll: a snapshot only changes what the inspector shows.
function ensureSelection() {
  const cells = shownCells();
  const at = cells.indexOf(selectedNode());
  if (at >= 0) {
    selectionIndex = at;
    return;
  }
  const fallback = cells[Math.min(selectionIndex, cells.length - 1)];
  selection = fallback ? cellOf(fallback) : null;
}

// Marks the selected frame and its run, and makes the frame's plate the wall's one tab stop, the
// first frame's when none is selected. A snapshot can replace a frame's node, so this runs after
// every render.
function showSelection() {
  const node = selectedNode();
  for (const old of stripList.querySelectorAll('.selected')) {
    if (old === node) continue;
    old.classList.remove('selected');
    old.querySelector('.plate').removeAttribute('aria-current');
  }
  for (const stop of stripList.querySelectorAll('.plate[tabindex="0"]')) stop.tabIndex = -1;
  if (node) {
    node.classList.add('selected');
    node.querySelector('.plate').setAttribute('aria-current', 'true');
  }
  const stop = node || shownCells()[0];
  if (stop) stop.querySelector('.plate').tabIndex = 0;
  // The current run, the selected frame's, is marked on the wall and in the filmstrip, where its
  // button is the strip's one tab stop and in view. No run is current only while none is in view.
  const runId = selection && selection.runId;
  for (const entry of strips.values()) {
    const current = entry.run.id === runId;
    entry.node.classList.toggle('current', current);
    if (current) entry.film.pick.setAttribute('aria-current', 'true');
    else entry.film.pick.removeAttribute('aria-current');
    entry.film.pick.tabIndex = current ? 0 : -1;
  }
  if (runId !== filmShows) {
    filmShows = runId;
    if (runId !== null) keepInFilm(strips.get(runId));
  }
}

// Puts the focus on the selected frame's plate, or on the runs while no frame is selected.
function focusSelected() {
  const node = selectedNode();
  (node ? node.querySelector('.plate') : document.getElementById('strips')).focus({ preventScroll: true });
}

// Selects a frame and shows it in the inspector. focus 'cell' puts the focus on the frame, 'film' on
// its run's filmstrip button. scroll 'nearest' brings the frame just into view, as a key that moves
// the selection does; 'run' brings a frame that is off screen to the top of the window, as a step to
// another run does.
function select(cell, { scroll = null, focus = 'cell' } = {}) {
  selection = cell;
  ensureSelection();
  showSelection();
  renderInspector();
  const node = selectedNode();
  if (!node) return;
  if (focus === 'film') strips.get(selection.runId).film.pick.focus({ preventScroll: true });
  else node.querySelector('.plate').focus({ preventScroll: true });
  if (scroll === 'nearest') node.scrollIntoView({ block: 'nearest' });
  else if (scroll === 'run' && !onScreen(node)) node.scrollIntoView({ block: 'start' });
}

// Selects a run's first frame in view, or the slot of a run with none.
function selectRun(entry, options) {
  select(cellOf(leadOf(entry) || entry.slot), options);
}

function visibleRunIds() {
  return [...stripList.querySelectorAll('.strip:not([hidden])')].map(node => node.dataset.id);
}

// One run along, older (1) or newer (-1), from the current run; the first run in view while none
// is selected. The focus stays in the filmstrip when it is there.
function stepRun(direction) {
  const ids = visibleRunIds();
  const at = selection ? ids.indexOf(selection.runId) : -1;
  const id = at < 0 ? ids[0] : ids[at + direction];
  if (id !== undefined) selectRun(strips.get(id), { scroll: 'run', focus: film.contains(document.activeElement) ? 'film' : 'cell' });
}

// Whether a frame shows whole in the part of the window the wall has: below a pill at the top, above
// the filmstrip, and above the inspector while it is docked along the window's foot, or above its pill
// while that shows instead. A wide window's open inspector does not count: the wall keeps clear of it
// at its home and runs under it once it is dropped elsewhere.
function onScreen(node) {
  const box = node.getBoundingClientRect();
  const wide = widthBand() === 'wide';
  const inspectorShows = showing('inspector');
  const pillsAbove = [showing('rail').pill && railPill, wide && inspectorShows.pill && inspectorPill].filter(Boolean);
  const covers = [film, !wide && inspectorShows.panel && inspector, !wide && inspectorShows.pill && inspectorPill].filter(Boolean).map(cover => cover.getBoundingClientRect()).filter(cover => cover.height > 0 && cover.top > 0);
  return box.top >= Math.max(0, ...pillsAbove.map(pill => pill.getBoundingClientRect().bottom)) && box.bottom <= Math.min(innerHeight, ...covers.map(cover => cover.top));
}

// The frame a row up (direction -1) or down (1) from the one at at: in the nearest row of frames that
// way, the one whose middle is nearest across. The wall's rows hold the frames of several runs, so
// this goes by the frames' places on screen.
function verticalNeighbour(cells, at, direction) {
  const from = cells[at].getBoundingClientRect();
  const middle = from.left + from.width / 2;
  let row = null;
  let best = null;
  for (let i = at + direction; i >= 0 && i < cells.length; i += direction) {
    const box = cells[i].getBoundingClientRect();
    if (Math.abs(box.top - from.top) < 1) continue;
    if (row === null) row = box.top;
    else if (Math.abs(box.top - row) >= 1) break;
    const across = Math.abs(box.left + box.width / 2 - middle);
    if (!best || across < best.across) best = { node: cells[i], across };
  }
  return best && best.node;
}

// The keys that move the selection through the frames in view, each from the frame at at.
const WALL_MOVES = {
  ArrowLeft: (cells, at) => cells[at - 1],
  ArrowRight: (cells, at) => cells[at + 1],
  ArrowUp: (cells, at) => verticalNeighbour(cells, at, -1),
  ArrowDown: (cells, at) => verticalNeighbour(cells, at, 1),
  Home: cells => cells[0],
  End: cells => cells[cells.length - 1],
};

// Opens a frame in the loupe, when it has an image to show.
function openCell(cell) {
  const entry = strips.get(cell.runId);
  const card = entry && cell.name !== null && entry.run.providers.find(candidate => candidate.name === cell.name);
  if (card && hasImage(entry, card)) openLoupe(cell.runId, cell.name);
}

// A click on a frame selects it; a double-click, Enter or Space on it opens the loupe.
stripList.addEventListener('click', event => {
  const node = event.target.closest('.frame, .run-slot');
  if (node) select(cellOf(node));
});
// j and k select the first frame of the next older and the next newer run, while the focus is in no
// text field, menu, slider, radio button or prompt editor, nor on the editor's slot, and neither the
// loupe nor a dialog is open.
const RUN_KEYS = { j: 1, J: 1, k: -1, K: -1 };
document.addEventListener('keydown', event => {
  const step = RUN_KEYS[event.key];
  if (!step || event.metaKey || event.ctrlKey || event.altKey || !loupe.hidden || confirmDialog.open) return;
  if (event.target instanceof Element && event.target.closest('input, textarea, select, .editor, #inspector-editor')) return;
  event.preventDefault();
  stepRun(step);
});
stripList.addEventListener('dblclick', event => {
  const node = event.target.closest('.frame');
  if (node) openCell(cellOf(node));
});
// The arrow keys, Home and End move the selection on from a frame, or from the selected frame while
// the focus is on the runs themselves, where it goes after a delete or a closed toast.
document.getElementById('strips').addEventListener('keydown', event => {
  const onRuns = event.target === event.currentTarget;
  if (!onRuns && !(event.target instanceof Element && event.target.matches('.plate'))) return;
  if (event.metaKey || event.ctrlKey || event.altKey) return;
  const node = onRuns ? selectedNode() : event.target.closest('.frame, .run-slot');
  if (!onRuns && (event.key === 'Enter' || event.key === ' ')) {
    event.preventDefault();
    if (!event.repeat) openCell(cellOf(node));
    return;
  }
  const move = !event.shiftKey && WALL_MOVES[event.key];
  if (!move || !node) return;
  event.preventDefault();
  const cells = shownCells();
  const next = move(cells, cells.indexOf(node));
  if (next) select(cellOf(next), { scroll: 'nearest' });
});

// ── Inspector ────────────────────────────────────────────────────

// Draws the selected frame in the inspector: its preview, its actions, any error in full and the
// prompt above the editor slot; its facts and the run's actions under it. A frameless run's slot
// shows the run alone. Redrawn whole when what it shows changes; refill keeps the focus on the
// control of the same data-key while the inspector shows the same frame.
function renderInspector() {
  const entry = selection && strips.get(selection.runId);
  const card = entry && selection.name !== null ? entry.run.providers.find(candidate => candidate.name === selection.name) : null;
  const file = card && entry.run.files.find(candidate => candidate.provider === card.name);
  const key = entry
    ? JSON.stringify([entry.run.id, entry.headKey, entry.run.aspect_ratio, entry.run.size, Boolean(entry.run.updated_ms), card, card && hasImage(entry, card), file ? file.path : null])
    : JSON.stringify(['none', runs.length > 0]);
  if (key !== inspectorKey) {
    inspectorKey = key;
    const subject = selection ? JSON.stringify([selection.runId, selection.name]) : null;
    const same = subject === inspectorSubject;
    inspectorSubject = subject;
    inspectorTop = refill(inspectorTop, entry ? inspectorHead(entry, card) : [emptyInspector()], same);
    inspectorBottom = refill(inspectorBottom, entry ? inspectorFacts(entry, card, file) : [], same);
    // The inspector's pill shows a thumbnail of the frame's image, when it has one.
    const imaged = card && hasImage(entry, card);
    inspectorPillImage.hidden = !imaged;
    if (imaged) inspectorPillImage.src = imageUrl(entry.run, card);
    else inspectorPillImage.removeAttribute('src');
  }
  showRecency();
  placeEditor();
}

// Replaces a part of the inspector. A control that had the focus hands it to its successor of the
// same data-key while the inspector shows the same frame. When it shows another frame, or the control
// is gone, the focus goes to the selected frame on the wall: the next Enter or Space must never press
// a control of another run or frame, such as its Retry.
function refill(container, parts, sameFrame) {
  const next = el('div', { id: container.id, class: container.className }, ...parts);
  const focused = container.contains(document.activeElement);
  if (sameFrame) swap(container, next);
  else container.replaceWith(next);
  if (focused && !next.contains(document.activeElement)) focusSelected();
  return next;
}

function emptyInspector() {
  return el('p', { class: 'inspector-empty', text: runs.length ? 'No frame in view to inspect.' : 'Nothing to inspect yet. Images show here as they generate.' });
}

// "Updated 10 s ago" for a live run, which the page's clock keeps current.
function showRecency() {
  const recency = inspectorBottom.querySelector('.recency');
  const entry = selection && strips.get(selection.runId);
  if (recency && entry && entry.run.updated_ms) setText(recency, updatedAgo(entry.run.updated_ms));
}

// A labelled button of the inspector, with an icon before its text and the key that does the same
// after it.
function tool(name, text, key, keys) {
  return el('button', { type: 'button', class: 'tool', 'data-key': key },
    name ? icon(name) : null, el('span', { text }), keys ? el('kbd', { 'aria-hidden': 'true', text: keys }) : null);
}

// Runs action with the run's entry as the page now holds it, or does nothing once the run has left.
function withRun(runId, action) {
  return () => {
    const entry = strips.get(runId);
    if (entry) action(entry);
  };
}

// The selected frame large: its image, which a click opens in the loupe and a drag takes out, or
// what its state draws on its plate, on the same ground.
function previewNode(entry, card, imaged) {
  const run = entry.run;
  const ratio = String(frameRatio(run, card));
  if (!imaged) {
    const box = el('div', { class: 'preview', 'data-state': card.state });
    box.style.setProperty('--ratio', ratio);
    if (card.state === 'complete') box.append(el('span', { class: 'gone', text: !card.image ? 'No image' : card.gone === null ? MISSING_WORDS.unknown : MISSING_WORDS.gone }));
    else box.append(...frameState(run, card).plate(run, card, { node: box, plate: box, entry }));
    return box;
  }
  const url = imageUrl(run, card);
  const image = el('img', { alt: providerName(card.name) + ' image for: ' + run.prompt, decoding: 'async' });
  const preview = el('button', { type: 'button', class: 'preview', 'data-key': 'preview', title: 'Open in the loupe (Space)' }, image);
  preview.style.setProperty('--ratio', ratio);
  image.addEventListener('load', () => {
    image.classList.add('shown');
    learnShape(url, image, preview);
    pixelSizes.set(url, image.naturalWidth + '\u2009\u00d7\u2009' + image.naturalHeight + ' px');
    const pixels = inspectorTop.contains(image) && inspectorBottom.querySelector('.pixels');
    if (pixels) pixels.textContent = pixelSizes.get(url);
  }, { once: true });
  image.src = url;
  preview.addEventListener('click', withRun(run.id, () => openLoupe(run.id, card.name)));
  return preview;
}

// The inspector's upper part: the run's retry offer while it lasts, the preview, the frame's actions,
// its error in full, then the prompt. A run with no frames shows its offer and its prompt alone.
function inspectorHead(entry, card) {
  const run = entry.run;
  if (!card) return [offerNode(run), el('p', { class: 'inspector-empty', text: 'This run has no frames.' }), promptSection(run)].filter(Boolean);
  const imaged = hasImage(entry, card);
  const tools = el('div', { class: 'tools', role: 'group', 'aria-label': providerName(card.name) + ' frame' });
  if (imaged) {
    const url = imageUrl(run, card);
    const open = tool(null, 'Open', 'open', 'Space');
    open.addEventListener('click', withRun(run.id, () => openLoupe(run.id, card.name)));
    const reveal = tool('folder-open', REVEAL_LABEL, 'reveal');
    reveal.addEventListener('click', withRun(run.id, now => post(url.replace(/^img\//, 'reveal/'), reveal, frameSource(now.run, card.name))));
    const full = el('a', { class: 'tool', href: url, target: '_blank', rel: 'noopener', 'data-key': 'full' }, icon('arrows-out'), el('span', { text: 'Full size' }));
    tools.append(open, reveal, full);
  }
  if (card.state === 'error' && card.retryable) {
    const retry = tool(null, 'Retry', 'retry-frame');
    retry.setAttribute('aria-label', 'Retry ' + providerName(card.name));
    retry.addEventListener('click', withRun(run.id, now => post('retry/' + [run.id, card.name].map(encodeURIComponent).join('/'), retry, frameSource(now.run, card.name),
      'The gallery server did not answer. The retry may have started; if it did, its frame shows it.')));
    tools.append(retry);
  }
  // A frame's image is deleted from a run that is not working, as its run is.
  if (card.state === 'complete' && card.image && run.status !== 'live') {
    const trash = tool('trash', 'Delete image\u2026', 'delete-frame');
    trash.classList.add('danger');
    trash.addEventListener('click', withRun(run.id, now => askToDeleteFrame(now.run, card.name)));
    tools.append(trash);
  }
  return [
    offerNode(run),
    previewNode(entry, card, imaged),
    tools.childElementCount ? tools : null,
    card.state === 'error' ? errorDetail(card) : null,
    promptSection(run),
  ].filter(Boolean);
}

// A failed frame's whole error file, selectable to copy, under its status and code.
function errorDetail(card) {
  const error = readError(card.error || '');
  return el('section', { class: 'error-detail', 'aria-label': 'Error' },
    el('p', { class: 'code', text: error.code }),
    error.full
      ? el('pre', { class: 'full-error', text: error.full })
      : el('p', { class: 'message quiet', text: 'The provider saved no error text.' }));
}

// The run's prompt in full, its line breaks kept and selectable, any problem reading the run, and
// Copy prompt and Edit prompt.
function promptSection(run) {
  const tools = el('div', { class: 'tools' });
  if (run.prompt) {
    const copy = tool('copy', 'Copy prompt', 'copy');
    copy.addEventListener('click', withRun(run.id, copyPrompt));
    tools.append(copy);
  }
  if (run.resendable) {
    const edit = tool('pencil-simple', 'Edit prompt', 'edit');
    edit.classList.add('edit-prompt');
    edit.setAttribute('aria-expanded', 'false');
    edit.addEventListener('click', withRun(run.id, openEditor));
    tools.append(edit);
  }
  return el('section', { class: 'inspector-section', 'aria-labelledby': 'inspector-prompt-title' },
    el('h3', { id: 'inspector-prompt-title', class: 'section-title', text: 'Prompt' }),
    run.prompt
      ? el('p', { class: 'inspector-prompt', text: run.prompt })
      : el('p', { class: 'inspector-prompt quiet', text: 'This run recorded no prompt.' }),
    run.problem ? el('p', { class: 'problem', text: run.problem }) : null,
    tools.childElementCount ? tools : null);
}

const dollars = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD', minimumFractionDigits: 2, maximumFractionDigits: 4 });

// A cost in dollars to four places at most. A cost above zero that rounds to nothing there reads as
// under $0.0001, so only a cost of zero reads $0.00.
function dollarText(usd) {
  const text = dollars.format(usd);
  return usd > 0 && text === dollars.format(0) ? '< ' + dollars.format(0.0001) : text;
}

// What a finished frame cost: the charge its provider reported, an estimate from the answer's token
// counts, why there is neither, or nothing recorded (runs from before costs were kept).
function costFact(cost) {
  if (cost === null || cost === undefined) return 'Not recorded';
  switch (cost.basis) {
    case 'reported': return dollarText(cost.usd);
    case 'estimated': return '\u2248 ' + dollarText(cost.usd) + ' (estimate)';
    case 'none': return el('span', { title: cost.reason, text: 'Unknown' });
    default: throw new Error('unknown cost basis "' + cost.basis + '"');
  }
}

// The inspector's lower part: the frame's facts, then the run's state, how long ago a live run last
// moved, and Delete run. A run with no frames has only the run's facts.
function inspectorFacts(entry, card, file) {
  const run = entry.run;
  const state = runState(run);
  const secs = card && frameState(run, card).secs(run, card, entry);
  const started = new Date(run.started_at);
  const imaged = card && hasImage(entry, card);
  const shape = [run.aspect_ratio, run.size].filter(Boolean).join(' \u00b7 ');
  const rows = [
    ['Provider', card ? el('span', { class: 'provider' }, providerMark(card.name), providerName(card.name)) : null],
    ['Model', card && card.model ? card.model : null],
    ['Time', secs && (secs.textContent || secs.dataset.since) ? secs : null],
    ['Cost', card && card.state === 'complete' ? costFact(card.cost) : null],
    ['Pixels', imaged ? el('span', { class: 'pixels', text: pixelSizes.get(imageUrl(run, card)) || '\u2026' }) : null],
    ['Shape', shape || null],
    ['Started', Number.isNaN(started.getTime()) ? null : el('time', { datetime: run.started_at, text: fullStamp.format(started) })],
    ['Project', el('span', { title: run.cwd || '', text: run.session || run.id })],
    ['File', file ? el('span', { class: 'file', title: file.path, text: file.path.split('/').pop() }) : null],
  ];
  const facts = el('dl', { class: 'facts' },
    ...rows.filter(([, value]) => value !== null).flatMap(([term, value]) => [el('dt', { text: term }), el('dd', null, value)]));
  const actions = el('div', { class: 'tools' });
  if (run.status !== 'live') {
    const trash = tool('trash', 'Delete run\u2026', 'delete');
    trash.classList.add('danger');
    trash.addEventListener('click', withRun(run.id, now => askToDelete([now.run], null, 0)));
    actions.append(trash);
  }
  return [
    el('section', { class: 'inspector-section', 'aria-labelledby': 'inspector-facts-title' },
      el('h3', { id: 'inspector-facts-title', class: 'section-title', text: 'Details' }), facts),
    el('section', { class: 'inspector-section', 'aria-labelledby': 'inspector-run-title' },
      el('h3', { id: 'inspector-run-title', class: 'section-title' }, 'Run ', el('span', { class: 'state ' + state, text: RUN_STATES[state].word }),
        run.updated_ms ? el('span', { class: 'recency' }) : null),
      actions.childElementCount ? actions : null),
  ];
}

// ── Frame size ───────────────────────────────────────────────────

// The size every frame is drawn at, as the Image size slider, the - and = keys and Ctrl+wheel or a
// pinch over the runs set it. A size saved in a wider window can be wider than the runs column;
// the frames are then as wide as the column, and the saved size stays.
let frameSize = savedFrameSize();

// A browser that blocks site data throws on any use of localStorage. The page then starts at
// FRAME_SIZE_DEFAULT, and a size set on it lasts until the page reloads.
function savedFrameSize() {
  try {
    return parseFrameSize(localStorage.getItem(FRAME_SIZE_KEY)) ?? FRAME_SIZE_DEFAULT;
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
    return FRAME_SIZE_DEFAULT;
  }
}

// A saved size: whole pixels from FRAME_SIZE_MIN to FRAME_SIZE_MOST, else null.
function parseFrameSize(saved) {
  if (typeof saved !== 'string' || !/^[0-9]+$/.test(saved)) return null;
  const size = Number(saved);
  return size >= FRAME_SIZE_MIN && size <= FRAME_SIZE_MOST ? size : null;
}

function rememberFrameSize() {
  try {
    localStorage.setItem(FRAME_SIZE_KEY, String(Math.round(frameSize)));
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

// The widest frame the runs column holds, one frame across.
function widestFrame() {
  return Math.max(FRAME_SIZE_MIN, stripList.clientWidth);
}

// The slider's greatest value: its first step (FRAME_SIZE_STEP apart from FRAME_SIZE_MIN) at or past
// the column's width, standing for that width. A browser moves a range's value onto a step no
// greater than its max, so with the width itself as max the slider's right end would read a step
// short of it.
function sliderTop() {
  return FRAME_SIZE_MIN + Math.ceil((widestFrame() - FRAME_SIZE_MIN) / FRAME_SIZE_STEP) * FRAME_SIZE_STEP;
}

function drawnFrameSize() {
  return Math.min(frameSize, widestFrame());
}

// Draws every row at the height asked for, no higher than the column is wide, and sets the slider to
// it.
function showFrameSize() {
  const drawn = drawnFrameSize();
  stripList.style.setProperty('--frame-size', drawn + 'px');
  stripList.classList.toggle('small-frames', drawn < SMALL_FRAME);
  // The greatest first: a lower one would pull the value down with it.
  frameSizeInput.max = String(sliderTop());
  frameSizeInput.value = String(drawn < widestFrame() ? drawn : sliderTop());
  frameSizeInput.setAttribute('aria-valuetext', Math.round(drawn) + ' pixels');
  layWall();
}

// Sets and saves a size, keeping the frame under the pointer (under, for the wheel and a pinch) or
// else the first frame on screen where it is. A size at or past the column's width asks for rows as
// high as the column is wide, which a larger size saved in a wider window gives already: that size
// stays.
function resizeFrames(size, under) {
  const anchor = under ? { cell: cellOf(under), top: under.getBoundingClientRect().top } : scrollAnchor();
  const widest = widestFrame();
  frameSize = size >= widest ? Math.max(frameSize, widest) : Math.max(size, FRAME_SIZE_MIN);
  showFrameSize();
  rememberFrameSize();
  keepPlace(anchor);
}

// What a wheel event, or the wheel event a pinch arrives as, multiplies a size by: below 1 for a
// pinch in or a wheel turned toward you.
function wheelFactor(event) {
  const pixels = event.deltaY * (event.deltaMode === WheelEvent.DOM_DELTA_LINE ? 16 : event.deltaMode === WheelEvent.DOM_DELTA_PAGE ? innerHeight : 1);
  const [rate, most] = event.ctrlKey ? [PINCH_ZOOM, PINCH_MOST] : [WHEEL_ZOOM, WHEEL_MOST];
  return Math.exp(-Math.min(most, Math.max(-most, pixels)) * rate);
}

frameSizeInput.min = String(FRAME_SIZE_MIN);
frameSizeInput.step = String(FRAME_SIZE_STEP);
showFrameSize();
new ResizeObserver(showFrameSize).observe(stripList);
frameSizeInput.addEventListener('input', () => resizeFrames(Number(frameSizeInput.value), null));

// Ctrl+wheel and a trackpad pinch, which Chromium and Firefox send as a wheel event with ctrlKey set,
// and Cmd+wheel on macOS, resize the frames instead of zooming the page. Safari sends a pinch as
// gesture events, scale counting from the gesture's start; a wheel event during one is its echo.
const runsArea = document.getElementById('strips');
// A pinch in Safari over the runs: the size it started at and the element it started on, or null.
// Once a render has replaced that element, the gesture's later events, gestureend too, go to it
// outside the page and never come here, so the gesture counts as over.
let runsGesture = null;
runsArea.addEventListener('wheel', event => {
  if (!event.ctrlKey && !(ON_MAC && event.metaKey)) return;
  event.preventDefault();
  if (runsGesture !== null && !runsGesture.target.isConnected) runsGesture = null;
  if (runsGesture === null) resizeFrames(drawnFrameSize() * wheelFactor(event), event.target.closest('.frame, .run-slot'));
}, { passive: false });
runsArea.addEventListener('gesturestart', event => {
  event.preventDefault();
  runsGesture = { size: drawnFrameSize(), target: event.target };
});
runsArea.addEventListener('gesturechange', event => {
  event.preventDefault();
  if (runsGesture === null) return;
  resizeFrames(runsGesture.size * event.scale, event.target.closest('.frame, .run-slot'));
});
runsArea.addEventListener('gestureend', () => { runsGesture = null; });
// Ctrl or Cmd, which a zoom of the runs by the wheel starts with, ends a pinch whose gestureend never
// came, so that zoom goes through. Other keys leave a pinch under way alone.
document.addEventListener('keydown', event => {
  if (event.key !== 'Control' && event.key !== 'Meta') return;
  runsGesture = null;
  loupeGesture = null;
}, { capture: true });

// - and = (or +) step the size down and up, as the slider's arrow keys do, while the focus is in
// neither the prompt editor's text nor one of its menus, nor on the editor's slot, and neither the
// loupe nor a dialog is open. With Cmd or Ctrl they zoom the page.
document.addEventListener('keydown', event => {
  const step = { '-': -1, '=': 1, '+': 1 }[event.key];
  if (!step || event.metaKey || event.ctrlKey || event.altKey || !loupe.hidden || confirmDialog.open) return;
  if (event.target instanceof Element && (event.target.closest('textarea, select') || event.target === inspectorEditor)) return;
  event.preventDefault();
  if (step > 0) frameSizeInput.stepUp();
  else frameSizeInput.stepDown();
  resizeFrames(Number(frameSizeInput.value), null);
});

// ── Panels ───────────────────────────────────────────────────────

// The rail and the inspector, each open or collapsed to its pill, and where the inspector was dropped
// ({ left, top } in pixels, null at its home), which the browser remembers; and whether \ hides both,
// which lasts until \ again or a reload. Only setPanels changes it.
const panels = { rail: 'open', inspector: 'open', hidden: false, inspectorAt: null };
// How much of the inspector's width stays in the window wherever it is dropped, and how far the
// pointer moves on its title bar before a press becomes a drag, so a click or a double-click never
// moves it.
const INSPECTOR_KEPT = 120;
const DRAG_START = 4;
// Each panel with the button in its head that collapses it and the pill that opens it again.
const PANELS = [
  { name: 'rail', node: rail, collapse: railCollapse, pill: railPill },
  { name: 'inspector', node: inspector, collapse: inspectorCollapse, pill: inspectorPill },
];

// A browser that blocks site data throws on any use of localStorage. The page then starts with both
// panels open, and a panel collapsed on it stays so until the page reloads.
function savedPanels() {
  try {
    return {
      rail: localStorage.getItem(RAIL_KEY) === 'collapsed' ? 'collapsed' : 'open',
      inspector: localStorage.getItem(INSPECTOR_KEY) === 'collapsed' ? 'collapsed' : 'open',
      inspectorAt: savedInspectorAt(),
    };
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
    return { rail: 'open', inspector: 'open', inspectorAt: null };
  }
}

// Where the inspector was dropped: two finite numbers, else null, which starts it at its home, as a
// saved value that does not parse or a browser that blocks site data does.
function savedInspectorAt() {
  try {
    const at = JSON.parse(localStorage.getItem(INSPECTOR_AT_KEY));
    return at !== null && typeof at === 'object' && Number.isFinite(at.left) && Number.isFinite(at.top) ? { left: at.left, top: at.top } : null;
  } catch (error) {
    if (!(error instanceof DOMException) && !(error instanceof SyntaxError)) throw error;
    return null;
  }
}

function rememberPanels() {
  try {
    for (const [key, state] of [[RAIL_KEY, panels.rail], [INSPECTOR_KEY, panels.inspector]]) {
      if (state === 'collapsed') localStorage.setItem(key, state);
      else localStorage.removeItem(key);
    }
    if (panels.inspectorAt) localStorage.setItem(INSPECTOR_AT_KEY, JSON.stringify(panels.inspectorAt));
    else localStorage.removeItem(INSPECTOR_AT_KEY);
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

// The window's width band, as app.css sets it: 'wide'; 'docked', where the inspector docks along the
// window's foot; or 'narrow', where the rail is rows of chips over the wall as well.
function widthBand() {
  return getComputedStyle(document.documentElement).getPropertyValue('--band').trim();
}

// Whether a panel shows and whether its pill does. In a narrow window the rail is rows of chips,
// which always show, and it has no pill.
function showing(name) {
  if (name === 'rail' && widthBand() === 'narrow') return { panel: true, pill: false };
  const collapsed = panels[name] === 'collapsed';
  return { panel: !collapsed && !panels.hidden, pill: collapsed && !panels.hidden };
}

// Changes the panels' state, for the buttons, the pills, the keys, the drag's drop, the double-click
// that puts the inspector home and the startup read of storage, and keeps the reader's place while the
// wall's rows reflow to the width the panels leave them. At the top of the page the page stays at its
// top. Further down, the selected frame stays where it is while it is on screen, else the first frame
// on screen does. Either way, a selected frame that was on screen and that the change leaves off screen
// or under a pill, the filmstrip or the docked inspector comes back into view, the page scrolling only
// as far as it must. A toast says how to bring the panels back while \ hides them.
function setPanels(change) {
  const atTop = window.scrollY <= 0;
  const node = selectedNode();
  const selectedShows = node ? onScreen(node) : false;
  const anchor = atTop ? null : selectedShows ? { cell: selection, top: node.getBoundingClientRect().top } : scrollAnchor();
  const wasHidden = panels.hidden;
  Object.assign(panels, change);
  showPanels();
  showFrameSize();
  keepPlace(anchor);
  if (selectedShows && !onScreen(node)) node.scrollIntoView({ block: 'nearest' });
  rememberPanels();
  if (panels.hidden && !wasHidden) toast('panels', 'Panels hidden. Press \\ to bring them back.', { lasts: PANELS_TOAST_MS });
  else if (!panels.hidden && wasHidden) dismissToast('panels');
}

// Marks the panels' state on the root, where app.css takes it, stands a dropped inspector where it
// was dropped, as far as the window allows, and makes a panel that does not show inert. The focus,
// when it is in a panel that stops showing, goes to the panel's pill, or to the runs when the pill
// does not show either; when it is on a pill that stops showing, it goes to the panel's collapse
// button, or to the runs when the panel does not show or has no such button, as the rail's rows of
// chips. Whether the rail shows depends on the window's width, so this runs again whenever
// the window changes size.
function showPanels() {
  const root = document.documentElement;
  if (panels.hidden) root.dataset.panels = 'hidden';
  else delete root.dataset.panels;
  if (panels.inspectorAt) {
    root.dataset.inspectorMoved = '';
    placeInspector(panels.inspectorAt);
  } else {
    delete root.dataset.inspectorMoved;
  }
  for (const panel of PANELS) {
    if (panels[panel.name] === 'collapsed') root.dataset[panel.name] = 'collapsed';
    else delete root.dataset[panel.name];
    const shows = showing(panel.name);
    const focused = document.activeElement;
    if (!shows.panel && panel.node.contains(focused)) (shows.pill ? panel.pill : runsArea).focus({ preventScroll: true });
    panel.node.inert = !shows.panel;
    if (!shows.pill && focused === panel.pill) {
      if (shows.panel) panel.collapse.focus({ preventScroll: true });
      if (document.activeElement !== panel.collapse) runsArea.focus({ preventScroll: true });
    }
    for (const control of [panel.collapse, panel.pill]) control.setAttribute('aria-expanded', String(shows.panel));
  }
}

// Stands the inspector at a position, kept inside the window with at least INSPECTOR_KEPT pixels of
// its width and its whole title bar, and gives the position it stands at. app.css reads it only in a
// wide window, so it never moves a docked inspector. The width is the stylesheet's, not the drawn
// one, which a collapsed or docked inspector does not have.
function placeInspector(at) {
  const style = getComputedStyle(document.documentElement);
  const width = parseFloat(style.getPropertyValue('--inspector'));
  const head = inspectorBar.offsetHeight + inspector.offsetHeight - inspector.clientHeight;
  const placed = {
    left: Math.min(Math.max(at.left, INSPECTOR_KEPT - width), document.documentElement.clientWidth - INSPECTOR_KEPT),
    top: Math.max(0, Math.min(at.top, innerHeight - parseFloat(style.getPropertyValue('--edge')) - head)),
  };
  inspector.style.setProperty('--inspector-left', placed.left + 'px');
  inspector.style.setProperty('--inspector-top', placed.top + 'px');
  return placed;
}

// One panel collapsed, or opened again. While \ hides the panels, both come back, this one open.
function togglePanel(name) {
  setPanels(panels.hidden ? { hidden: false, [name]: 'open' } : { [name]: panels[name] === 'open' ? 'collapsed' : 'open' });
}

// [ collapses the rail to its pill and opens it again, ] does the same for the inspector, and \ hides
// both panels and their pills and brings them back as they were, while the focus is in no text field,
// menu, slider, radio button or prompt editor, nor on the editor's slot, and neither the loupe nor a
// dialog is open. [ does nothing in a narrow window, where the rail is rows of chips. A held key acts
// once.
const PANEL_KEYS = {
  '[': () => {
    if (widthBand() !== 'narrow') togglePanel('rail');
  },
  ']': () => togglePanel('inspector'),
  '\\': () => setPanels({ hidden: !panels.hidden }),
};
document.addEventListener('keydown', event => {
  const act = PANEL_KEYS[event.key];
  if (!act || event.metaKey || event.ctrlKey || event.altKey || !loupe.hidden || confirmDialog.open) return;
  if (event.target instanceof Element && event.target.closest('input, textarea, select, .editor, #inspector-editor')) return;
  event.preventDefault();
  if (!event.repeat) act();
});

// A panel's collapse button collapses it to its pill. The pill opens it again and puts the focus on
// that button.
for (const panel of PANELS) {
  panel.collapse.addEventListener('click', () => setPanels({ [panel.name]: 'collapsed' }));
  panel.pill.addEventListener('click', () => {
    setPanels({ [panel.name]: 'open' });
    panel.collapse.focus();
  });
}

// In a wide window a drag on the inspector's title bar, off its button, moves the inspector with the
// pointer; it stays where it is dropped, and the wall takes the room it had at its home only then.
// inspectorDrag holds where the press began, where the pointer holds the inspector and where the drag
// has put it, null until the pointer has moved DRAG_START pixels. A press that never got that far
// changes nothing, and a drag the browser cancels puts the inspector back where it stood. A
// double-click on the title bar puts the inspector home and forgets where it was.
let inspectorDrag = null;
inspectorBar.addEventListener('pointerdown', event => {
  if (event.button !== 0 || !event.isPrimary || event.target.closest('button') || widthBand() !== 'wide') return;
  const box = inspector.getBoundingClientRect();
  inspectorBar.setPointerCapture(event.pointerId);
  inspectorDrag = { pointer: event.pointerId, x: event.clientX, y: event.clientY, dx: event.clientX - box.left, dy: event.clientY - box.top, at: null };
});
inspectorBar.addEventListener('pointermove', event => {
  if (!inspectorDrag || event.pointerId !== inspectorDrag.pointer) return;
  if (!inspectorDrag.at && Math.hypot(event.clientX - inspectorDrag.x, event.clientY - inspectorDrag.y) < DRAG_START) return;
  inspectorDrag.at = placeInspector({ left: event.clientX - inspectorDrag.dx, top: event.clientY - inspectorDrag.dy });
  inspector.classList.add('dragging');
});
for (const type of ['pointerup', 'pointercancel']) {
  inspectorBar.addEventListener(type, event => {
    if (!inspectorDrag || event.pointerId !== inspectorDrag.pointer) return;
    const at = inspectorDrag.at;
    inspectorDrag = null;
    if (!at) return;
    if (type === 'pointerup') setPanels({ inspectorAt: at });
    else showPanels();
    inspector.classList.remove('dragging');
  });
}
inspectorBar.addEventListener('dblclick', event => {
  if (!panels.inspectorAt || event.target.closest('button') || widthBand() !== 'wide') return;
  setPanels({ inspectorAt: null });
});

// A thumbnail the pill cannot load leaves the pill with its word alone.
inspectorPillImage.addEventListener('error', () => {
  inspectorPillImage.hidden = true;
});

// ── Deleting ─────────────────────────────────────────────────────

function counted(n, noun) {
  return n + ' ' + noun + (n === 1 ? '' : 's');
}

// Asks before deleting runs, none of them live: the dialog names every image file that goes, every
// file already gone and every file that stays with why, as the server decides: one the server does
// not delete (its name, or not a file) and one a run outside the delete also names, by any path. A
// file two of the runs name goes with the later of them, as the server deletes it, and is listed
// once. Only files on disk count as deleted, and the delete lists only those, so a file that comes
// back after the dialog opened stays. The dialog says how many of a project's runs stay because they
// are still generating. Cancel has the focus.
function askToDelete(chosen, project, generating) {
  const ids = chosen.map(run => run.id);
  const outside = new Set(runs.filter(run => !ids.includes(run.id)).flatMap(run => run.files.map(file => file.entry)));
  const listed = {};
  const gone = new Set();
  const staying = new Map();
  chosen.forEach((run, index) => {
    listed[run.id] = [];
    for (const file of run.files) {
      if (file.on_disk === false) gone.add(file.path);
      else if (file.kept) staying.set(file.path, file.kept);
      else if (outside.has(file.entry)) staying.set(file.path, 'another run uses it');
      else if (!chosen.slice(index + 1).some(later => later.files.some(other => other.entry === file.entry))) listed[run.id].push(file.path);
    }
  });
  const going = Object.values(listed).flat();
  const selected = selectedSession();
  const empties = selected !== null && runs.filter(run => run.cwd === selected).every(run => ids.includes(run.id));
  deleting = { frame: null, listed, empties, busy: false };
  const removes = project ? 'Removes its ' + counted(chosen.length, 'run') + ' from the gallery' : 'Removes it from the gallery';
  const files = going.length ? ' and deletes ' + counted(going.length, 'image') + ' from disk.' + alreadyGone(gone.size)
    : staying.size ? '. It deletes no images.' + alreadyGone(gone.size)
    : gone.size ? '. ' + (project ? 'Their' : 'Its') + ' images are already gone, so it only removes the gallery ' + (project ? 'entries.' : 'entry.')
    : '. ' + (project ? 'They have' : 'It has') + ' no saved images.';
  const stays = generating ? ' ' + counted(generating, 'run') + ' still generating ' + (generating === 1 ? 'stays' : 'stay') + '.' : '';
  const hidden = project ? hiddenProvidersNote('images', chosen.flatMap(run => run.files.map(file => file.provider))) : '';
  showConfirm(project ? 'Delete ' + project.name + ' from the gallery?' : 'Delete this run?', removes + files + staysOnDisk(staying) + hidden + stays,
    fileItems(going, gone, staying), 'Delete');
}

// " 2 images are already gone." after what a delete does to the files still on disk.
function alreadyGone(n) {
  return n ? ' ' + counted(n, 'image') + (n === 1 ? ' is' : ' are') + ' already gone.' : '';
}

function staysOnDisk(staying) {
  return staying.size ? ' ' + counted(staying.size, 'file') + ' ' + (staying.size === 1 ? 'stays' : 'stay') + ' on disk.' : '';
}

// The delete dialog's list: each file that goes, each already gone, then each that stays with why.
function fileItems(going, gone, staying) {
  return [
    ...going.map(path => el('li', { text: path })),
    ...[...gone].map(path => el('li', { text: path + ': already gone' })),
    ...[...staying].map(([path, why]) => el('li', { text: path + ': kept, ' + why })),
  ];
}

// Asks before deleting one frame of a run that is not live, the way askToDelete asks for a run:
// the frame's image files that go and those that stay with why, one another run names too among
// them. A file the run's other frames name goes with this one, as the server deletes it.
function askToDeleteFrame(run, name) {
  const own = run.files.filter(file => file.provider === name);
  const outside = new Set(runs.filter(other => other.id !== run.id).flatMap(other => other.files.map(file => file.entry)));
  const going = [];
  const gone = new Set();
  const staying = new Map();
  for (const file of own) {
    if (file.on_disk === false) gone.add(file.path);
    else if (file.kept) staying.set(file.path, file.kept);
    else if (outside.has(file.entry)) staying.set(file.path, 'another run uses it');
    else going.push(file.path);
  }
  deleting = { frame: { run: run.id, provider: name }, listed: { [run.id]: going }, empties: false, busy: false };
  const removes = 'Removes it from this run' + (going.length ? ' and deletes ' + counted(going.length, 'image') + ' from disk.' + alreadyGone(gone.size)
    : staying.size ? '. It deletes no images.' + alreadyGone(gone.size)
    : gone.size ? '. ' + (gone.size === 1 ? 'Its image is' : 'Its images are') + ' already gone, so it only removes the gallery entry.'
    : '. It has no saved image.');
  showConfirm('Delete the ' + providerName(name) + ' image?', removes + staysOnDisk(staying), fileItems(going, gone, staying), 'Delete');
}

// The gone runs of the project the rail picked, whatever the provider filter hides: those the server
// says have ended with every image they saved gone.
function goneRuns() {
  const selected = selectedSession();
  return runs.filter(run => run.gone && (selected === null || run.cwd === selected));
}

// Asks before clearing those gone runs from the gallery, listing them by prompt. The delete
// lists no file for them, so the server deletes none, even one that came back since the snapshot.
function askToClearGone() {
  const chosen = goneRuns();
  const ids = chosen.map(run => run.id);
  const selected = selectedSession();
  const empties = selected !== null && runs.filter(run => run.cwd === selected).every(run => ids.includes(run.id));
  deleting = { frame: null, listed: Object.fromEntries(ids.map(id => [id, []])), empties, busy: false };
  const one = chosen.length === 1;
  showConfirm('Clear ' + counted(chosen.length, 'gone run') + '?',
    'Removes ' + (one ? 'it' : 'them') + ' from the gallery and deletes no image file.'
      + hiddenProvidersNote('frames', chosen.flatMap(run => run.providers.map(card => card.name))),
    chosen.map(run => el('li', { class: 'listed-prompt', text: run.prompt || run.id, title: run.prompt })), 'Clear');
}

// The sentence a project's delete and Clear add while the provider filter hides a provider among those
// whose images or frames they take: both act on whole runs, hidden providers included.
function hiddenProvidersNote(what, providers) {
  const off = PROVIDERS.filter(([key]) => providersOff.has(key) && providers.includes(key)).map(([, name]) => name);
  if (!off.length) return '';
  const names = off.length === 1 ? off[0] : off.slice(0, -1).join(', ') + ' and ' + off[off.length - 1];
  return ' It includes the ' + what + ' of ' + names + ', which the provider filter hides.';
}

// Opens the delete dialog: what it does, the items it lists under that, and the button that does it.
// Cancel has the focus.
function showConfirm(title, body, items, verb) {
  confirmTitle.textContent = title;
  confirmBody.textContent = body + ' This can\u2019t be undone.';
  confirmFiles.replaceChildren(...items);
  confirmFiles.hidden = !items.length;
  confirmDelete.textContent = verb;
  confirmDelete.hidden = false;
  confirmDelete.disabled = false;
  confirmCancel.disabled = false;
  confirmCancel.textContent = 'Cancel';
  confirmDialog.append(toastRegion);
  confirmDialog.showModal();
  confirmCancel.focus();
}

// A project's runs that are not live; those at work stay.
function askToDeleteProject(cwd) {
  const own = runs.filter(run => run.cwd === cwd);
  const generating = own.filter(run => run.status === 'live').length;
  askToDelete(own.filter(run => run.status !== 'live'), { name: own[0].session, cwd }, generating);
}

// Sends the runs the dialog listed, by id, each with the files the dialog said go with it, or the
// frame it asked about with its files, so the server deletes no run, frame or file the dialog did
// not list. When everything went the dialog closes; otherwise it says what the server deleted and
// why each run, frame or file it kept stayed.
async function deleteListed() {
  const asked = deleting;
  asked.busy = true;
  confirmDelete.disabled = true;
  confirmCancel.disabled = true;
  const frame = asked.frame;
  const unit = frame ? 'frame' : 'run';
  let answer = null;
  try {
    const response = await fetch(frame ? 'delete/' + [frame.run, frame.provider].map(encodeURIComponent).join('/') : 'delete', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(frame ? { paths: asked.listed[frame.run] } : { runs: asked.listed }),
    });
    answer = await response.json();
  } catch (error) {
    answer = null;
  }
  asked.busy = false;
  // Each file the dialog said goes that the server kept instead, with why: one a run the page did
  // not know of names too, say.
  const outcomes = answer && Array.isArray(answer.kept) ? [...answer.deleted, ...answer.kept] : [];
  const stayed = outcomes.flatMap(run => (run.kept_files || []).filter(file => (asked.listed[run.id] || []).includes(file.path)));
  if (answer && Array.isArray(answer.kept) && !answer.kept.length && !stayed.length) {
    confirmDialog.close();
    if (asked.empties) location.hash = '';
    document.getElementById('strips').focus();
    return;
  }
  confirmDelete.hidden = true;
  confirmCancel.disabled = false;
  confirmCancel.textContent = 'Close';
  confirmCancel.focus();
  if (!answer || !Array.isArray(answer.kept)) {
    confirmTitle.textContent = 'Could not delete';
    confirmBody.textContent = answer && answer.error ? answer.error : 'Could not reach the gallery server.';
    confirmFiles.hidden = true;
    return;
  }
  const images = outcomes.reduce((sum, run) => sum + (run.removed ? run.removed.length : 0), 0);
  confirmTitle.textContent = answer.deleted.length || images ? 'Not everything was deleted' : 'Nothing was deleted';
  const done = answer.deleted.length || images ? 'Deleted ' + counted(answer.deleted.length, unit) + ' and ' + counted(images, 'image') + '. ' : '';
  const kept = [answer.kept.length && counted(answer.kept.length, unit), stayed.length && counted(stayed.length, 'image')];
  confirmBody.textContent = done + 'Kept ' + kept.filter(Boolean).join(' and ') + ':';
  confirmFiles.replaceChildren(
    ...answer.kept.map(run => el('li', { text: run.error })),
    ...stayed.map(file => el('li', { text: file.path + ': ' + file.reason })),
  );
  confirmFiles.hidden = false;
}

// ── Keeping your place ───────────────────────────────────────────

// The first frame on screen and where it stands, so what you are looking at stays put when runs
// land above it or rows above it change. A run lays out no box of its own, so the anchor is a frame
// (or the slot of a run with none); a hidden one has an empty box. The anchor is kept as its cell,
// found again afterwards, since the same snapshot can redraw the frame's node. One the snapshot hides
// or removes keeps nothing. Nothing to keep at the top of the page: there a new run shows itself.
function scrollAnchor() {
  if (window.scrollY <= 0) return null;
  for (const node of stripList.querySelectorAll('.frame, .run-slot')) {
    const box = node.getBoundingClientRect();
    if (box.height > 0 && box.bottom > 0) return { cell: cellOf(node), top: box.top };
  }
  return null;
}

function keepPlace(anchor) {
  const node = anchor && nodeOf(anchor.cell);
  if (!node || node.offsetParent === null) return;
  const moved = node.getBoundingClientRect().top - anchor.top;
  if (moved) window.scrollBy(0, moved);
}

// The current run's item and where it stands along the filmstrip, so it stays put when runs land
// before it. Nothing to keep at the strip's start: there a new run shows itself.
function filmPlace() {
  const entry = film.scrollLeft > 0 && filmShows !== null ? strips.get(filmShows) : undefined;
  return entry ? { node: entry.film.node, left: entry.film.node.getBoundingClientRect().left } : null;
}

function keepFilmPlace(place) {
  if (!place || !place.node.isConnected || place.node.hidden) return;
  const moved = place.node.getBoundingClientRect().left - place.left;
  if (moved) film.scrollLeft += moved;
}

function showFresh(count) {
  unseen += count;
  fresh.textContent = unseen + ' new';
  fresh.setAttribute('aria-label', 'Show ' + unseen + (unseen === 1 ? ' new run' : ' new runs'));
  fresh.hidden = false;
}

function clearFresh() {
  unseen = 0;
  fresh.hidden = true;
}

// ── Render ───────────────────────────────────────────────────────

// Local midnight identifies a calendar day even when its length changes at a clock change.
// Older records without a start time share a final, undated group.
function startDay(stamp) {
  const date = new Date(stamp || NaN);
  const midnight = date.setHours(0, 0, 0, 0);
  return Number.isNaN(midnight) ? -Infinity : midnight;
}

const monthDay = new Intl.DateTimeFormat(undefined, { month: 'short', day: 'numeric' });
const yearMonthDay = new Intl.DateTimeFormat(undefined, { year: 'numeric', month: 'short', day: 'numeric' });
let labelledToday;

function labelDays() {
  const today = new Date();
  const midnight = today.setHours(0, 0, 0, 0);
  const yesterday = new Date(midnight);
  yesterday.setDate(yesterday.getDate() - 1);
  for (const [day, group] of dayGroups) {
    let label;
    if (day === -Infinity) label = 'Unknown date';
    else if (day === midnight) label = 'Today';
    else if (day === yesterday.getTime()) label = 'Yesterday';
    else label = (new Date(day).getFullYear() === today.getFullYear() ? monthDay : yearMonthDay).format(day);
    setText(group.heading, label);
  }
  labelledToday = midnight;
}

// Keep existing nodes in place on snapshots, including the frame that holds keyboard focus.
function placeAfter(parent, node, previous) {
  const slot = previous ? previous.nextSibling : parent.firstChild;
  if (node !== slot) parent.insertBefore(node, slot);
}

function arrangeRuns() {
  stripList.classList.toggle('by-day', grouping === 'day');
  const tails = new Map();
  let previous = null;
  for (const run of runs) {
    const entry = strips.get(run.id);
    const node = entry.node;
    entry.dayOffer.hidden = grouping !== 'day' || !entry.dayOffer.firstChild;
    if (grouping === 'run') {
      placeAfter(stripList, node, previous);
      previous = node;
      continue;
    }
    const day = startDay(run.started_at);
    let group = dayGroups.get(day);
    if (!group) {
      const heading = el('h2');
      const list = el('ol', { class: 'day-rows' });
      group = { heading, list, node: el('li', { class: 'day' }, heading, list) };
      dayGroups.set(day, group);
    }
    placeAfter(group.list, node, tails.get(day));
    tails.set(day, node);
  }
  for (const [day, group] of dayGroups) {
    if (!tails.has(day)) {
      group.node.remove();
      dayGroups.delete(day);
    }
  }
  previous = null;
  for (const day of [...tails.keys()].sort((a, b) => b - a)) {
    const node = dayGroups.get(day).node;
    placeAfter(stripList, node, previous);
    previous = node;
  }
  if (tails.size) labelDays();
}

function render(snapshot) {
  const anchor = scrollAnchor();
  const filmAnchor = filmPlace();
  runs = snapshot.runs;
  const selected = selectedSession();
  const seen = new Set();
  let previousFilm = null;
  let landed = 0;
  for (const run of runs) {
    seen.add(run.id);
    let entry = strips.get(run.id);
    if (entry) {
      updateStrip(entry, run);
    } else {
      entry = newStrip(run);
      strips.set(run.id, entry);
      if (!firstSnapshot && runShown(run, selected)) landed += 1;
    }
    const filmSlot = previousFilm ? previousFilm.nextSibling : filmList.firstChild;
    if (filmSlot !== entry.film.node) filmList.insertBefore(entry.film.node, filmSlot);
    previousFilm = entry.film.node;
  }
  for (const [id, entry] of strips) {
    if (!seen.has(id)) {
      entry.node.remove();
      entry.film.node.remove();
      strips.delete(id);
      // An open editor goes with its run, and its error with it.
      dismissToast('editor:' + id);
    }
  }
  arrangeRuns();
  applyFilter();
  renderRail();
  keepPlace(anchor);
  keepFilmPlace(filmAnchor);
  if (landed && anchor) showFresh(landed);
  firstSnapshot = false;
  const live = runs.filter(run => run.status === 'live').length;
  document.title = live ? '(' + live + ') ' + TITLE : TITLE;
}

// ── Loupe ────────────────────────────────────────────────────────

// The loupe's frame as the source of a toast, or null in the moment the loupe fades out after its
// run left the page.
function loupeSource() {
  const entry = strips.get(loupeAt.runId);
  return entry ? frameSource(entry.run, loupeAt.name) : null;
}

const loupeReveal = revealButton(() => loupeImage.getAttribute('src'), loupeSource);
const loupeFull = fullSizeLink('');
const loupeClose = el('button', { type: 'button', class: 'act', 'aria-label': 'Close', 'data-key': 'close' }, icon('x'));
loupeClose.addEventListener('click', closeLoupe);
const loupeCopy = el('button', { type: 'button', class: 'act', 'aria-label': 'Copy image', title: 'Copy image (' + COPY_KEYS + ')', 'data-key': 'copy-image' }, icon('copy'));
loupeCopy.addEventListener('click', copyLoupeImage);
const loupeGray = el('button', { type: 'button', class: 'act', 'aria-label': 'Grayscale', 'aria-pressed': 'false', title: 'Grayscale (G)', 'data-key': 'gray' }, icon('circle-half'));
loupeGray.addEventListener('click', toggleGray);
const loupeFlip = el('button', { type: 'button', class: 'act', 'aria-label': 'Flip horizontally', 'aria-pressed': 'false', title: 'Flip horizontally (H)', 'data-key': 'flip' }, icon('flip-horizontal'));
loupeFlip.addEventListener('click', toggleFlip);
document.getElementById('loupe-actions').append(loupeCopy, loupeGray, loupeFlip, loupeReveal, loupeFull, loupeClose);

function framesWithImages(entry) {
  return inProviderOrder(entry.run.providers).filter(card => frameShown(card) && hasImage(entry, card));
}

function showInLoupe() {
  const entry = strips.get(loupeAt.runId);
  const run = entry.run;
  const card = run.providers.find(candidate => candidate.name === loupeAt.name);
  const url = imageUrl(run, card);
  loupeImage.src = url;
  loupeImage.alt = providerName(card.name) + ' image for: ' + run.prompt;
  loupeFull.href = url;
  loupePrint.replaceChildren(...printParts(run, card));
  loupePrompt.textContent = run.prompt;
  loupeZoom = { scale: 1, x: 0, y: 0 };
  showLoupeView();
}

function openLoupe(runId, name) {
  if (loupe.hidden || !loupe.classList.contains('open')) {
    loupeLook.gray = false;
    loupeLook.flipped = false;
  }
  loupeAt = { runId, name };
  showInLoupe();
  clearTimeout(loupeClosing);
  if (loupeOpen) return;
  loupeOpen = true;
  loupe.hidden = false;
  loupe.append(toastRegion);
  loupe.focus();
  loupeOpening = requestAnimationFrame(() => {
    loupeOpening = requestAnimationFrame(() => loupe.classList.add('open'));
  });
}

// Back to the frame on screen when the loupe closed, which may not be the one it opened on: the
// selection follows the loupe, and the focus goes to that frame.
function closeLoupe() {
  loupeOpen = false;
  cancelAnimationFrame(loupeOpening);
  document.body.append(toastRegion);
  loupe.classList.remove('open');
  loupeGesture = null;
  const entry = strips.get(loupeAt.runId);
  const frame = entry && entry.frames.get(loupeAt.name);
  if (frame && frame.node.offsetParent !== null) select({ runId: loupeAt.runId, name: loupeAt.name }, { scroll: 'nearest' });
  else document.getElementById('strips').focus();
  loupeClosing = setTimeout(() => { loupe.hidden = true; }, reducedMotion.matches ? 0 : LOUPE_MS);
}

function stepAcross(direction) {
  const list = framesWithImages(strips.get(loupeAt.runId));
  const next = list[list.findIndex(card => card.name === loupeAt.name) + direction];
  if (next) {
    loupeAt.name = next.name;
    showInLoupe();
  }
}

// To the nearest strip up or down, in the current filter, that has an image: the same provider's
// when it has one there, else the strip's first.
function stepStrips(direction) {
  const order = visibleRunIds();
  for (let i = order.indexOf(loupeAt.runId) + direction; i >= 0 && i < order.length; i += direction) {
    const list = framesWithImages(strips.get(order[i]));
    if (list.length) {
      loupeAt = { runId: order[i], name: (list.find(card => card.name === loupeAt.name) || list[0]).name };
      showInLoupe();
      return;
    }
  }
}

// The loupe's image on the clipboard as a PNG, the image type every browser's clipboard takes: the
// file's own pixels, as the server sends a PNG, and any other type drawn on a canvas and encoded as
// PNG. clipboard.write starts within the key press or click, the PNG still on its way, since a
// browser may refuse a write that starts after the gesture.
function copyLoupeImage() {
  const url = loupeImage.getAttribute('src');
  const source = loupeSource();
  if (!source) return;
  const about = source.about;
  const failed = text => toast('copy', text, { about, error: true });
  if (!navigator.clipboard || !navigator.clipboard.write || typeof ClipboardItem === 'undefined') {
    failed('This browser cannot copy images.');
    return;
  }
  navigator.clipboard.write([new ClipboardItem({ 'image/png': pngOf(url) })]).then(
    () => toast('copy', 'Copied the image.', { about, lasts: COPY_TOAST_MS }),
    error => failed(error.name === 'NotAllowedError'
      ? 'The browser did not allow copying the image.'
      : 'Could not copy the image: ' + error.message));
}

async function pngOf(url) {
  const response = await fetch(url);
  if (!response.ok) throw new Error('the server answered ' + response.status);
  const blob = await response.blob();
  if (blob.type === 'image/png') return blob;
  const bitmap = await createImageBitmap(blob);
  const canvas = el('canvas', { width: String(bitmap.width), height: String(bitmap.height) });
  canvas.getContext('2d').drawImage(bitmap, 0, 0);
  bitmap.close();
  return new Promise((resolve, reject) => canvas.toBlob(
    png => (png ? resolve(png) : reject(new Error('the browser could not encode it as PNG'))), 'image/png'));
}

// ── Loupe view: zoom, pan, grayscale, flip ──

// Along one axis, the offset that keeps the zoomed image in the stage: centred while its extent
// fits in room, else leaving no gap at either edge. at is where the fitted image's edge sits in the
// stage, offset how far the zoom has moved it from there.
function pannedWithin(offset, at, extent, room) {
  if (extent <= room) return (room - extent) / 2 - at;
  return Math.min(-at, Math.max(room - extent - at, offset));
}

// Along one axis, the offset that keeps the image point under pointer (stage pixels) under it as
// the zoom goes from scale to next.
function zoomedAround(offset, at, pointer, scale, next) {
  return pointer - at - (pointer - at - offset) * next / scale;
}

// The zoom at which one image pixel is one pixel of the screen.
function actualZoom() {
  return loupeImage.naturalWidth / devicePixelRatio / loupeImage.offsetWidth;
}

// Draws the image at loupeZoom, kept in the stage, flipped and gray as loupeLook says. The flip is
// innermost, so a drag and the point under the pointer move the way the eye expects. Fitted, the
// image takes no zoom at all: the layout's whole pixels would leave it half a pixel off, blurred.
function showLoupeView() {
  const width = loupeImage.offsetWidth;
  const height = loupeImage.offsetHeight;
  const { scale } = loupeZoom;
  const fitted = scale === 1;
  loupeZoom.x = fitted ? 0 : pannedWithin(loupeZoom.x, loupeImage.offsetLeft, width * scale, loupeStage.clientWidth);
  loupeZoom.y = fitted ? 0 : pannedWithin(loupeZoom.y, loupeImage.offsetTop, height * scale, loupeStage.clientHeight);
  loupeImage.style.transform = (fitted ? '' : 'translate(' + loupeZoom.x + 'px, ' + loupeZoom.y + 'px) scale(' + scale + ')')
    + (loupeLook.flipped ? ' translate(100%, 0) scale(-1, 1)' : '');
  loupe.classList.toggle('pannable', width * scale > loupeStage.clientWidth || height * scale > loupeStage.clientHeight);
  loupe.classList.toggle('gray', loupeLook.gray);
  loupeGray.setAttribute('aria-pressed', String(loupeLook.gray));
  loupeFlip.setAttribute('aria-pressed', String(loupeLook.flipped));
}

// Zooms to next around a point of the stage, from the smaller of the fitted and the actual size up
// to LOUPE_ZOOM_MOST times the actual size. An image not loaded yet has no actual size to go by: the
// browser goes on showing the one before it, whose size is not the new image's, until it loads.
function zoomLoupe(next, pointerX, pointerY) {
  if (!loupeImage.complete || !loupeImage.naturalWidth || !loupeImage.offsetWidth) return;
  const actual = actualZoom();
  const scale = Math.min(Math.max(next, Math.min(1, actual)), Math.max(1, actual * LOUPE_ZOOM_MOST));
  loupeZoom.x = zoomedAround(loupeZoom.x, loupeImage.offsetLeft, pointerX, loupeZoom.scale, scale);
  loupeZoom.y = zoomedAround(loupeZoom.y, loupeImage.offsetTop, pointerY, loupeZoom.scale, scale);
  loupeZoom.scale = scale;
  showLoupeView();
}

function fitLoupe() {
  loupeZoom = { scale: 1, x: 0, y: 0 };
  showLoupeView();
}

function actualSizeLoupe() {
  zoomLoupe(actualZoom(), loupeStage.clientWidth / 2, loupeStage.clientHeight / 2);
}

function toggleGray() {
  loupeLook.gray = !loupeLook.gray;
  showLoupeView();
}

function toggleFlip() {
  loupeLook.flipped = !loupeLook.flipped;
  showLoupeView();
}

// Moves the view across an image larger than the stage, as scrolling would: right shows more of the
// image's right side, down more of its foot. An image that fits stays where it is.
function panLoupe(right, down) {
  if (!loupe.classList.contains('pannable')) return;
  loupeZoom.x -= right * loupeStage.clientWidth * LOUPE_PAN_STEP;
  loupeZoom.y -= down * loupeStage.clientHeight * LOUPE_PAN_STEP;
  showLoupeView();
}

// The wheel, and a pinch, over the stage zoom around the pointer; Safari sends a pinch as gesture
// events, scale counting from the gesture's start, and a wheel event during one is its echo.
loupeStage.addEventListener('wheel', event => {
  event.preventDefault();
  if (loupeGesture !== null) return;
  const stage = loupeStage.getBoundingClientRect();
  zoomLoupe(loupeZoom.scale * wheelFactor(event), event.clientX - stage.left, event.clientY - stage.top);
}, { passive: false });
loupeStage.addEventListener('gesturestart', event => {
  event.preventDefault();
  loupeGesture = loupeZoom.scale;
});
loupeStage.addEventListener('gesturechange', event => {
  event.preventDefault();
  if (loupeGesture === null) return;
  const stage = loupeStage.getBoundingClientRect();
  zoomLoupe(loupeGesture * event.scale, event.clientX - stage.left, event.clientY - stage.top);
});
loupeStage.addEventListener('gestureend', () => { loupeGesture = null; });

// A drag on an image too large for the stage pans it. The browser's own drag of the image stays
// off then, and the click that ends a drag leaves the loupe open.
loupeImage.addEventListener('pointerdown', event => {
  if (event.button !== 0 || !loupe.classList.contains('pannable')) return;
  loupeImage.setPointerCapture(event.pointerId);
  loupeDrag = { x: event.clientX, y: event.clientY, moved: false };
  loupe.classList.add('panning');
});
loupeImage.addEventListener('pointermove', event => {
  if (!loupeDrag) return;
  loupeZoom.x += event.clientX - loupeDrag.x;
  loupeZoom.y += event.clientY - loupeDrag.y;
  loupeDrag = { x: event.clientX, y: event.clientY, moved: true };
  showLoupeView();
});
for (const type of ['pointerup', 'pointercancel']) {
  loupeImage.addEventListener(type, () => {
    loupe.classList.remove('panning');
    if (loupeDrag && loupeDrag.moved) swallowClick();
    loupeDrag = null;
  });
}
// The click a drag ends with, which comes in the same task as the pointerup, never reaches the
// handler that closes the loupe.
function swallowClick() {
  const swallow = event => event.stopImmediatePropagation();
  loupe.addEventListener('click', swallow, { capture: true, once: true });
  setTimeout(() => loupe.removeEventListener('click', swallow, { capture: true }), 0);
}

// Every address on this page starts with its secret token, so no drag hands one to another app. An
// image drags out as itself: with the drag's data emptied, the browser still gives the drop target
// the image's bytes and a file named after the address's last part ("0.jpg"), but no address. A link
// has nothing to give but its address, so it does not drag at all; neither does the loupe's image
// while it is larger than the stage, where a drag pans it. Zoomed in but still fitting, it drags out
// as itself. Text selected in a prompt holds no address and drags as text.
document.addEventListener('dragstart', event => {
  const source = event.target;
  if (!(source instanceof Element)) return;
  if (source.closest('a[href]') || (source === loupeImage && loupe.classList.contains('pannable'))) event.preventDefault();
  else if (source instanceof HTMLImageElement) event.dataTransfer.clearData();
}, { capture: true });

// The image is laid out again when it loads, and when the stage changes size: with the window, and
// with the caption under it, whose prompt takes up to a few lines.
loupeImage.addEventListener('load', showLoupeView);
new ResizeObserver(() => {
  if (!loupe.hidden) showLoupeView();
}).observe(loupeStage);

// The toasts' buttons are stops too: the toasts are in the loupe while it is open.
function trapFocus(event) {
  const stops = [...loupe.querySelectorAll('button, a[href]')];
  const at = stops.indexOf(document.activeElement);
  const next = event.shiftKey ? (at <= 0 ? stops.length - 1 : at - 1) : (at + 1) % stops.length;
  stops[next].focus();
}

const LOUPE_KEYS = {
  Escape: closeLoupe,
  ' ': closeLoupe,
  ArrowLeft: () => stepAcross(-1),
  ArrowRight: () => stepAcross(1),
  ArrowUp: () => stepStrips(-1),
  ArrowDown: () => stepStrips(1),
  r: () => loupeReveal.click(),
  R: () => loupeReveal.click(),
  0: fitLoupe,
  f: fitLoupe,
  F: fitLoupe,
  1: actualSizeLoupe,
  g: toggleGray,
  G: toggleGray,
  h: toggleFlip,
  H: toggleFlip,
  Tab: trapFocus,
};

// With Shift the arrow keys move around the image instead of to another one.
const LOUPE_PAN_KEYS = {
  ArrowLeft: () => panLoupe(-1, 0),
  ArrowRight: () => panLoupe(1, 0),
  ArrowUp: () => panLoupe(0, -1),
  ArrowDown: () => panLoupe(0, 1),
};

loupe.addEventListener('keydown', event => {
  // Cmd+C (Ctrl+C off macOS) copies the image, or the text selected in the loupe or a toast when there is some.
  if (event.key.toLowerCase() === 'c' && (ON_MAC ? event.metaKey : event.ctrlKey) && !event.altKey && !event.shiftKey) {
    const selection = getSelection();
    if (!selection.isCollapsed && loupe.contains(selection.anchorNode)) return;
    event.preventDefault();
    copyLoupeImage();
    return;
  }
  if (event.metaKey || event.ctrlKey || event.altKey) return;
  // Space on one of the loupe's buttons presses it; anywhere else it closes the loupe, as it opened
  // it, unless it is the same press held down.
  if (event.key === ' ' && (event.repeat || event.target !== loupe)) return;
  const action = (event.shiftKey && LOUPE_PAN_KEYS[event.key]) || LOUPE_KEYS[event.key];
  if (!action) return;
  event.preventDefault();
  action(event);
});

loupe.addEventListener('click', event => {
  if (!event.target.closest('.loupe-image, .loupe-caption, .loupe-actions, .toast')) closeLoupe();
});

// ── Wiring ───────────────────────────────────────────────────────

deleteProject.addEventListener('click', () => askToDeleteProject(selectedSession()));
clearGone.addEventListener('click', askToClearGone);
confirmDelete.addEventListener('click', deleteListed);
confirmCancel.addEventListener('click', () => confirmDialog.close());
// Escape closes the dialog, except while a delete it sent is still unanswered.
confirmDialog.addEventListener('cancel', event => {
  if (deleting && deleting.busy) event.preventDefault();
});
// The toasts move into the dialog while it is open, as into the loupe: the rest of the page is
// inert then, under the dialog's backdrop.
confirmDialog.addEventListener('close', () => {
  deleting = null;
  document.body.append(toastRegion);
});

fresh.addEventListener('click', () => {
  window.scrollTo(0, 0);
  clearFresh();
});

window.addEventListener('scroll', () => {
  if (unseen && window.scrollY <= 2) clearFresh();
}, { passive: true });

// Another project starts with its first frame selected, unless the selected one is in it.
window.addEventListener('hashchange', () => {
  selectionIndex = 0;
  applyFilter();
  renderRail();
  clearFresh();
  window.scrollTo(0, 0);
});

for (const input of themeInputs) {
  input.addEventListener('change', () => {
    applyTheme(input.value);
    rememberTheme(input.value);
  });
}

for (const input of groupInputs) {
  input.addEventListener('change', () => {
    grouping = input.value;
    rememberGroup(grouping);
    arrangeRuns();
    layWall();
    ensureSelection();
    showSelection();
    selectedNode()?.scrollIntoView({ block: 'nearest' });
  });
}

// The panels as the browser remembers them. Whether the rail is a panel follows the window's width.
setPanels(savedPanels());
window.addEventListener('resize', showPanels);

// The page's clock: the times, the retry countdowns and the seconds of frames at work, on the wall
// and in the inspector.
setInterval(() => {
  if (dayGroups.size && startDay(Date.now()) !== labelledToday) labelDays();
  for (const time of document.querySelectorAll('time.when')) setText(time, relative(time.dateTime));
  showRecency();
  for (const left of document.querySelectorAll('.left')) setText(left, timeLeft(Number(left.dataset.ends)));
  for (const secs of document.querySelectorAll('.secs[data-since]')) setText(secs, elapsed(Number(secs.dataset.since)));
}, 1000);

// A server of another version, which an open tab reconnects to after a plugin update, can send
// snapshots this script does not understand, so the tab reloads to get that server's script. It
// reloads once per version: a tab that comes back still out of step says so instead of reloading
// again. A server that names no version predates this check, and its snapshots are older than this
// script, which reads them. True when the snapshot must not be drawn.
function outlivedServer(snapshot) {
  if (snapshot.version === undefined) return false;
  if (snapshot.version === PAGE_VERSION) {
    forgetReload();
    dismissToast('version');
    return false;
  }
  if (reloadOnce(snapshot.version)) location.reload();
  else toast('version', 'The gallery server is now version ' + snapshot.version + ': reload the page', { error: true, lasts: 'until replaced', capped: false });
  return true;
}

// True, and recorded, when this tab has not yet reloaded for version. A browser that blocks site
// data throws on any use of sessionStorage; such a tab never reloads on its own.
function reloadOnce(version) {
  try {
    if (sessionStorage.getItem(RELOAD_KEY) === version) return false;
    sessionStorage.setItem(RELOAD_KEY, version);
    return true;
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
    return false;
  }
}

function forgetReload() {
  try {
    sessionStorage.removeItem(RELOAD_KEY);
  } catch (error) {
    if (!(error instanceof DOMException)) throw error;
  }
}

// What the connection toast last said, null until the first open or drop. The first open says
// nothing; a drop shows until the next open, which says Live and fades. Each state shows once, so a
// toast closed while reconnecting stays closed until the state changes.
let connectionSaid = null;

function sayConnection(text, options) {
  if (text === connectionSaid) return;
  connectionSaid = text;
  toast('connection', text, { ...options, capped: false });
}

function connect() {
  const source = new EventSource('events');
  source.onopen = () => {
    if (connectionSaid === null) connectionSaid = 'Live';
    else sayConnection('Live', { lasts: LIVE_TOAST_MS });
  };
  source.onmessage = event => {
    const snapshot = JSON.parse(event.data);
    if (!outlivedServer(snapshot)) render(snapshot);
  };
  source.onerror = () => {
    if (source.readyState === EventSource.CLOSED) {
      sayConnection('Turned away: open the address the image tool printed', { error: true });
      setTimeout(connect, 5000);
    } else {
      sayConnection('Reconnecting\u2026');
    }
  };
}

connect();
