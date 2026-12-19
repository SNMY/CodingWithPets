import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import vm from 'node:vm';

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');

// Minimal DOM harness verifying v6.1:
// 1) Zero Pet Overlap in Habitat C (`classicPlayhead`) even at Large petScale=4 & 7 pets
// 2) Pets stand ON TOP of 3D Ivory Grand Piano keys (`top: -13px`, zero overlap, zero theme-dyeing)
// 3) Luminous Comet-Head Perimeter Progress Ring + Footer HUD Hover Spotlight Resonance
// 4) Double-Click "Squad Huddle (召集开小会)" physical transit & Milestone Pixel Crown SVG
// 5) Zen Focus / Screen-Mirroring Auto-Mute (`isZenMuted`) & 3-Tab Settings Control Center
class MockEl {
  constructor(tag) {
    this.tagName = tag.toUpperCase();
    this.id = '';
    this.className = '';
    this._textContent = '';
    this._innerHTML = '';
    this.title = '';
    this.style = {
      setProperty(k, v) { this[k] = v; },
      removeProperty(k) { delete this[k]; }
    };
    this.attrs = new Map();
    this.children = [];
    this.parentElement = null;
    this.listeners = new Map();
    this.width = 400;
    this.height = 22;
    this.nodeType = 1;
    this.offsetTop = 0;
    this.offsetLeft = 0;
    this.offsetWidth = 640;
    this.offsetHeight = 96;
    this.offsetParent = {};
    const self = this;
    this.classList = {
      _set: new Set(),
      add(c) { this._set.add(c); self.className = Array.from(this._set).join(' '); },
      remove(c) { this._set.delete(c); self.className = Array.from(this._set).join(' '); },
      has(c) { return this._set.has(c); },
      contains(c) { return this._set.has(c); },
      toggle(c, force) {
        const want = force !== undefined ? Boolean(force) : !this._set.has(c);
        if (want) this._set.add(c); else this._set.delete(c);
        self.className = Array.from(this._set).join(' ');
        return want;
      }
    };
  }
  set textContent(v) { this._textContent = String(v ?? ''); }
  get textContent() {
    if (this.children.length > 0 && !this._textContent) {
      return this.children.map((c) => c.textContent).join('');
    }
    return this._textContent;
  }
  set innerHTML(v) {
    this._innerHTML = v;
    this._textContent = '';
    this.children = [];
    if (v.includes('pp-pr-svg')) {
      const svg = new MockEl('svg'); svg.className = 'pp-pr-svg';
      for (const cls of ['pp-pr-stop1', 'pp-pr-stop2']) {
        const s = new MockEl('stop'); s.className = cls; svg.appendChild(s);
      }
      for (const cls of ['pp-pr-track', 'pp-pr-tick80', 'pp-pr-prog']) {
        const r = new MockEl('rect'); r.className = cls; svg.appendChild(r);
      }
      for (const cls of ['pp-pr-comet-halo', 'pp-pr-comet', 'pp-pr-comet-core']) {
        const c = new MockEl('circle'); c.className = cls; svg.appendChild(c);
      }
      this.appendChild(svg);
      const badge = new MockEl('div'); badge.className = 'pp-pr-spotbadge';
      this.appendChild(badge);
      return;
    }
    if (v.includes('pp-actors-pool')) {
      const track = new MockEl('div'); track.className = 'pp-track';
      const fill = new MockEl('div'); fill.className = 'pp-track-fill';
      track.appendChild(fill);
      this.appendChild(track);
      const pool = new MockEl('div'); pool.className = 'pp-actors-pool';
      this.appendChild(pool);
      const db = new MockEl('div'); db.id = 'pp-director-bubble'; db.className = 'pp-director-bubble';
      this.appendChild(db);
      return;
    }
    if (v.includes('pp-facing-wrap')) {
      const fw = new MockEl('div'); fw.className = 'pp-facing-wrap';
      const hw = new MockEl('div'); hw.className = 'pp-hop-wrap';
      const aura = new MockEl('div'); aura.className = 'pp-pet-aura';
      const acc = new MockEl('div'); acc.className = 'pp-accessory';
      const crown = new MockEl('div'); crown.className = 'pp-crown';
      const fx = new MockEl('div'); fx.className = 'pp-fx-layer';
      const img = new MockEl('img'); img.className = 'pp-sprite';
      hw.appendChild(aura); hw.appendChild(acc); hw.appendChild(crown); hw.appendChild(fx); hw.appendChild(img); fw.appendChild(hw);
      this.appendChild(fw);
      return;
    }
    if (v.includes('pp-db-line')) {
      this._textContent = v.replace(/<[^>]+>/g, '');
      return;
    }
    for (const cls of ['pp-fh-mute', 'pp-fh-ring-prg', 'pp-fh-txt', 'pp-fh-extra']) {
      if (v.includes(cls)) {
        const c = new MockEl('div');
        c.className = cls;
        c.parentElement = this;
        this.children.push(c);
      }
    }
  }
  get innerHTML() { return this._innerHTML; }
  get lastElementChild() { return this.children[this.children.length - 1] || null; }
  get nextElementSibling() {
    if (!this.parentElement) return null;
    const idx = this.parentElement.children.indexOf(this);
    return idx >= 0 ? (this.parentElement.children[idx + 1] || null) : null;
  }
  get previousElementSibling() {
    if (!this.parentElement) return null;
    const idx = this.parentElement.children.indexOf(this);
    return idx > 0 ? (this.parentElement.children[idx - 1] || null) : null;
  }
  hasAttribute(k) { return this.attrs.has(k); }
  setAttribute(k, v) { this.attrs.set(k, String(v)); if (k === 'id') this.id = String(v); }
  getAttribute(k) { return this.attrs.get(k) ?? null; }
  removeAttribute(k) { this.attrs.delete(k); }
  contains(node) {
    let cur = node;
    while (cur) { if (cur === this) return true; cur = cur.parentElement; }
    return false;
  }
  appendChild(ch) {
    if (ch.parentElement) ch.remove();
    ch.parentElement = this;
    this.children.push(ch);
    return ch;
  }
  insertBefore(ch, ref) {
    if (ch.parentElement) ch.remove();
    ch.parentElement = this;
    const idx = this.children.indexOf(ref);
    if (idx >= 0) this.children.splice(idx, 0, ch);
    else this.children.push(ch);
    return ch;
  }
  remove() {
    if (!this.parentElement) return;
    const idx = this.parentElement.children.indexOf(this);
    if (idx >= 0) this.parentElement.children.splice(idx, 1);
    this.parentElement = null;
  }
  addEventListener(ev, fn) { this.listeners.set(ev, fn); }
  removeEventListener(ev) { this.listeners.delete(ev); }
  focus() {}
  click() {}
  dispatchEvent() { return true; }
  getClientRects() { return [{ width: 640, height: 96 }]; }
  getBoundingClientRect() { return { left: 100, right: 740, top: 600, bottom: 696, width: 640, height: 96 }; }
  getContext() {
    return {
      save() {}, restore() {}, scale() {}, clearRect() {}, fillRect() {},
      beginPath() {}, roundRect() {}, arc() {}, fill() {}, stroke() {},
      strokeText() {}, fillText() {},
      fillStyle: '', strokeStyle: '', font: '', textAlign: '', textBaseline: '', lineWidth: 1,
      createLinearGradient() { return { addColorStop() {} }; }
    };
  }
  closest(selectorGroup) {
    const sels = String(selectorGroup || '').split(',');
    let cur = this;
    while (cur) {
      if (sels.some((s) => matchesSelector(cur, s))) return cur;
      cur = cur.parentElement;
    }
    return null;
  }
  querySelector(sel) { return findInTree(this, sel)[0] || null; }
  querySelectorAll(sel) { return findInTree(this, sel); }
}

function matchesSelector(el, single) {
  const s = single.trim();
  if (!s) return false;
  if (s === 'rect') return el.tagName === 'RECT';
  if (s === 'button') return el.tagName === 'BUTTON';
  if (s === 'input') return el.tagName === 'INPUT';
  if (s === 'div') return el.tagName === 'DIV';
  if (s === 'main') return el.tagName === 'MAIN';
  if (s === 'section') return el.tagName === 'SECTION';
  if (s.startsWith('#')) return el.id === s.slice(1);
  if (s.startsWith('.')) {
    const mAttr = s.match(/^\.([a-zA-Z0-9_-]+)\[([a-zA-Z0-9_-]+)="([^"]+)"\]$/);
    if (mAttr) {
      return (el.className || '').split(/\s+/).includes(mAttr[1]) && el.getAttribute(mAttr[2]) === mAttr[3];
    }
    return (el.className || '').split(/\s+/).includes(s.slice(1));
  }
  const mCascade = s.match(/^\[data-testid="conversation-view"\]\[data-cascade-id\]$/);
  if (mCascade) return el.getAttribute('data-testid') === 'conversation-view' && Boolean(el.getAttribute('data-cascade-id'));
  if (s === '[data-cascade-id]') return Boolean(el.getAttribute('data-cascade-id'));
  if (s === '[data-lexical-editor="true"]') return el.getAttribute('data-lexical-editor') === 'true';
  const mRole = s.match(/^\[role="([^"]+)"\]$/);
  if (mRole) return el.getAttribute('role') === mRole[1];
  const mTest = s.match(/^\[data-testid="([^"]+)"\]$/);
  if (mTest) return el.getAttribute('data-testid') === mTest[1];
  const mQuota = s.match(/^\[data-testid\*="quota"\]$/);
  if (mQuota) return (el.getAttribute('data-testid') || '').includes('quota');
  return false;
}

function findInTree(root, selectorGroup) {
  const sels = selectorGroup.split(',');
  const out = [];
  function walk(node) {
    for (const ch of node.children) {
      if (sels.some((s) => matchesSelector(ch, s))) out.push(ch);
      walk(ch);
    }
  }
  walk(root);
  return out;
}

const docEl = new MockEl('html');
const head = new MockEl('head');
const body = new MockEl('body');
docEl.appendChild(head);
docEl.appendChild(body);

const convView = new MockEl('div');
convView.setAttribute('data-testid', 'conversation-view');
convView.setAttribute('data-cascade-id', '440d7eac-b2f0-43df-95df-a6edf2137545');
const scrollViewport = new MockEl('div');
scrollViewport._computedStyle = { position: 'relative', overflowY: 'auto', paddingBottom: '120px' };
scrollViewport.scrollHeight = 1200;
scrollViewport.clientHeight = 700;
scrollViewport.scrollTop = 500;
scrollViewport.getBoundingClientRect = () => ({ left: 100, right: 740, top: 40, bottom: 700, width: 640, height: 660 });
convView.appendChild(scrollViewport);

const composerWrap = new MockEl('div');
const composerCard = new MockEl('div');
composerCard.className = 'surface-composer-card';
const toolbar = new MockEl('div');
toolbar.setAttribute('data-testid', 'input-box-bottom-toolbar');
toolbar.getBoundingClientRect = () => ({ left: 100, right: 740, top: 660, bottom: 696, width: 640, height: 36 });
const modelBtn = new MockEl('button');
modelBtn.textContent = 'Gemini 4 Carbon High';
const turboBtn = new MockEl('button');
turboBtn.setAttribute('data-testid', 'permissions-selector-trigger');
turboBtn.textContent = 'Turbo';
toolbar.appendChild(modelBtn);
toolbar.appendChild(turboBtn);
composerCard.appendChild(toolbar);
composerWrap.appendChild(composerCard);
convView.appendChild(composerWrap);
body.appendChild(convView);

const docListeners = new Map();
const winListeners = new Map();
const pendingTimeouts = [];
let mockNowMs = 1000;
let lastRafFn = null;
let createdAudioContexts = [];
let synthesizedOscFreqs = [];
let hammerStrikesTriggered = 0;
let periodicWavesApplied = 0;
class MockAudioParam {
  constructor(v = 0) { this.value = v; }
  setValueAtTime(v) { this.value = v; }
  linearRampToValueAtTime(v) { this.value = v; }
  exponentialRampToValueAtTime(v) { this.value = v; }
  cancelScheduledValues() {}
}
class MockAudioContext {
  constructor() {
    this.state = 'running';
    this.currentTime = 1.0;
    this.sampleRate = 44100;
    this.destination = {};
    this.suspendCalls = 0;
    this.resumeCalls = 0;
    this.closeCalls = 0;
    createdAudioContexts.push(this);
  }
  createPeriodicWave(real, imag) {
    return { len: imag.length };
  }
  createBuffer(_ch, len, _sr) {
    const arr = new Float32Array(len);
    return { getChannelData() { return arr; } };
  }
  createBufferSource() {
    return {
      buffer: null,
      connect() {},
      start() { hammerStrikesTriggered += 1; },
      stop() {}
    };
  }
  createGain() {
    return { gain: new MockAudioParam(1), connect() {}, disconnect() {} };
  }
  createBiquadFilter() {
    return { type: 'lowpass', Q: new MockAudioParam(0.7), frequency: new MockAudioParam(1200), connect() {}, disconnect() {} };
  }
  createOscillator() {
    const osc = {
      type: 'sine',
      setPeriodicWave() { periodicWavesApplied += 1; },
      frequency: {
        value: 440,
        setValueAtTime(v) { this.value = v; synthesizedOscFreqs.push(v); },
        exponentialRampToValueAtTime(v) { this.value = v; }
      },
      onended: null,
      connect() {},
      start() {},
      stop() {}
    };
    return osc;
  }
  suspend() { this.suspendCalls += 1; this.state = 'suspended'; return Promise.resolve(); }
  resume() { this.resumeCalls += 1; this.state = 'running'; return Promise.resolve(); }
  close() { this.closeCalls += 1; this.state = 'closed'; return Promise.resolve(); }
}

const sandbox = {
  window: null,
  AudioContext: MockAudioContext,
  innerWidth: 1280,
  innerHeight: 800,
  getComputedStyle: (el) => (el && el._computedStyle) ? el._computedStyle : ({ position: 'static', borderTopLeftRadius: '16px' }),
  addEventListener(ev, fn) {
    if (!winListeners.has(ev)) winListeners.set(ev, new Set());
    winListeners.get(ev).add(fn);
  },
  removeEventListener(ev, fn) {
    if (winListeners.has(ev)) winListeners.get(ev).delete(fn);
  },
  document: {
    documentElement: docEl,
    activeElement: null,
    visibilityState: 'visible',
    head,
    body,
    createElement: (t) => new MockEl(t),
    createTextNode: (txt) => { const n = new MockEl('#text'); n.textContent = txt; return n; },
    getElementById: (id) => findInTree(docEl, '#' + id)[0] || null,
    querySelector: (s) => findInTree(docEl, s)[0] || null,
    querySelectorAll: (s) => findInTree(docEl, s),
    addEventListener(ev, fn) {
      if (!docListeners.has(ev)) docListeners.set(ev, new Set());
      docListeners.get(ev).add(fn);
    },
    removeEventListener(ev, fn) {
      if (docListeners.has(ev)) docListeners.get(ev).delete(fn);
    },
  },
  MutationObserver: class { observe() {} disconnect() {} },
  ResizeObserver: class { observe() {} disconnect() {} },
  performance: { now: () => mockNowMs },
  requestAnimationFrame: (fn) => { lastRafFn = fn; return 1; },
  cancelAnimationFrame: () => { lastRafFn = null; },
  setTimeout: (fn, ms) => { const id = pendingTimeouts.length + 1; pendingTimeouts.push({ id, fn, ms }); return id; },
  clearTimeout: () => {},
  devicePixelRatio: 2,
};
sandbox.window = sandbox;
const namedBridgeEvents = [];
let debugFallbackCalls = 0;
sandbox.__prismPetBridgeName = '__ppBridge_99999_1';
sandbox.__ppBridge_99999_1 = (s) => namedBridgeEvents.push(JSON.parse(s));
sandbox.console = { debug() { debugFallbackCalls += 1; } };

const src = fs.readFileSync(path.join(REPO_ROOT, 'dist/prism-frontend.js'), 'utf8');
vm.runInNewContext(src, sandbox);

// 1) Mount 5-Pet Squad at Large petScale=4 + Grand Piano + Morning Matcha (`forest-light`) + Crown Accessory!
sandbox.__prismPetSync({
  species: 'voltchu',
  companions: ['tiger', 'nyx', 'redpanda', 'dragon'],
  squadFormation: 'classicPlayhead',
  ownerName: '小明',
  petNicknames: { voltchu: '皮卡丘' },
  detailTier: 'hd',
  isPixelated: false,
  carrierMode: 'relay',
  musicVisualizer: 'piano',
  petScale: 4,
  themeMode: 'forestLight',
  resolvedTheme: 'forest-light',
  isDarkPalette: false,
  accentTone: 'emerald',
  accentHex: '#15803D',
  accessoryMode: 'auto',
  equippedAccessory: 'crown',
  deepThemeCards: true,
  petVisible: true,
  showPerimeterRing: true,
  socialTheater: true,
  focusMute: false,
  autoMirrorMute: true,
  isScreenMirrored: false,
  isHostFrontmost: true,
  isZenMuted: false,
  showBubbles: true,
  showFooterHUD: true,
  dialogInteraction: true,
  approvalAlert: true,
  vitalityLink: true,
  statsEnabled: true,
  greetings: ['小明摸摸~ 皮卡丘最开心啦 ♥'],
  css: fs.readFileSync(path.join(REPO_ROOT, 'theme/prism-lite.css'), 'utf8'),
  squadSprites: {
    voltchu: { idle: 'data:image/png;base64,V1', walk: 'data:image/png;base64,V2', sleep: 'data:image/png;base64,VSLEEP' },
    tiger: { idle: 'data:image/png;base64,T1', walk: 'data:image/png;base64,T2', sleep: 'data:image/png;base64,TSLEEP' },
    nyx: { idle: 'data:image/png;base64,N1', walk: 'data:image/png;base64,N2' },
    redpanda: { idle: 'data:image/png;base64,R1', walk: 'data:image/png;base64,R2' },
    dragon: { idle: 'data:image/png;base64,D1', walk: 'data:image/png;base64,D2' },
  },
  metrics: {
    cid: '440d7eac-b2f0-43df-95df-a6edf2137545',
    pct: 18,
    usedLabel: '92.0K',
    cacheLabel: '99%',
    lastOutLabel: '512',
    totalOutLabel: '48.2K',
    vitality: 'energetic',
  },
  geminiQuota: {
    fiveHourRemainingPct: 91,
    fiveHourResetISO: new Date(Date.now() + (3 * 3600 + 33 * 60 + 20) * 1000).toISOString(),
    fiveHourResetLabel: '3小时33分后回满',
    weeklyRemainingPct: 70,
    weeklyResetISO: new Date(Date.now() + (4 * 86400 + 14 * 3600 + 120) * 1000).toISOString(),
    weeklyResetLabel: '4天14小时后回满',
  },
  statsSummary: {
    day: { duration: '2h 15m', keys: 1840, chars: 1520, billableTok: '1.2M', outTok: '48K', cacheTok: '26M', turns: 42 },
    activeDaysYear: 12,
    highestAccessory: 'crown',
    unlockedAccessories: ['clover', 'ribbon', 'note', 'crown'],
    hours24: Array.from({ length: 24 }, (_, h) => ({ h, tok: 1000, keys: 50, min: 10 })),
    days7: Array.from({ length: 7 }, (_, i) => ({ d: '12-0' + (i + 6), tok: 5000, keys: 200, min: 45 }))
  }
});

// Check 1: Pets stand ON TOP of 23.5px Open-Lid Grand Piano keys (`top: -24px`), while piano clears Perimeter Ring!
const stage = sandbox.document.getElementById('pp-playhead-stage');
const actors = stage.querySelectorAll('.pp-actor');
assert.equal(actors.length, 5, 'All 5 squad pets must mount');
assert.equal(actors[0].style.top, '-14px', 'Pets must rest paws naturally on compact 16px piano ivory front deck (-14px) while piano docks flush above micro-inlaid ring');
assert.equal(composerCard.style.marginTop || '', '', 'Composer must NEVER get marginTop that stretches opaque parent backgrounds into a colored slab');
assert.ok(parseInt(scrollViewport.style.paddingBottom, 10) >= 180, `Conversation scroll viewport must receive transparent bottom clearance padding so bottom text never hides behind pets/piano (got ${scrollViewport.style.paddingBottom})`);
assert.equal(scrollViewport.style.scrollPaddingBottom, scrollViewport.style.paddingBottom, 'scrollPaddingBottom must match paddingBottom so scrollIntoView also clears pets/piano');
assert.ok(scrollViewport.scrollTop > 500, 'Pinned-to-bottom conversation scroll viewport must auto-advance scrollTop when clearance expands');
assert.equal(docEl.getAttribute('data-prism-pet-cards'), '1', 'Deep sidebar & message stationery cards attribute must be active by default');

// Exercise Zero-Lag Frame-0 Piano Strike (white key, black key, spacebar chord, enter glissando)!
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.35, isBlack: false, intensity: 0.96 });
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.62, isBlack: true, intensity: 0.96 });
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.50, special: 'space', intensity: 0.98 });

// Check 2: ZERO overlap in Habitat C (`classicPlayhead`) even at petScale=4 (64px) & left-edge pct=18%!
const xPositions = actors.map((a) => parseFloat(a.getAttribute('data-xpct'))).sort((a, b) => a - b);
for (let i = 1; i < xPositions.length; i++) {
  const gap = xPositions[i] - xPositions[i - 1];
  assert.ok(gap >= 8.5, `Habitat C pets must never overlap! Got gap=${gap.toFixed(2)}% between ${xPositions[i - 1]} and ${xPositions[i]}`);
}

// Check 3: 3-Tier Resolution-Matched Headwear Accessories + Proportional Scaling!
const mainAcc = actors[0].querySelector('.pp-accessory');
const mainCrown = actors[0].querySelector('.pp-crown');
assert.equal(mainAcc.getAttribute('data-acc'), 'crown');
assert.equal(mainAcc.getAttribute('data-acc-tier'), 'hd');
assert.ok(mainCrown && mainCrown.innerHTML.includes('viewBox="0 0 64 46"') && mainCrown.innerHTML.includes('geometricPrecision'), 'HD tier must render smooth vector-illustrated crown without jagged crispEdges');
assert.equal(actors[1].querySelector('.pp-accessory').innerHTML, '', 'Companions keep clean sides so Main Pet stands out');

// Switch pet to `pixel16` -> Crown immediately switches to matching `8x6` crispEdges dot-matrix grid!
sandbox.__prismPetSync({ detailTier: 'pixel16', isPixelated: true });
assert.ok(mainCrown.innerHTML.includes('viewBox="0 0 8 6"') && mainCrown.innerHTML.includes('crispEdges'), 'pixel16 tier must render 1:1 grid-locked 8x6 dot-matrix crown');
// Switch pet to `pixel32` -> Crown switches to `16x12` 16-bit pixel crown!
sandbox.__prismPetSync({ detailTier: 'pixel32', isPixelated: true });
assert.ok(mainCrown.innerHTML.includes('viewBox="0 0 16 12"') && mainCrown.innerHTML.includes('crispEdges'), 'pixel32 tier must render 16x12 16-bit pixel crown');
// Restore HD
sandbox.__prismPetSync({ detailTier: 'hd', isPixelated: false });

// Verify Piano visualizer source contains ZERO theme-color (`baseStr`) AND ZERO artificial amber/gold glow inside `draw3DPiano`!
const pianoModuleSrc = fs.readFileSync(path.join(REPO_ROOT, 'web/modules/06-music-visualizer.js'), 'utf8');
const draw3DPianoSection = pianoModuleSrc.slice(pianoModuleSrc.indexOf('function draw3DPiano'));
assert.equal(draw3DPianoSection.includes('baseStr'), false, 'Acoustic Grand Piano must have ZERO theme-color green/purple dyeing!');
assert.equal(draw3DPianoSection.includes('#FBBF24') || draw3DPianoSection.includes('#FEF08A'), false, 'Pressed piano keys must use pure physical gray shadow instead of artificial amber/yellow glow!');

// Verify Unified 5-Tier Tonal CSS System (`--pp-s0`..`--pp-s4`, `.agy-user-bubble-frame` reset, `[data-testid="conversation-row-sidebar"]`, borderless AI prose)
const themeCSS = fs.readFileSync(path.join(REPO_ROOT, 'theme/prism-lite.css'), 'utf8');
assert.ok(themeCSS.includes('--pp-s0') && themeCSS.includes('--pp-s4') && themeCSS.includes('--color-card'), 'Theme CSS must define unified 5-tier surface tokens and Tailwind v4 --color-* aliases');
assert.ok(themeCSS.includes('.agy-user-bubble-frame') && themeCSS.includes('conversation-row-sidebar') && themeCSS.includes('.agy-row-actions'), 'Theme CSS must align real host sidebar rows, row-action trays, and user bubble outer frames');
assert.equal(themeCSS.includes('[data-testid="planner-response-text"]:not(:empty)'), false, 'Editorial flow must NOT trap AI prose inside fragmented wrapper boxes!');

// Verify Circular Ring Deduplication + Percentage-Only Context + Default 5h & 7d Official Gemini Quota + Live Countdowns!
const hudPillForQuota = sandbox.document.getElementById('pp-footer-hud-pill');
assert.equal(hudPillForQuota.getAttribute('data-show-miniring'), '1', 'Footer HUD must always keep its crisp 14px circular ring visible alongside context %');
assert.equal(hudPillForQuota.querySelector('.pp-fh-ring-prg').getAttribute('stroke-dashoffset'), '82.0', 'Circular SVG ring must reflect 18% progress (offset 82.0)');
const hudTxtHTML = hudPillForQuota.querySelector('.pp-fh-txt').innerHTML;
assert.ok(hudTxtHTML.includes('ctx ') && hudTxtHTML.includes('18%') && !hudTxtHTML.includes('上下文') && !hudTxtHTML.includes('92.0K'), 'Context must use compact English ctx XX% format');
const hudExtraHTML = hudPillForQuota.querySelector('.pp-fh-extra').innerHTML;
assert.ok(hudExtraHTML.includes('5h 91%') && hudExtraHTML.includes('3h33m') && !hudExtraHTML.includes('(') && !hudExtraHTML.includes(')'), 'Footer HUD must show compact parenthesis-free 5h remaining % and countdown');
assert.ok(hudExtraHTML.includes('7d 70%') && hudExtraHTML.includes('4d14h'), 'Footer HUD must show compact parenthesis-free 7d weekly remaining % and countdown');
assert.ok(hudPillForQuota.title.includes('距刷新 3h33m') && hudPillForQuota.title.includes('距刷新 4d14h'), 'Footer HUD hover tooltip must include live countdowns');

// Verify zero token-count impersonation when official geminiQuota is temporarily absent!
const savedQuota = sandbox.__PrismPetRuntime.getState().geminiQuota;
sandbox.__prismPetSync({ geminiQuota: null });
assert.equal(hudPillForQuota.querySelector('.pp-fh-extra').innerHTML, '', 'When official quota is absent, Footer HUD must NOT impersonate 5h/7d with raw token counts');
sandbox.__prismPetSync({ geminiQuota: savedQuota });

// Check 4: Theme-Harmonized Artisan Perimeter Ring + Footer HUD Hover Spotlight Resonance!
const ringWrap = sandbox.document.getElementById('pp-perimeter-ring-wrap');
assert.ok(ringWrap, 'Perimeter Ring must stay active in classicPlayhead when piano occupies top edge');
assert.equal(ringWrap.querySelector('.pp-pr-stop1').getAttribute('stop-color'), '#1E7E4E', 'Morning Matcha ring must use vibrant emerald-jade palette instead of neon purple');
assert.equal(ringWrap.querySelector('.pp-pr-stop2').getAttribute('stop-color'), '#38B277', 'Morning Matcha ring stop2 must use luminous bamboo-jade');
const comet = ringWrap.querySelector('.pp-pr-comet');
assert.ok(parseFloat(comet.getAttribute('cx')) > 20, 'Comet jewel dot must be positioned analytically along the perimeter');

const hudPill = sandbox.document.getElementById('pp-footer-hud-pill');
hudPill.listeners.get('mouseenter')();
assert.equal(ringWrap.getAttribute('data-spotlight'), '1', 'Hovering Footer HUD must illuminate Perimeter Ring spotlight');
hudPill.listeners.get('mouseleave')();
assert.equal(ringWrap.getAttribute('data-spotlight'), '0', 'Leaving Footer HUD must release Perimeter Ring spotlight');

// Check 4b: Conflict-Free >=80% Context (`stuffed`): NO forced companion/main sleep & NO click lockout!
sandbox.__prismPetSync({
  metrics: {
    cid: '440d7eac-b2f0-43df-95df-a6edf2137545',
    pct: 88,
    usedLabel: '450.6K',
    cacheLabel: '99%',
    lastOutLabel: '512',
    totalOutLabel: '48.2K',
    vitality: 'stuffed',
  }
});
assert.ok(hudPill.querySelector('.pp-fh-txt').innerHTML.includes('pp-fh-compact-chip'), 'At >=80% context, Footer HUD must expose inline 压缩 chip');
// Flush the 850ms classicPlayhead walk step timer so pets settle at rest at 88%
for (const t of pendingTimeouts.filter((x) => x.ms === 850)) t.fn();
assert.equal(actors[0].querySelector('.pp-sprite').getAttribute('src'), 'data:image/png;base64,V1', 'Main pet must settle into upright idle (V1) instead of permanent flat sleep (VSLEEP)');
assert.equal(actors[1].querySelector('.pp-sprite').getAttribute('src'), 'data:image/png;base64,T1', 'Companions must never be put to sleep (TSLEEP) by Main Pet context %');
actors[0].listeners.get('click')({ preventDefault() {}, stopPropagation() {} });
const db = sandbox.document.getElementById('pp-director-bubble');
assert.equal(db.getAttribute('data-open'), '1', 'Clicking Main Pet at >=80% must open affectionate dialogue bubble');
assert.equal(db.getAttribute('data-clickable'), '1', 'Clicking Main Pet at >=80% must keep bubble clickable for /compact');
assert.equal(db.querySelector('.pp-db-line2'), null, 'Single pet click must display clean solo monologue without forced 2nd-pet spam!');

// Check 5: Double-Click any pet -> "Squad Huddle (召集开小会)" physically moves companions together & locks against background sync!
actors[0].listeners.get('dblclick')({ preventDefault() {}, stopPropagation() {} });
const transitingCount = actors.filter((a) => a.getAttribute('data-transiting') === '1').length;
assert.ok(transitingCount >= 3, 'Double-click Squad Huddle must physically trot companions over to the leader');
const huddlePos1 = actors[1].getAttribute('data-xpct');
sandbox.__prismPetSync({
  geminiQuota: {
    fiveHourRemainingPct: 90,
    fiveHourResetLabel: '3小时32分后回满',
    weeklyRemainingPct: 70,
    weeklyResetLabel: '4天14小时后回满'
  }
});
assert.equal(actors[1].getAttribute('data-xpct'), huddlePos1, 'Background quota sync must NOT overwrite active Priority >= 2 choreography positions!');

// Check 5b: Verify `awaiting` -> `idle` (durationMs = 0) NEVER deadlocks `fsmPriority` at 1,
// AND typing across columns MUST NOT spin resting pets left/right!
for (const t of pendingTimeouts.filter((x) => x.ms === 3950)) t.fn(); // finish huddle first
sandbox.__prismPetMood('awaiting', 'AI 有选择题请教你 ✦');
sandbox.__prismPetMood('idle', '');
const flipBeforeFarLeft = actors[0].getAttribute('data-flip');
sandbox.__PrismPetRuntime.dispatchTypingColumn(0.02);
assert.equal(actors[0].getAttribute('data-flip'), flipBeforeFarLeft, 'Typing across columns must NOT spin pets left/right!');
sandbox.__prismPetMood('working', '写完代码啦…');
assert.ok(actors[0].querySelector('.pp-sprite').getAttribute('src') === 'data:image/png;base64,V1' || actors[0].querySelector('.pp-sprite').getAttribute('src') === 'data:image/png;base64,V2', 'Clearing awaiting -> idle must allow subsequent mood transitions');

// Check 5c: Draft-Safe `/compact` insertion NEVER wipes an unsent user prompt draft!
const lexicalDraft = new MockEl('div');
lexicalDraft.setAttribute('data-lexical-editor', 'true');
lexicalDraft.textContent = '我写了一半的重要需求草稿';
composerCard.appendChild(lexicalDraft);
const compactRes = sandbox.__PrismPetRuntime.insertCompactToComposer();
assert.equal(compactRes, 'draft_preserved_copied', 'Must preserve user draft and copy /compact instead of wiping with selectAll');
assert.equal(lexicalDraft.textContent, '我写了一半的重要需求草稿', 'User draft text must remain 100% intact');

// Also verify empty-composer `/compact` invokes Lexical progressive '/' -> 'compact' -> auto-clicks slash menu option!
lexicalDraft.textContent = '';
const mockSlashMenu = new MockEl('div');
mockSlashMenu.setAttribute('data-testid', 'slash-command-menu');
const mockCompactOpt = new MockEl('div');
mockCompactOpt.setAttribute('role', 'option');
mockCompactOpt.textContent = '/compact Summarize conversation context';
let slashOptionClicked = false;
mockCompactOpt.click = () => { slashOptionClicked = true; lexicalDraft.textContent = ''; };
mockSlashMenu.appendChild(mockCompactOpt);
body.appendChild(mockSlashMenu);

let resolvedCompactStatus = '';
const triggerRes = sandbox.__PrismPetRuntime.insertCompactToComposer((st) => { resolvedCompactStatus = st; });
assert.equal(triggerRes, 'triggered', 'Empty composer must initiate progressive Lexical slash trigger');
for (const ms of [16, 24, 40, 36]) {
  for (const t of pendingTimeouts.filter((x) => x.ms === ms)) t.fn();
}
assert.equal(slashOptionClicked, true, 'Must automatically locate and click the /compact option in the host slash menu');
assert.equal(resolvedCompactStatus, 'executed', 'When slash option executes and clears composer, must report executed');
mockSlashMenu.remove();

// Check 6: Zen Focus / Screen-Mirroring Auto-Mute (`isZenMuted: true`) pauses Piano & shows 🔇 badge!
sandbox.__prismPetSync({ isZenMuted: true, focusMute: true, squadFormation: 'topPlayground' });
assert.equal(sandbox.document.getElementById('pp-music-visualizer-wrap'), null, 'Zen Mute must cleanly sleep Piano visualizer');
assert.equal(hudPill.getAttribute('data-muted'), '1', 'Footer HUD must display 🔇 indicator during Zen Mute');
assert.equal(actors[0].style.top, '4px', 'When Piano sleeps in Zen Mute, pets gently step back onto composer rim (4px)');

// Check 7: 3-Tab Settings Control Center (`pets` | `style` | `stats`)!
actors[0].listeners.get('contextmenu')({ preventDefault() {}, stopPropagation() {} });
const pop = sandbox.document.getElementById('pp-settings-popover');
assert.ok(pop.innerHTML.includes('灵宠与剧场') && pop.innerHTML.includes('主题与律动') && pop.innerHTML.includes('手账与饰品'), 'Must render all 3 clean tabs');
const styleTabBtn = new MockEl('button');
styleTabBtn.setAttribute('data-tab', 'style');
styleTabBtn.closest = (s) => (s === 'button' ? styleTabBtn : null);
pop.listeners.get('click')({ target: styleTabBtn, preventDefault() {}, stopPropagation() {} });
assert.ok(pop.innerHTML.includes('真实灰影三角琴') && pop.innerHTML.includes('全局五级色阶深度融合'), 'Tab 2 must render realistic gray-shadow piano & unified 5-tier cohesion controls');
assert.ok(pop.innerHTML.includes('CNC 机械键帽') && pop.innerHTML.includes('暗曜黑 CNC') && pop.innerHTML.includes('复古银白 PBT'), 'Tab 2 must render Dark CNC & Light PBT mechanical keycap icon controls');
const lightIconBtn = new MockEl('button');
lightIconBtn.setAttribute('data-patch-key', 'iconStyle');
lightIconBtn.setAttribute('data-patch-val', 'light');
pop.listeners.get('click')({ target: lightIconBtn, preventDefault() {}, stopPropagation() {} });
assert.equal(sandbox.__PrismPetRuntime.getState().iconStyle, 'light', 'Clicking Light PBT keycap button must optimistically update iconStyle');
const iconChipBtn = new MockEl('button');
iconChipBtn.setAttribute('data-patch-key', 'iconSpecies');
iconChipBtn.setAttribute('data-patch-val', 'goat');
pop.listeners.get('click')({ target: iconChipBtn, preventDefault() {}, stopPropagation() {} });
assert.equal(sandbox.__PrismPetRuntime.getState().iconSpecies, 'goat', 'Clicking any of the 20 pet chips in keycap selector must immediately update iconSpecies without <select> focus deadlocks');
assert.equal(sandbox.__PRISMPET_RUNTIME_VER, '7.11.0', 'Runtime must expose version 7.11.0 for automatic CDP hot-reload detection');

const statsTabBtn = new MockEl('button');
statsTabBtn.setAttribute('data-tab', 'stats');
statsTabBtn.closest = (s) => (s === 'button' ? statsTabBtn : null);
pop.listeners.get('click')({ target: statsTabBtn, preventDefault() {}, stopPropagation() {} });
assert.ok(pop.innerHTML.includes('里程碑装扮') && pop.innerHTML.includes('Gemini 5h 余量') && pop.innerHTML.includes('90%'), 'Tab 3 must render layered milestone props & official Gemini 5h/weekly quota cards');

// Check 8: Power-Frugal Optimizations Regression Assertions!
// 8a) Single-channel IPC: when CDP binding is active, `console.debug` fallback is NEVER spammed (0 duplicate WebSocket frames)!
assert.ok(namedBridgeEvents.length > 0, 'Primary named CDP binding must receive IPC events');
assert.equal(debugFallbackCalls, 0, 'Active CDP binding must emit 0 redundant console.debug fallback packets');

// 8b) Self-excitation filter: mutations inside `#pp-*` containers must return hasHostMutation === false!
assert.equal(sandbox.__PrismPetRuntime.isPrismInternalNode(actors[0]), true, 'Pet actor inside #pp-playhead-stage must be flagged as internal');
assert.equal(sandbox.__PrismPetRuntime.hasHostMutation([{ target: actors[0] }]), false, 'Self-mutations inside #pp-* must be ignored by MutationObservers');
assert.equal(sandbox.__PrismPetRuntime.hasHostMutation([{ target: composerCard }]), true, 'Real host DOM mutations must still pass through');

// 8c) Stats-only keystroke tracking stays alive even when dialogInteraction, approvalAlert, and musicVisualizer are ALL off!
sandbox.__PrismPetRuntime.closeSettingsPopover();
sandbox.__prismPetSync({ dialogInteraction: false, approvalAlert: false, musicVisualizer: 'off', statsEnabled: true });
assert.equal((docListeners.get('keydown') || new Set()).size, 2, 'Keystroke counter listener + global shortcut must stay mounted when statsEnabled is true');
sandbox.__prismPetSync({ dialogInteraction: false, approvalAlert: true, musicVisualizer: 'off', statsEnabled: false });
assert.equal((docListeners.get('keydown') || new Set()).size, 1, 'When only approvalAlert is on, capture keyListener detaches leaving only global shortcut');

// 8d) Mid-drag hot-dispose cleanly detaches window mousemove/mouseup capture listeners!
sandbox.__prismPetSync({ petVisible: true, carrierMode: 'relay', dialogInteraction: true, statsEnabled: true });
const liveStage = sandbox.document.getElementById('pp-playhead-stage');
const liveActor0 = liveStage.querySelectorAll('.pp-actor')[0];
liveActor0.listeners.get('mousedown')({ button: 0, ctrlKey: false, clientX: 220, clientY: 600, stopPropagation() {} });
assert.equal((winListeners.get('mousemove') || new Set()).size, 1, 'Drag start attaches window mousemove');
sandbox.__prismPetSync({ petVisible: false });
assert.equal((winListeners.get('mousemove') || new Set()).size, 0, 'Disposing playheadPet mid-drag must clean up window mousemove listener');
assert.equal((winListeners.get('mouseup') || new Set()).size, 0, 'Disposing playheadPet mid-drag must clean up window mouseup listener');

// Check 9: Round-2 Elucid Deep Review & Acoustic Grand Piano Fixes!
// 9a) Adding a companion (`goat`) optimistically before its DataURI arrives must NEVER show a broken <img>,
//     must snap its initial coordinates (`data-snap="1"` -> zero diagonal fly-in), and MUST immediately render
//     when the follow-up `squadSprites.goat` payload arrives (zero `lastStageRenderSig` stale skip)!
sandbox.__prismPetSync({
  petVisible: true,
  isZenMuted: false,
  focusMute: false,
  musicVisualizer: 'piano',
  squadFormation: 'classicPlayhead',
  sendShortcut: 'modEnter',
  companions: ['tiger', 'nyx', 'redpanda', 'dragon', 'goat'],
  squadSprites: {
    voltchu: { idle: 'data:image/png;base64,V1', walk: 'data:image/png;base64,V2', sleep: 'data:image/png;base64,VSLEEP' },
    tiger: { idle: 'data:image/png;base64,T1', walk: 'data:image/png;base64,T2', sleep: 'data:image/png;base64,TSLEEP' },
    nyx: { idle: 'data:image/png;base64,N1', walk: 'data:image/png;base64,N2' },
    redpanda: { idle: 'data:image/png;base64,R1', walk: 'data:image/png;base64,R2' },
    dragon: { idle: 'data:image/png;base64,D1', walk: 'data:image/png;base64,D2' },
    // `goat` intentionally absent during optimistic UI patch!
  }
});
const r2Stage = sandbox.document.getElementById('pp-playhead-stage');
const goatActor = r2Stage.querySelector('.pp-actor[data-sp="goat"]');
assert.ok(goatActor, 'Optimistically added goat companion actor must exist in pool');
assert.equal(goatActor.getAttribute('data-pending-sprite'), '1', 'Goat actor without sprite DataURI yet must stay cleanly hidden (data-pending-sprite="1")');
assert.equal(goatActor.querySelector('.pp-sprite').getAttribute('src'), null, 'Pending goat actor must NOT set an empty/broken src attribute');
assert.equal(goatActor.getAttribute('data-snap'), '1', 'Newly added companion must snap directly into formation (0 diagonal fly-in)');

// Deliver `squadSprites.goat` asynchronously without changing any other config/metric fields:
sandbox.__prismPetSync({
  squadSprites: {
    voltchu: { idle: 'data:image/png;base64,V1', walk: 'data:image/png;base64,V2', sleep: 'data:image/png;base64,VSLEEP' },
    tiger: { idle: 'data:image/png;base64,T1', walk: 'data:image/png;base64,T2', sleep: 'data:image/png;base64,TSLEEP' },
    nyx: { idle: 'data:image/png;base64,N1', walk: 'data:image/png;base64,N2' },
    redpanda: { idle: 'data:image/png;base64,R1', walk: 'data:image/png;base64,R2' },
    dragon: { idle: 'data:image/png;base64,D1', walk: 'data:image/png;base64,D2' },
    goat: { idle: 'data:image/png;base64,G1', walk: 'data:image/png;base64,G2' },
  }
});
assert.equal(goatActor.getAttribute('data-pending-sprite'), '0', 'Async sprite arrival must immediately unhide goat actor without waiting 3.2s');
assert.equal(goatActor.querySelector('.pp-sprite').getAttribute('src'), 'data:image/png;base64,G1', 'Async sprite arrival must immediately hydrate goat DataURI');

// 9b) Host `sendShortcut: 'modEnter'` alignment: plain `Enter` (newline) taps ONLY single right key (`0.95`),
//     NEVER sweeps full-keyboard `kind: 'send'`; verified `Cmd+Enter` (draft clears) triggers `kind: 'send'` arpeggio!
const dispatchedPulses = [];
const origDispatchPulse = sandbox.__PrismPetRuntime.dispatchVisualizerPulse;
sandbox.__PrismPetRuntime.dispatchVisualizerPulse = (p) => {
  dispatchedPulses.push(p);
  return origDispatchPulse(p);
};

lexicalDraft.textContent = '测试回车换行不乱扫全琴键';
mockNowMs += 50;
for (const fn of (docListeners.get('keydown') || [])) {
  fn({
    target: lexicalDraft,
    code: 'Enter',
    key: 'Enter',
    metaKey: false,
    ctrlKey: false,
    shiftKey: false,
    altKey: false,
    isComposing: false,
    keyCode: 13
  });
}
for (const t of pendingTimeouts.filter((x) => x.ms === 24)) t.fn();
assert.equal(dispatchedPulses.some((p) => p.kind === 'send'), false, 'Plain Enter under sendShortcut=modEnter must NEVER trigger full-keyboard send sweep!');
assert.equal(dispatchedPulses.some((p) => p.kind === 'key' && Math.abs(p.xRatio - 0.95) < 0.01 && !p.special), true, 'Plain Enter must strike only its single right-hand physical key (0.95)');

// Also verify Cmd+C shortcut does NOT strike random C key on piano!
const countBeforeCopy = dispatchedPulses.length;
mockNowMs += 50;
for (const fn of (docListeners.get('keydown') || [])) {
  fn({ target: lexicalDraft, code: 'KeyC', key: 'c', metaKey: true, ctrlKey: false, shiftKey: false, altKey: false });
}
assert.equal(dispatchedPulses.length, countBeforeCopy, 'Cmd+C system shortcut must NOT press piano keys');

// Verify GarageBand-style Musical Typing: W E / T Y U / O P press Ebony Black Keys (`isBlack: true`) with exact chromatic MIDI,
// while Home Row A S D F press Ivory White Keys (`isBlack: false`) and Shift+A sharpens C4(60) -> C#4(61)!
const blackTypingExpected = [
  ['KeyW', 61], ['KeyE', 63], ['KeyT', 66], ['KeyY', 68], ['KeyU', 70], ['KeyO', 73], ['KeyP', 75]
];
for (const [code, expectedMidi] of blackTypingExpected) {
  mockNowMs += 30;
  const beforeLen = dispatchedPulses.length;
  for (const fn of (docListeners.get('keydown') || [])) {
    fn({ target: lexicalDraft, code, key: code.slice(3).toLowerCase(), metaKey: false, ctrlKey: false, shiftKey: false, altKey: false });
  }
  const hitPulse = dispatchedPulses[beforeLen];
  assert.ok(hitPulse && hitPulse.kind === 'key' && hitPulse.isBlack === true && hitPulse.midi === expectedMidi,
    `${code} must depress an Ebony Black Key with exact MIDI ${expectedMidi} (got ${JSON.stringify(hitPulse)})`);
}
const whiteTypingExpected = [['KeyA', 60], ['KeyS', 62], ['KeyD', 64], ['KeyF', 65]];
for (const [code, expectedMidi] of whiteTypingExpected) {
  mockNowMs += 30;
  const beforeLen = dispatchedPulses.length;
  for (const fn of (docListeners.get('keydown') || [])) {
    fn({ target: lexicalDraft, code, key: code.slice(3).toLowerCase(), metaKey: false, ctrlKey: false, shiftKey: false, altKey: false });
  }
  const hitPulse = dispatchedPulses[beforeLen];
  assert.ok(hitPulse && hitPulse.kind === 'key' && hitPulse.isBlack === false && hitPulse.midi === expectedMidi,
    `${code} must depress an Ivory White Key with exact MIDI ${expectedMidi} (got ${JSON.stringify(hitPulse)})`);
}
mockNowMs += 30;
const beforeShiftA = dispatchedPulses.length;
for (const fn of (docListeners.get('keydown') || [])) {
  fn({ target: lexicalDraft, code: 'KeyA', key: 'A', metaKey: false, ctrlKey: false, shiftKey: true, altKey: false });
}
assert.ok(dispatchedPulses[beforeShiftA].isBlack === true && dispatchedPulses[beforeShiftA].midi === 61, 'Shift+KeyA must sharpen C4(60) to Ebony Black Key C#4(61)');

// Now simulate `Cmd+Enter` (`metaKey: true`) where host submits and clears the composer draft:
mockNowMs += 50;
const timeoutLenBeforeSend = pendingTimeouts.length;
for (const fn of (docListeners.get('keydown') || [])) {
  fn({
    target: lexicalDraft,
    code: 'Enter',
    key: 'Enter',
    metaKey: true,
    ctrlKey: false,
    shiftKey: false,
    altKey: false,
    isComposing: false,
    keyCode: 13
  });
}
lexicalDraft.textContent = ''; // Host clears draft upon real submission
for (const t of pendingTimeouts.slice(timeoutLenBeforeSend).filter((x) => x.ms === 24)) t.fn();
assert.equal(dispatchedPulses.some((p) => p.kind === 'send'), true, 'Verified Cmd+Enter submission (draft cleared) MUST trigger celebratory upward arpeggio!');

// 9c) Fast `<30ms` rollover typing physics NEVER freezes key/hammer recovery & converges back to 0fps rest!
mockNowMs = 2000;
origDispatchPulse({ kind: 'key', xRatio: 0.25, isBlack: false, intensity: 0.95 });
mockNowMs = 2012;
origDispatchPulse({ kind: 'key', xRatio: 0.48, isBlack: true, intensity: 0.95 });
mockNowMs = 2024;
origDispatchPulse({ kind: 'petPaw', xRatio: 0.72, intensity: 0.34 });
assert.ok(typeof lastRafFn === 'function', 'Active piano keys & petPaw must schedule rAF physics tick');
for (let step = 0; step < 95 && lastRafFn; step++) {
  mockNowMs += 16;
  const fn = lastRafFn;
  lastRafFn = null;
  fn(mockNowMs);
}
assert.equal(lastRafFn, null, 'Piano keys, hammers & petPaw feather-touch must decay smoothly back to strict 0fps idle (0 dangling rAF)!');
sandbox.__PrismPetRuntime.dispatchVisualizerPulse = origDispatchPulse;

// 9d) Takeover / Question Panel Pop-up Auto-Perch:
// When `[data-testid="interaction-takeover-card"]` pops up above `.surface-composer-card`,
// Pets + Grand Piano + Perimeter Ring must automatically hop onto the TOP rim of the takeover panel (100% opaque, 0 ghost smudges),
// expand scroll bottom clearance, and hop back onto `.surface-composer-card` as soon as the panel closes!
sandbox.__prismPetSync({ isZenMuted: false, focusMute: false, musicVisualizer: 'piano', showPerimeterRing: true });
const takeoverPanel = new MockEl('div');
takeoverPanel.setAttribute('data-testid', 'interaction-takeover-card');
takeoverPanel.offsetTop = 12;
takeoverPanel.offsetLeft = 0;
takeoverPanel.offsetWidth = 640;
takeoverPanel.offsetHeight = 180;
takeoverPanel.getBoundingClientRect = () => ({ left: 100, right: 740, top: 412, bottom: 592, width: 640, height: 180 });
composerCard.offsetTop = 200;
composerWrap.insertBefore(takeoverPanel, composerCard);

assert.equal(sandbox.__PrismPetRuntime.findComposerCard(), takeoverPanel, 'findComposerCard must target the topmost active takeover/question panel');
assert.equal(sandbox.__PrismPetRuntime.findRawComposerCard(), composerCard, 'findRawComposerCard must continue returning .surface-composer-card for Lexical/HUD');
sandbox.__prismPetSync({ metrics: { cid: '440d7eac-b2f0-43df-95df-a6edf2137545', pct: 42 } });

const liveStageOnTakeover = sandbox.document.getElementById('pp-playhead-stage');
const livePianoOnTakeover = sandbox.document.getElementById('pp-music-visualizer-wrap');
const liveRingOnTakeover = sandbox.document.getElementById('pp-perimeter-ring-wrap');
assert.equal(liveStageOnTakeover.style.top, '12px', 'Pet stage must jump onto the TOP edge of interaction-takeover-card');
assert.equal(liveStageOnTakeover.style.opacity || '', '', 'Pets on top of takeover panel must remain 100% crisp opaque (zero 0.14 ghosting)');
assert.equal(livePianoOnTakeover.style.top, '12px', 'Grand Piano must jump onto the TOP edge of interaction-takeover-card');
assert.equal(liveRingOnTakeover.style.top, '10px', 'Perimeter Ring (pad=2) must frame interaction-takeover-card cleanly');
assert.equal(liveRingOnTakeover.style.height, '184px', 'Perimeter Ring height must expand to frame the 180px takeover panel');
assert.ok(parseInt(scrollViewport.style.paddingBottom, 10) >= 340, `Scroll clearance must expand above the taller takeover panel + pets (got ${scrollViewport.style.paddingBottom})`);

// Close takeover panel -> Pets, Piano & Ring immediately hop back onto `.surface-composer-card`!
takeoverPanel.remove();
composerCard.offsetTop = 0;
sandbox.__prismPetSync({ metrics: { cid: '440d7eac-b2f0-43df-95df-a6edf2137545', pct: 42 } });
assert.equal(sandbox.__PrismPetRuntime.findComposerCard(), composerCard, 'Closing takeover panel must return stage anchor to .surface-composer-card');
assert.equal(liveStageOnTakeover.style.top, '0px', 'Pet stage must hop back onto .surface-composer-card');
assert.equal(livePianoOnTakeover.style.top, '0px', 'Grand Piano must hop back onto .surface-composer-card');
assert.equal(liveRingOnTakeover.style.height, '100px', 'Perimeter Ring height must return to 96px + 4px composer geometry');

// 9e) Dual-Engine Audio: Native macOS CoreAudio Sampled Grand Piano (`grand`) + WebAudio Healing Music-Box (`felt`):
// Default OFF -> 0 AudioContext instances created during all prior typing & send tests!
assert.equal(createdAudioContexts.length, 0, 'With default pianoSoundMode=off, 0 AudioContext instances may be created!');

// Open Settings Tab 2 and select `🎹 原声真三角琴` (`pianoSoundMode: 'grand'`) -> routes real Concert MIDI chord to macOS AVAudioUnitSampler (0 synthetic browser oscillators)!
actors[0].listeners.get('contextmenu')({ preventDefault() {}, stopPropagation() {} });
const popForPiano = sandbox.document.getElementById('pp-settings-popover');
const styleTabForPiano = new MockEl('button');
styleTabForPiano.setAttribute('data-tab', 'style');
styleTabForPiano.closest = (s) => (s === 'button' ? styleTabForPiano : null);
popForPiano.listeners.get('click')({ target: styleTabForPiano, preventDefault() {}, stopPropagation() {} });
assert.ok(popForPiano.innerHTML.includes('原声真三角琴') && popForPiano.innerHTML.includes('治愈暖毡八音盒') && popForPiano.innerHTML.includes('菜单栏精雕胶囊 %'), 'Tab 2 must expose dual-timbre Acoustic Grand Piano / Music-Box selector & integrated capsule % switch');

const grandModeBtn = new MockEl('button');
grandModeBtn.setAttribute('data-patch-key', 'pianoSoundMode');
grandModeBtn.setAttribute('data-patch-val', 'grand');
grandModeBtn.closest = (s) => (s === 'button' ? grandModeBtn : null);
const bridgeBeforePiano = namedBridgeEvents.length;
popForPiano.listeners.get('click')({ target: grandModeBtn, preventDefault() {}, stopPropagation() {} });
const grandClickEvents = namedBridgeEvents.slice(bridgeBeforePiano);
assert.equal(grandClickEvents.some((e) => e.type === 'updateConfig' && e.patch && e.patch.pianoSoundMode === 'grand'), true, 'Selecting grand piano timbre must send updateConfig patch { pianoSoundMode: "grand" }');
const previewNoteEvt = grandClickEvents.find((e) => e.type === 'pianoNotes');
assert.ok(previewNoteEvt && Array.isArray(previewNoteEvt.notes) && previewNoteEvt.notes.length === 4 && previewNoteEvt.notes[0][0] === 60,
  'Selecting grand piano timbre must emit 4-note Cmaj9 previewChord via native macOS AVAudioUnitSampler IPC!');
assert.equal(createdAudioContexts.length, 0, 'Native Grand Piano mode must allocate 0 browser WebAudio oscillators/contexts!');

// Typing Ebony Black Key `KeyW` (C#4, MIDI 61) in `grand` mode dispatches exact MIDI 61 to macOS NativePianoSampler!
const bridgeBeforeBlackNote = namedBridgeEvents.length;
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.43, isBlack: true, midi: 61, intensity: 0.95 });
const blackNoteEvt = namedBridgeEvents.slice(bridgeBeforeBlackNote).find((e) => e.type === 'pianoNotes');
assert.ok(blackNoteEvt && blackNoteEvt.notes[0][0] === 61, 'Black key KeyW in grand mode must trigger real sampled C#4 (MIDI 61) on macOS NativePianoSampler');
assert.equal(createdAudioContexts.length, 0, 'Typing in grand mode must continue allocating 0 browser AudioContexts');

// Also verify switching to `🎐 治愈暖毡八音盒` (`felt`) works even with visual `musicVisualizer: 'off'` (0 Canvas DOM)!
sandbox.__prismPetSync({ musicVisualizer: 'off', pianoSoundMode: 'felt', pianoSound: true });
assert.equal(sandbox.document.getElementById('pp-music-visualizer-wrap'), null, 'Audio-only pianoSoundMode with musicVisualizer=off must mount 0 Canvas DOM');
const freqsBeforeKey = synthesizedOscFreqs.length;
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.45, isBlack: false, midi: 64, intensity: 0.9 });
assert.equal(createdAudioContexts.length, 1, 'Switching to felt music-box mode must lazily spin up 1 WebAudio context');
assert.equal(synthesizedOscFreqs.length, freqsBeforeKey + 2, 'Typing key in felt mode must synthesize fundamental + harmonic oscillators');

// Verify 3000ms automatic hardware audio sleep (`audioCtx.suspend()`) when user stops typing!
const feltCtx = createdAudioContexts[0];
assert.equal(feltCtx.state, 'running', 'AudioContext must be running immediately during typing');
const idleSleepTimers = pendingTimeouts.filter((x) => x.ms === 3000);
assert.ok(idleSleepTimers.length > 0, 'Must schedule 3000ms auto-suspend timer after last note');
idleSleepTimers[idleSleepTimers.length - 1].fn();
assert.equal(feltCtx.state, 'suspended', 'After 3s idle, AudioContext must automatically suspend to 0% CPU!');

// Next keystroke in `felt` wakes suspended AudioContext, switching back to `grand` suspends browser AudioContext, and Zen Mute closes & frees it!
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.60, isBlack: true, midi: 66, intensity: 0.85 });
assert.equal(feltCtx.state, 'running', 'Typing again in felt mode must automatically resume suspended AudioContext');
sandbox.__prismPetSync({ pianoSoundMode: 'grand', pianoSound: true });
assert.equal(feltCtx.state, 'suspended', 'Switching from felt back to native grand mode must immediately suspend browser AudioContext!');
sandbox.__prismPetSync({ isZenMuted: true, focusMute: true });
const bridgeDuringMute = namedBridgeEvents.length;
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.50, isBlack: false, midi: 60, intensity: 0.95 });
assert.equal(namedBridgeEvents.slice(bridgeDuringMute).some((e) => e.type === 'pianoNotes'), false, 'Zen Mute must emit 0 pianoNotes');
sandbox.__prismPetSync({ isZenMuted: false, focusMute: false, musicVisualizer: 'piano', pianoSoundMode: 'felt', pianoSound: true });
sandbox.__PrismPetRuntime.dispatchVisualizerPulse({ kind: 'key', xRatio: 0.50, isBlack: false, midi: 60, intensity: 0.85 });
const secondFeltCtx = createdAudioContexts[createdAudioContexts.length - 1];
assert.equal(secondFeltCtx.state, 'running', 'Unmuting in felt mode and typing must resume WebAudio cleanly');

// 9f) One-Time Pet Update Speech Bubble (`[PP_UPDATE:v7.8.0]`) & Settings Header Update Pill:
sandbox.__prismPetSync({ showBubbles: false, availableUpdateVersion: 'v7.8.0' });
sandbox.__prismPetMood('happy', '[PP_UPDATE:v7.8.0]小明，皮卡丘发现新版本 v7.8.0 啦！点气泡一键更新 ✦');
const updBubble = sandbox.document.getElementById('pp-director-bubble');
assert.equal(updBubble.getAttribute('data-open'), '1', 'Important 1-time update bubble must display even when routine chatter showBubbles=false');
assert.equal(updBubble.getAttribute('data-clickable'), '1', 'Pet update bubble must be clickable');
assert.equal(updBubble.getAttribute('data-action'), 'update', 'Pet update bubble must carry data-action="update"');
assert.ok(!updBubble.innerHTML.includes('[PP_UPDATE:') && updBubble.innerHTML.includes('发现新版本 v7.8.0'), 'Pet update bubble must strip [PP_UPDATE:...] tag cleanly');

const bridgeBeforeBubbleClick = namedBridgeEvents.length;
updBubble.listeners.get('click')({ stopPropagation() {} });
assert.equal(namedBridgeEvents.slice(bridgeBeforeBubbleClick).some((e) => e.type === 'checkForUpdates'), true, 'Clicking the pet update bubble must immediately trigger native checkForUpdates!');

if (!sandbox.document.getElementById('pp-settings-popover')) {
  actors[0].listeners.get('contextmenu')({ preventDefault() {}, stopPropagation() {} });
}
const popWithUpd = sandbox.document.getElementById('pp-settings-popover');
assert.ok(popWithUpd.innerHTML.includes('✦ v7.8.0'), 'Settings Popover header must quietly display ✦ v7.8.0 update pill in case the user missed the 1-time bubble');
const updPillBtn = new MockEl('button');
updPillBtn.setAttribute('data-act', 'checkUpdate');
updPillBtn.closest = (s) => (s === 'button' ? updPillBtn : null);
const bridgeBeforePillClick = namedBridgeEvents.length;
popWithUpd.listeners.get('click')({ target: updPillBtn, preventDefault() {}, stopPropagation() {} });
assert.equal(namedBridgeEvents.slice(bridgeBeforePillClick).some((e) => e.type === 'checkForUpdates'), true, 'Clicking ✦ v7.8.0 pill in Settings Popover must trigger native checkForUpdates');

// 9g) Upright Headwear/Particles on Left-Facing Pets (`data-flip="1"`), Per-Species Head Anchor & Zero Typing-Spinning:
const petStyleEl = sandbox.document.getElementById('pp-playhead-style');
assert.ok(petStyleEl && petStyleEl.textContent.includes('.pp-can-svg{') && petStyleEl.textContent.includes('.pp-crown[data-acc-hidden="1"]{opacity:0;}'),
  'Dual-theme milestone props must include watering-can pour animation and smooth crown fade during sleep/dragged!');
assert.ok(petStyleEl && petStyleEl.textContent.includes('[data-flip="1"] .pp-fx-layer{transform:scaleX(-1);}'),
  'Left-facing pet must counter-flip .pp-fx-layer so floating ♪ / ♫ / ! glyphs stay upright!');

const flipBeforeTyping = actors.map((el) => el.getAttribute('data-flip'));
sandbox.__PrismPetRuntime.dispatchTypingColumn(0.14);
sandbox.__PrismPetRuntime.dispatchTypingColumn(0.88);
sandbox.__PrismPetRuntime.dispatchTypingColumn(0.22);
const flipAfterTyping = actors.map((el) => el.getAttribute('data-flip'));
assert.deepEqual(flipAfterTyping, flipBeforeTyping, 'Typing across piano key columns MUST NOT spin pets left/right!');

// 9h) `aroundBox` side pets MUST stay completely outside the composer border (never overlapping input text!)
sandbox.__prismPetSync({ squadFormation: 'aroundBox', musicVisualizer: 'piano' });
const sideActors = sandbox.document.querySelectorAll('#pp-playhead-stage .pp-actor[data-edge="left"], #pp-playhead-stage .pp-actor[data-edge="right"]');
assert.ok(sideActors.length <= 2, 'Compact 96px tall composer must cap side pets to at most 1 per side (2 total) to prevent vertical stacking!');
for (const sa of sideActors) {
  const edge = sa.getAttribute('data-edge');
  const leftVal = parseFloat(sa.style.left);
  if (edge === 'left') assert.ok(leftVal < 0, `Left side pet must sit strictly OUTSIDE composer left edge (got ${sa.style.left})`);
  if (edge === 'right') assert.ok(leftVal > 100, `Right side pet must sit strictly OUTSIDE composer right edge (got ${sa.style.left})`);
}

// 9i) React DOM rebuild regression: destroying #pp-footer-hud-pill without dispose() and re-syncing
//     MUST immediately repopulate `ctx` & quota text (never leaving a blank `[ring]   [v]` pill!),
//     and clearing `metrics: null` on a new conversation MUST reset `ctx` back to `0%`.
const oldPill = sandbox.document.getElementById('pp-footer-hud-pill');
assert.ok(oldPill, 'Footer HUD pill must exist before simulated React unmount');
oldPill.remove();
assert.equal(sandbox.document.getElementById('pp-footer-hud-pill'), null, 'Simulated React unmount must remove pill');
sandbox.__prismPetSync({ showFooterHUD: true });
const rebuiltPill = sandbox.document.getElementById('pp-footer-hud-pill');
assert.ok(rebuiltPill, 'Footer HUD pill must remount after React unmount');
assert.ok(rebuiltPill.querySelector('.pp-fh-txt').innerHTML.includes('ctx '), 'Rebuilt pill MUST immediately repopulate ctx text instead of hitting stale lastTxtHTML cache!');
assert.ok(rebuiltPill.querySelector('.pp-fh-extra').innerHTML.includes('5h '), 'Rebuilt pill MUST immediately repopulate 5h quota text instead of hitting stale lastExtraHTML cache!');
sandbox.__prismPetSync({ activeCascadeId: '', metrics: null });
assert.ok(rebuiltPill.querySelector('.pp-fh-txt').innerHTML.includes('0%'), 'New conversation (metrics: null) MUST reset ctx text back to 0%!');

// 9j) Fail-closed scoped cascade isolation: sidebar/hidden old `[data-cascade-id]` and out-of-order
//     stale metrics MUST NEVER leak onto a brand-new conversation or another active conversation!
const sidebarAside = new MockEl('aside');
const sidebarRow = new MockEl('div');
sidebarRow.setAttribute('data-cascade-id', 'old-sidebar-90');
sidebarAside.appendChild(sidebarRow);
body.appendChild(sidebarAside);
const hiddenOldView = new MockEl('div');
hiddenOldView.setAttribute('data-testid', 'conversation-view');
hiddenOldView.setAttribute('data-cascade-id', 'hidden-tab-90');
hiddenOldView._computedStyle = { display: 'none' };
body.appendChild(hiddenOldView);
// Switch current view to a brand-new conversation (no data-cascade-id on convView)
const savedCid = convView.getAttribute('data-cascade-id');
convView.removeAttribute('data-cascade-id');
sandbox.__prismPetSync({ metrics: { cid: 'old-sidebar-90', pct: 90, usedLabel: '460K', cacheLabel: '80%' } });
assert.ok(sandbox.document.getElementById('pp-footer-hud-pill').querySelector('.pp-fh-txt').innerHTML.includes('0%'),
  'New conversation MUST stay at 0% even when sidebar & hidden DOM nodes hold old data-cascade-id and stale 90% metrics arrive!');
// Switch to active conversation `new-conv-123` and verify out-of-order `old-sidebar-90` is dropped while matching `42%` renders
convView.setAttribute('data-cascade-id', 'new-conv-123');
sandbox.__prismPetSync({ metrics: { cid: 'old-sidebar-90', pct: 90, usedLabel: '460K', cacheLabel: '80%' } });
assert.ok(sandbox.document.getElementById('pp-footer-hud-pill').querySelector('.pp-fh-txt').innerHTML.includes('0%'),
  'Out-of-order metrics from a different cascade MUST be dropped before rendering!');
sandbox.__prismPetSync({ metrics: { cid: 'new-conv-123', pct: 42, usedLabel: '215K', cacheLabel: '65%' } });
assert.ok(sandbox.document.getElementById('pp-footer-hud-pill').querySelector('.pp-fh-txt').innerHTML.includes('42%'),
  'Matching cascade metrics MUST render accurately!');
convView.setAttribute('data-cascade-id', savedCid);
sidebarAside.remove();
hiddenOldView.remove();

// 9k) Non-Antigravity host isolation (TRAE / DSH): skip Antigravity static theme & footer HUD, keep pet stage mounted!
sandbox.__prismPetSync({ hostKind: 'trae', resolvedTheme: 'warm-paper', showFooterHUD: true, petVisible: true, carrierMode: 'relay' });
assert.equal(sandbox.document.getElementById('prism-pet-static-theme'), null, 'TRAE host MUST skip Antigravity static theme injection');
assert.equal(sandbox.document.getElementById('pp-footer-hud-pill'), null, 'TRAE host MUST skip Antigravity footer HUD pill');
assert.ok(sandbox.document.getElementById('pp-playhead-stage'), 'TRAE host MUST keep in-dialog pet stage mounted');
sandbox.__prismPetSync({ hostKind: 'antigravity', resolvedTheme: 'warm-paper', showFooterHUD: true });
assert.ok(sandbox.document.getElementById('pp-footer-hud-pill'), 'Switching back to Antigravity MUST restore footer HUD pill');

// 9l) Settings popover positioning: stays above pet/piano clearance, freezes pet ratioX against walking/detach,
//     scales cleanly on window resize, clamps on narrow windows, and cleans up resize listener on close!
const origCardRectFn = composerCard.getBoundingClientRect;
const origDocGetProp = docEl.style.getPropertyValue;
docEl.style.getPropertyValue = (k) => (k === '--pp-stage-clearance' ? '80px' : (origDocGetProp ? origDocGetProp.call(docEl.style, k) : ''));
composerCard.getBoundingClientRect = () => ({ left: 200, right: 1000, top: 650, bottom: 760, width: 800, height: 110 });
const movingPet = new MockEl('div');
movingPet.isConnected = true;
movingPet.getBoundingClientRect = () => ({ left: 580, right: 620, top: 580, bottom: 630, width: 40, height: 50 }); // center 600 => ratio 0.5
sandbox.__PrismPetRuntime.toggleSettingsPopover(movingPet);
const popPos = sandbox.document.getElementById('pp-settings-popover');
assert.ok(popPos, 'Settings popover must open');
const initialLeft = parseFloat(popPos.style.left);
const initialBottom = parseFloat(popPos.style.bottom);
assert.equal(initialLeft, 396, 'Popover centered at ratio 0.5 of [200..1000] (600 - 408/2) must be 396px');
assert.equal(initialBottom, 244, 'Popover bottom must sit above card top (650) - clearance (80) - gap (14) => 800 - 556 = 244px');
// Pet walks to the far left AND gets detached (0,0 rect) -> popover MUST NOT drift or jump to 12px!
movingPet.getBoundingClientRect = () => ({ left: 0, right: 0, top: 0, bottom: 0, width: 0, height: 0 });
movingPet.isConnected = false;
sandbox.__prismPetSync({ showBubbles: false });
assert.equal(parseFloat(popPos.style.left), initialLeft, 'Popover MUST NOT drift when clicked pet walks away or detaches!');
// Window narrows & card shrinks/shifts -> popover scales proportionally and clamps inside narrow viewport!
const origWinW = sandbox.window.innerWidth;
sandbox.window.innerWidth = 360;
composerCard.getBoundingClientRect = () => ({ left: 10, right: 350, top: 650, bottom: 760, width: 340, height: 110 });
sandbox.__prismPetSync({ showBubbles: true });
assert.equal(parseFloat(popPos.style.left), 10, 'On 360px narrow window, popover must clamp cleanly to left=10px (never negative!)');
sandbox.window.innerWidth = origWinW;
composerCard.getBoundingClientRect = origCardRectFn;
docEl.style.getPropertyValue = origDocGetProp;
assert.ok((winListeners.get('resize') || new Set()).size >= 1, 'Open popover must attach window resize listener');
sandbox.__PrismPetRuntime.closeSettingsPopover();
assert.equal((winListeners.get('resize') || new Set()).size, 0, 'Closing popover must remove window resize listener');

// 9m) Popover single-scrollbar contract & honest remote/non-local token display (`—` instead of `0`)
sandbox.__prismPetSync({
  hostKind: 'antigravity',
  statsSummary: {
    day: { duration: '1h 20m', keys: 1200, chars: 980, billableTok: '0', outTok: '0', cacheTok: '0', rawTok: 0, hasLocalTokenData: false, turns: 12, activeSec: 4800 },
    hour: { duration: '10分钟', keys: 100, chars: 80, billableTok: '0', outTok: '0', cacheTok: '0', rawTok: 0, hasLocalTokenData: false, turns: 2, activeSec: 600 },
    week: { duration: '1h 20m', keys: 1200, chars: 980, billableTok: '0', outTok: '0', cacheTok: '0', rawTok: 0, hasLocalTokenData: false, turns: 12, activeSec: 4800 },
    month: { duration: '1h 20m', keys: 1200, chars: 980, billableTok: '0', outTok: '0', cacheTok: '0', rawTok: 0, hasLocalTokenData: false, turns: 12, activeSec: 4800 },
    year: { duration: '1h 20m', keys: 1200, chars: 980, billableTok: '0', outTok: '0', cacheTok: '0', rawTok: 0, hasLocalTokenData: false, turns: 12, activeSec: 4800 },
    activeDaysYear: 3, streakDays: 3, hours24: [], days7: [], milestones: []
  }
});
sandbox.__PrismPetRuntime.toggleSettingsPopover(composerCard);
const popRemote = sandbox.document.getElementById('pp-settings-popover');
const statsTabForRemote = new MockEl('button');
statsTabForRemote.setAttribute('data-tab', 'stats');
statsTabForRemote.closest = (s) => (s === 'button' ? statsTabForRemote : null);
popRemote.listeners.get('click')({ target: statsTabForRemote, preventDefault() {}, stopPropagation() {} });
const popStyleEl = sandbox.document.getElementById('pp-settings-popover-style');
assert.ok(popStyleEl && !popStyleEl.textContent.includes('scrollbar-width:thin'), 'Popover CSS must NOT mix scrollbar-width:thin with ::-webkit-scrollbar (prevents Chromium thick/double bar)');
assert.ok(popRemote.innerHTML.includes('仅统计本机 Antigravity 会话') && popRemote.innerHTML.includes('共完成 12 轮对话'), 'Remote/non-local token day must show honest hint & UI-counted turns');
assert.ok(popRemote.innerHTML.includes('pp-sp-lbl-nowrap'), 'Streak badge must carry nowrap class so it never wraps onto 2 lines');
assert.ok(popRemote.innerHTML.includes('pp-st-xaxis'), 'Stats charts must render X-axis labels in a separate row below the bars so 0/4/8/12 bars stay flat');
sandbox.__PrismPetRuntime.closeSettingsPopover();

// 9n) Orthogonal HD art styles selector in Tab 2 + custom pet entity list & in-popover importer in Tab 1
sandbox.__prismPetSync({
  hostKind: 'antigravity',
  detailTier: 'hd',
  artStyle: 'ink',
  isDarkPalette: true,
  availableArtStyles: ['storybook', 'mochi', 'bot', 'mech'],
  customSkins: [{ id: 'skin_demo', name: '蓝猫少女' }],
  customCompanions: ['skin_demo'],
  petVisible: true
});
assert.equal(sandbox.document.getElementById('pp-playhead-stage').getAttribute('data-dark-outline'), '1', 'ink style on dark palette must enable sticker outline');
sandbox.__prismPetSync({ artStyle: 'bot', isDarkPalette: true });
assert.equal(sandbox.document.getElementById('pp-playhead-stage').getAttribute('data-dark-outline'), '0', 'bot 3D style must NOT add sticker outline');
sandbox.__PrismPetRuntime.toggleSettingsPopover(composerCard);
const popStyleGroup = sandbox.document.getElementById('pp-settings-popover');
// Tab 2 must be strictly built-in global art styles (no custom skin importer!)
const styleTabBtn2 = new MockEl('button');
styleTabBtn2.setAttribute('data-tab', 'style');
styleTabBtn2.closest = (s) => (s === 'button' ? styleTabBtn2 : null);
popStyleGroup.listeners.get('click')({ target: styleTabBtn2, preventDefault() {}, stopPropagation() {} });
assert.ok(popStyleGroup.innerHTML.includes('高清画风') && !popStyleGroup.innerHTML.includes('openCustomImporter'), 'Tab 2 must keep ONLY global built-in art styles');
// Tab 1 must show custom pets section with real name + rename/delete + openImporter button!
const petsTabBtn2 = new MockEl('button');
petsTabBtn2.setAttribute('data-tab', 'pets');
petsTabBtn2.closest = (s) => (s === 'button' ? petsTabBtn2 : null);
popStyleGroup.listeners.get('click')({ target: petsTabBtn2, preventDefault() {}, stopPropagation() {} });
assert.ok(popStyleGroup.innerHTML.includes('我的自定义灵宠') && popStyleGroup.innerHTML.includes('蓝猫少女') && popStyleGroup.innerHTML.includes('openImporter'), 'Tab 1 must show independent custom pets section with real name & importer trigger');
sandbox.__PrismPetRuntime.closeSettingsPopover();

docEl.style.colorScheme = 'dark';
sandbox.__PrismPetRuntime.teardownAll();
assert.equal(secondFeltCtx.state, 'closed', 'teardownAll must cleanly close AudioContext');
assert.equal(docEl.getAttribute('data-prism-pet-cards'), null, 'teardownAll must cleanly remove data-prism-pet-cards');
assert.equal(scrollViewport.style.paddingBottom, '', 'teardownAll must restore conversation scroll container paddingBottom to exact original inline value');
assert.equal(scrollViewport.style.scrollPaddingBottom, '', 'teardownAll must restore conversation scroll container scrollPaddingBottom to exact original inline value');
console.log('ALL V7.0 HOLISTIC 5-TIER SURFACE SYSTEM, REALISTIC GRAY-SHADOW PIANO, MICRO-INLAID SINGLE RING & ZERO-CONFLICT CHECKS PASSED!');
