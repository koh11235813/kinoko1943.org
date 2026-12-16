'use strict';
// Look editor served by scripts/dev.py at /__edit/. Edits the CSS variables of site/theme.css
// (`--<style>-<prop>`), previews them live in the iframe and saves through PUT /__theme.

const $ = (sel, el = document) => el.querySelector(sel);
function h(tag, props = {}, ...kids) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (k.startsWith('on')) el.addEventListener(k.slice(2), v);
    else if (k === 'style') el.style.cssText = v;
    else el[k] = v;
  }
  el.append(...kids.flat(Infinity).filter((x) => x != null));
  return el;
}

// key, label, hit (any element that counts as this style), outline (what to highlight when selected)
const STYLES = [
  ['page', 'ページ', 'html, body, body *', ''],
  ['body', '本文', 'main, main *', 'main p'],
  ['title', '記事タイトル', 'h1, h1 *', 'h1'],
  ['h2', '見出し1', 'h2, h2 *', 'h2'],
  ['h3', '見出し2', 'h3, h3 *', 'h3'],
  ['h4', '見出し3', 'h4, h5, h6, :is(h4, h5, h6) *', 'h4, h5, h6'],
  ['link', 'リンク', 'a', 'main a:not(.toc a), .main > footer a'],
  ['code', 'インラインコード', ':not(pre) > code', ':not(pre) > code'],
  ['pre', 'コードブロック', 'pre, pre *', 'pre'],
  ['quote', '引用', 'blockquote, blockquote *', 'blockquote'],
  ['table', '表', 'table, table *', 'table'],
  ['meta', '補足(日付など)', '.post-meta, .post-meta *, .post-tail, .post-tail *, .main > footer, .main > footer *, .archive time',
    '.post-meta, .post-tail, .main > footer, .archive time'],
  ['sidebar', 'サイドバー', '.sidebar, .sidebar *', '.sidebar'],
  ['site-title', 'サイト名', '.site-title, .topbar > a', '.site-title, .topbar > a'],
  ['toc', '目次', '.toc, .toc *', '.toc'],
  ['syn', 'シンタックス', 'pre span[style]', 'pre span[style]'],
];
const BY_KEY = Object.fromEntries(STYLES.map(([key, label, hit, outline]) => [key, { label, hit, outline }]));
// Tried in this order at each element from the click target upwards, so inner styles win.
const HIT_ORDER = ['site-title', 'toc', 'sidebar', 'syn', 'code', 'pre', 'link', 'meta', 'quote', 'table',
  'title', 'h2', 'h3', 'h4', 'body', 'page'];

const PROP = {
  font: 'フォント', weight: '太さ', size: 'サイズ', color: '文字色', 'line-height': '行間', 'letter-spacing': '字間',
  before: '前の間隔', after: '後の間隔', align: '揃え', bg: '背景', border: '枠線の色', 'border-width': '枠線の太さ',
  radius: '角丸', padding: '内側の余白', 'content-width': '本文の幅', 'sidebar-width': 'サイドバーの幅',
  'toc-width': '目次の幅', 'image-radius': '画像の角丸', underline: '下線の色', 'underline-offset': '下線の位置',
  'head-color': '見出しの色', 'head-weight': '見出しの太さ', 'odd-bg': '奇数行の背景', 'even-bg': '偶数行の背景',
  active: '現在地の色', 'hover-bg': 'ホバーの背景', 'tagline-color': '副題の色', 'tagline-size': '副題のサイズ',
  'avatar-size': 'アイコンの大きさ', 'avatar-border': 'アイコンの枠', 'topbar-bg': '上部バーの背景',
  'topbar-color': '上部バーの文字', scrim: 'メニューの影', keyword: 'キーワード', function: '関数', string: '文字列',
  constant: '定数', comment: 'コメント', type: '型', other: 'その他',
};
const GROUPS = [
  ['フォント', ['font', 'weight', 'size', 'color']],
  ['配置と間隔', ['align', 'line-height', 'letter-spacing', 'before', 'after']],
  ['レイアウト', ['content-width', 'sidebar-width', 'toc-width']],
  ['ボックス', ['bg', 'border', 'border-width', 'radius', 'padding']],
];

const ALL_WEIGHTS = [100, 200, 300, 400, 500, 600, 700, 800, 900];
const range = (a, b) => ALL_WEIGHTS.filter((w) => w >= a && w <= b);
// Weights each family really has on Google Fonts: asking css2 for a missing one fails the whole request.
const GOOGLE = [
  ['Noto Sans JP', 'sans-serif', range(100, 900)],
  ['Noto Serif JP', 'serif', range(200, 900)],
  ['Zen Kaku Gothic New', 'sans-serif', [300, 400, 500, 700, 900]],
  ['Zen Maru Gothic', 'sans-serif', [300, 400, 500, 700, 900]],
  ['Zen Old Mincho', 'serif', [400, 500, 600, 700, 900]],
  ['M PLUS 1p', 'sans-serif', [100, 300, 400, 500, 700, 800, 900]],
  ['M PLUS 2', 'sans-serif', range(100, 900)],
  ['M PLUS Rounded 1c', 'sans-serif', [100, 300, 400, 500, 700, 800, 900]],
  ['BIZ UDPGothic', 'sans-serif', [400, 700]],
  ['BIZ UDPMincho', 'serif', [400, 700]],
  ['Shippori Mincho', 'serif', [400, 500, 600, 700, 800]],
  ['IBM Plex Sans JP', 'sans-serif', range(100, 700)],
  ['Klee One', 'cursive', [400, 600]],
  ['Murecho', 'sans-serif', range(100, 900)],
  ['Kosugi Maru', 'sans-serif', [400]],
  ['Inter', 'sans-serif', range(100, 900)],
  ['Source Serif 4', 'serif', range(200, 900)],
  ['JetBrains Mono', 'monospace', range(100, 800)],
  ['Fira Code', 'monospace', range(300, 700)],
  ['IBM Plex Mono', 'monospace', range(100, 700)],
];
// No Japanese glyphs: Japanese text in these falls back to the next family in the stack.
const LATIN = ['Inter', 'Source Serif 4', 'JetBrains Mono', 'Fira Code', 'IBM Plex Mono'];
const GOOGLE_BY_NAME = Object.fromEntries(GOOGLE.map(([n, fb, ws]) => [n, { fb, ws }]));
const GENERIC = [
  ['システム標準', 'system-ui, sans-serif'],
  ['ゴシック体', 'sans-serif'],
  ['明朝体', 'serif'],
  ['等幅', 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace'],
];
const GENERIC_NAMES = ['system-ui', 'sans-serif', 'serif', 'monospace', 'cursive', 'fantasy', 'ui-monospace', 'ui-serif',
  'ui-sans-serif', 'ui-rounded'];
const gfUrl = (name, ws, extra = '') =>
  `https://fonts.googleapis.com/css2?family=${name.replace(/ /g, '+')}${ws ? ':wght@' + ws.join(';') : ''}${extra}&display=swap`;

const BLOCKS = [['shared', ':root'], ['dark', ':root, [data-theme="dark"]'], ['light', '[data-theme="light"]']];

const frame = $('#frame');
let theme, saved;            // saved: JSON of the theme as it is on disk
let undo = [], redo = [], lastKey = '', lastAt = 0;
let style = 'body', mode = 'select', scheme = 'dark';
let overlay = null, restoreY = null;
try { scheme = localStorage.getItem('theme') || 'dark'; } catch (e) {}

// ---- theme state ----

const blocksOf = (t) => JSON.stringify([t.shared, t.dark, t.light]);
const dirty = () => theme && blocksOf(theme) !== blocksOf(JSON.parse(saved));
const firstFamily = (v) => v.split(',')[0].trim().replace(/^['"]|['"]$/g, '');

// Asks only for the weights the theme uses, not every weight a family has: css2 answers with one
// @font-face per weight per unicode slice, so all nine weights of a Japanese family are about 1MB
// of render-blocking CSS. 400 and 700 are always kept so that <strong> and bold code are not faked.
function usedGoogle() {
  const old = JSON.parse(saved).google;
  const out = {};
  for (const [k] of BLOCKS) {
    for (const [name, v] of Object.entries(theme[k])) {
      if (!name.endsWith('-font')) continue;
      const pre = name.slice(0, -'font'.length);
      // A style with no weight of its own inherits the body's.
      const want = [400, 700, ...['--body-weight', pre + 'weight', pre + 'head-weight'].map((n) => +theme.shared[n])];
      for (const part of v.split(',')) {
        const f = firstFamily(part);
        if (GOOGLE_BY_NAME[f]) out[f] = GOOGLE_BY_NAME[f].ws.filter((w) => want.includes(w) || (out[f] || []).includes(w));
        else if (old[f]) out[f] = old[f];
      }
    }
  }
  return out;
}

function set(block, name, value, key = block + name) {
  if (theme[block][name] === value) return;
  const now = Date.now();
  // Dragging a colour or typing a number is one undo step, not one per input event.
  if (key !== lastKey || now - lastAt > 1000) { undo.push(JSON.stringify(theme)); redo = []; }
  lastKey = key; lastAt = now;
  theme[block][name] = value;
  theme.google = usedGoogle();
  apply();
  status();
}

function travel(from, to) {
  if (!from.length) return;
  to.push(JSON.stringify(theme));
  theme = JSON.parse(from.pop());
  lastKey = '';
  apply(); render(); status();
}

function revert() {
  if (!dirty()) return;
  undo.push(JSON.stringify(theme)); redo = [];
  theme = JSON.parse(saved);
  lastKey = '';
  apply(); render(); status();
}

async function save() {
  if (!dirty()) return;
  const body = JSON.stringify(theme);
  const res = await fetch('/__theme', { method: 'PUT', headers: { 'Content-Type': 'application/json' }, body });
  if (res.ok) { saved = body; status('保存しました'); }
  else status('保存できませんでした: ' + await res.text());
}

function status(msg) {
  const d = dirty();
  const el = $('#status');
  el.textContent = msg || (d ? '未保存の変更' : '保存済み');
  el.classList.toggle('dirty', d);
  $('#save').disabled = $('#revert').disabled = !d;
  $('#undo').disabled = !undo.length;
  $('#redo').disabled = !redo.length;
}

// ---- the page in the iframe ----

function frameDoc() {
  try { return frame.contentDocument && frame.contentDocument.head ? frame.contentDocument : null; } catch (e) { return null; }
}

function apply() {
  const doc = frameDoc();
  if (!doc || !theme || !doc.__editor) return;
  $('#__theme-live', doc).textContent = BLOCKS.map(([k, sel]) =>
    `${sel} {\n${Object.entries(theme[k]).map(([n, v]) => `  ${n}: ${v};`).join('\n')}\n}`).join('\n');
  for (const [name, ws] of Object.entries(theme.google)) {
    const href = gfUrl(name, ws);
    if (![...doc.querySelectorAll('link[rel=stylesheet]')].some((l) => l.href === href)) {
      doc.head.append(h('link', { rel: 'stylesheet', href }));
    }
  }
  applyOutline();
}

function applyOutline() {
  const doc = frameDoc();
  if (!doc || !doc.__editor) return;
  const sel = BY_KEY[style].outline;
  $('#__theme-sel', doc).textContent = mode === 'select' && sel
    ? `${sel} { outline: 2px solid rgb(10 132 255 / 55%) !important; outline-offset: 2px !important; }` : '';
}

function hitTest(el) {
  for (; el && el.nodeType === 1; el = el.parentElement) {
    for (const key of HIT_ORDER) if (el.matches(BY_KEY[key].hit)) return { key, el };
  }
  return null;
}

function onHover(e) {
  const hit = mode === 'select' && hitTest(e.target);
  if (!hit) { overlay.style.display = 'none'; return; }
  const r = hit.el.getBoundingClientRect();
  Object.assign(overlay.style, { display: 'block', left: r.left + 'px', top: r.top + 'px', width: r.width + 'px', height: r.height + 'px' });
  overlay.firstChild.textContent = BY_KEY[hit.key].label;
  overlay.firstChild.style.top = r.top < 22 ? 'calc(100% + 2px)' : '-21px';
}

function onClick(e) {
  if (mode !== 'select') return;
  e.preventDefault();
  e.stopPropagation();
  const hit = hitTest(e.target);
  if (hit) selectStyle(hit.key);
}

function attach() {
  const doc = frameDoc();
  if (!doc) { $('#path').textContent = '(サイトの外)'; return; }
  if (doc.__editor || doc.readyState === 'loading' || doc.URL === 'about:blank') return;
  doc.__editor = true;
  const win = frame.contentWindow;
  $('#path').textContent = decodeURIComponent(win.location.pathname);
  const root = doc.documentElement;
  root.dataset.theme = scheme;
  new MutationObserver(() => { if (root.dataset.theme !== scheme) setScheme(root.dataset.theme, false); })
    .observe(root, { attributes: true, attributeFilter: ['data-theme'] });
  doc.head.append(h('style', { id: '__theme-live' }), h('style', { id: '__theme-sel' }));
  overlay = h('div', { style: 'position:fixed;display:none;pointer-events:none;z-index:2147483647;border:1.5px solid #0a84ff;border-radius:2px;background:rgb(10 132 255 / 6%)' },
    h('span', { style: 'position:absolute;left:-1.5px;background:#0a84ff;color:#fff;font:600 11px/19px -apple-system,system-ui,sans-serif;letter-spacing:0;padding:0 6px;border-radius:3px;white-space:nowrap' }));
  doc.body.append(overlay);
  doc.addEventListener('mouseover', onHover, true);
  doc.addEventListener('click', onClick, true);
  doc.addEventListener('keydown', onKey);
  doc.addEventListener('mouseleave', () => { overlay.style.display = 'none'; });
  win.addEventListener('scroll', () => { overlay.style.display = 'none'; });
  if (restoreY != null) { win.scrollTo(0, restoreY); restoreY = null; }
  apply();
}

function reloadFrame() {
  try { restoreY = frame.contentWindow.scrollY; frame.contentWindow.location.reload(); } catch (e) { frame.src = '/'; }
}

// ---- toolbar ----

// Like Pages' "fit width": a device wider than the canvas is scaled down, not scrolled sideways,
// so the page keeps its real width (and the desktop layout with the side TOC).
const stage = $('.stage');
function fit() {
  const w = parseFloat(frame.style.width);
  const s = Math.min(1, (stage.clientWidth - 24) / w);
  const hgt = stage.clientHeight - 24;
  Object.assign(frame.style, s < 1
    ? { transform: `scale(${s})`, height: hgt / s + 'px', marginRight: -w * (1 - s) + 'px', marginBottom: -hgt * (1 / s - 1) + 'px' }
    : { transform: '', height: '', marginRight: '', marginBottom: '' });
  $('#zoom').textContent = s < 1 ? Math.round(s * 100) + '%' : '';
}
new ResizeObserver(fit).observe(stage);

function seg(id, value) {
  for (const b of $(id).children) b.classList.toggle('on', b.dataset.v === value);
}

function setScheme(v, drive = true) {
  scheme = v;
  seg('#scheme', v);
  if (drive) {
    const doc = frameDoc();
    if (doc) doc.documentElement.dataset.theme = v;
    try { localStorage.setItem('theme', v); } catch (e) {}
  }
  render();
}

function selectStyle(key) {
  style = key;
  render();
  applyOutline();
}

function onKey(e) {
  if (e.key === 'Escape') return closeMenu();
  if (!(e.metaKey || e.ctrlKey)) return;
  const k = e.key.toLowerCase();
  if (k === 's') { e.preventDefault(); save(); }
  else if (k === 'z' || k === 'y') {
    if (e.target.matches && e.target.matches('input[type=text]')) return;  // native text undo; number fields have none for the stepper
    e.preventDefault();
    if (k === 'y' || e.shiftKey) travel(redo, undo); else travel(undo, redo);
  }
}

// ---- inspector ----

function render() {
  if (!theme) return;
  $('#style').value = style;
  const prefix = `--${style}-`;
  const vars = [];
  for (const block of ['shared', 'dark']) {
    for (const name of Object.keys(theme[block])) {
      if (name.startsWith(prefix)) vars.push({ prop: name.slice(prefix.length), name, color: block !== 'shared' });
    }
  }
  const groups = GROUPS.map(([title, props]) =>
    [title, props.flatMap((p) => vars.filter((v) => v.prop === p && (p !== 'color' || v.color)))]);
  const used = new Set(groups.flatMap(([, vs]) => vs));
  groups.push(['色', vars.filter((v) => v.color && !used.has(v))]);
  groups.push(['その他', vars.filter((v) => !v.color && !used.has(v))]);
  $('#note').textContent = vars.some((v) => v.color)
    ? `色は表示中の${scheme === 'dark' ? 'ダーク' : 'ライト'}モードだけに適用されます。` : '';
  $('#groups').replaceChildren(...groups.filter(([, vs]) => vs.length).map(([title, vs]) =>
    h('section', { className: 'group' }, h('h3', {}, title),
      vs.map((v) => h('div', { className: 'row' }, h('label', { title: v.name }, PROP[v.prop] || v.prop), control(v))))));
}

const LEN = /^(-?\d*\.?\d+)(px|rem|em|%)?$/;

function control({ prop, name, color }) {
  const block = color ? scheme : 'shared';
  const value = theme[block][name];
  const put = (v) => set(block, name, v);
  if (prop.endsWith('font')) return fontPicker(value, put);
  if (prop.endsWith('weight')) return weightSelect(value, put);
  if (prop === 'align') return alignControl(value, put);
  if (color) return colorControl(value, put);
  if (/^-?\d*\.?\d+$/.test(value)) {
    return h('div', { className: 'ctl' }, h('input', { type: 'number', step: 0.05, value,
      oninput() { if (this.value !== '') put(String(+this.value)); } }));
  }
  if (value.split(' ').every((p) => LEN.test(p))) return lengthControl(value, put, prop);
  return h('div', { className: 'ctl' }, h('input', { type: 'text', value, onchange() { put(this.value.trim()); } }));
}

function lengthControl(value, put, prop) {
  const parts = value.split(' ').map((p) => { const m = p.match(LEN); return [m[1], m[2] || 'px']; });
  const emit = () => put(parts.map(([n, u]) => n + u).join(' '));
  const step = (u) => (u === 'px' || u === '%' ? 1 : prop === 'letter-spacing' ? 0.01 : 0.05);
  return h('div', { className: 'ctl' }, parts.map((p) => {
    const num = h('input', { type: 'number', value: +p[0], step: step(p[1]),
      oninput() { if (this.value !== '') { p[0] = String(+this.value); emit(); } } });
    const unit = h('select', { className: 'unit', onchange() { p[1] = this.value; num.step = step(p[1]); emit(); } },
      ['px', 'rem', 'em', '%'].map((u) => h('option', { value: u, selected: u === p[1] }, u)));
    return [num, unit];
  }));
}

function weightSelect(value, put) {
  const g = GOOGLE_BY_NAME[firstFamily(theme.shared[`--${style}-font`] || '')];
  const ws = g ? g.ws : ALL_WEIGHTS;
  const names = { 100: '極細', 200: '特細', 300: '細', 400: '標準', 500: '中', 600: '半太', 700: '太', 800: '特太', 900: '極太' };
  const opts = ws.includes(+value) ? ws : [...ws, value];
  return h('div', { className: 'ctl' }, h('select', { className: 'weight', onchange() { put(this.value); } },
    opts.map((w) => h('option', { value: w, selected: String(w) === value }, `${w} ${names[w] || ''}`))));
}

function alignControl(value, put) {
  const opts = [['start', '左'], ['center', '中央'], ['end', '右'], ['justify', '両端']];
  return h('div', { className: 'ctl' }, h('div', { className: 'seg' }, opts.map(([v, label]) =>
    h('button', { type: 'button', className: v === value ? 'on' : '', onclick() { put(v); render(); } }, label))));
}

const ctx = document.createElement('canvas').getContext('2d');
function parseColor(v) {
  ctx.fillStyle = '#000';
  ctx.fillStyle = v;
  const s = ctx.fillStyle;
  if (s[0] === '#') return [s, 100];
  const m = s.match(/[\d.]+/g);
  return ['#' + m.slice(0, 3).map((x) => (+x).toString(16).padStart(2, '0')).join(''), Math.round(m[3] * 100)];
}

function colorControl(value, put) {
  const [hex, alpha] = parseColor(value);
  const pick = h('input', { type: 'color', value: hex, title: value, oninput: emit });
  const pct = h('input', { type: 'number', className: 'pct', min: 0, max: 100, step: 5, value: alpha, title: '不透明度', oninput: emit });
  function emit() {
    const a = Math.max(0, Math.min(100, +pct.value || 0));
    const [r, g, b] = [1, 3, 5].map((i) => parseInt(pick.value.slice(i, i + 2), 16));
    put(a >= 100 ? pick.value : `rgb(${r} ${g} ${b} / ${a}%)`);
  }
  return h('div', { className: 'ctl' }, pick, pct, h('span', {}, '%'));
}

// ---- font picker ----

function fontKind(v) {
  const f = firstFamily(v);
  if (GOOGLE_BY_NAME[f]) return 'google';
  return GENERIC_NAMES.includes(f) ? 'generic' : 'local';
}

function fontLabel(v) {
  const g = GENERIC.find(([, val]) => val === v.trim());
  return g ? g[0] : firstFamily(v);
}

let previewsLoaded = false;
function loadPreviews() {
  if (previewsLoaded) return;
  previewsLoaded = true;
  // `text=` asks Google for just the glyphs of the label, so previewing every face stays cheap.
  for (const [name] of GOOGLE) {
    document.head.append(h('link', { rel: 'stylesheet', href: gfUrl(name, null, '&text=' + encodeURIComponent(name + 'あア永')) }));
  }
}

let openMenu = null;
function closeMenu() { if (openMenu) { openMenu.remove(); openMenu = null; } }
document.addEventListener('mousedown', (e) => { if (openMenu && !openMenu.parentElement.contains(e.target)) closeMenu(); });

function fontPicker(value, put) {
  const pick = (v) => { closeMenu(); put(v); render(); };
  const fallback = value.split(',').slice(1).join(',').trim() || 'sans-serif';
  const wrap = h('div', { className: 'font' });
  const button = h('button', { type: 'button', onclick() {
    if (openMenu) return closeMenu();
    loadPreviews();
    const input = h('input', { type: 'text', placeholder: '例: Hiragino Mincho ProN' });
    const hint = h('p', { className: 'hint' }, '閲覧者の端末に無ければ、代わりのフォントで表示されます。');
    const opt = (label, v, note) => h('button', { type: 'button', className: 'opt' + (v === value ? ' cur' : ''), onclick: () => pick(v) },
      h('span', { style: `font-family:${v}` }, label), note ? h('small', {}, note) : null);
    openMenu = h('div', { className: 'menu' },
      h('h4', {}, 'Google Fonts (サイトに読み込まれます)'),
      GOOGLE.map(([n, fb]) => opt(n + ' あア永', `'${n}', ${fb}`, LATIN.includes(n) ? '欧文のみ' : null)),
      h('h4', {}, '汎用 (閲覧者の端末の標準フォント)'),
      GENERIC.map(([label, v]) => opt(label, v, firstFamily(v))),
      h('h4', {}, 'この端末のフォント (この端末のみ)'),
      h('form', { onsubmit(e) {
        e.preventDefault();
        const name = input.value.trim();
        if (!/^[\p{L}\p{N} ._-]+$/u.test(name)) { hint.textContent = '使える文字は英数字・かな漢字・空白・. _ - です。'; hint.classList.add('bad'); return; }
        pick(`'${name}', ${fallback}`);
      } }, input, h('button', { type: 'submit' }, '適用')),
      hint);
    wrap.append(openMenu);
  } }, h('span', { style: `font-family:${value}` }, fontLabel(value)));
  wrap.append(button);
  if (fontKind(value) === 'local') wrap.append(h('span', { className: 'badge', title: '閲覧者の端末に無ければ代わりのフォントで表示されます' }, 'この端末のみ'));
  return h('div', { className: 'ctl' }, wrap);
}

// ---- wiring ----

for (const [id, fn] of [['#mode', (v) => { mode = v; if (overlay) overlay.style.display = 'none'; applyOutline(); }],
  ['#device', (v) => { frame.style.width = v; fit(); }],
  ['#scheme', (v) => setScheme(v)]]) {
  $(id).addEventListener('click', (e) => {
    const v = e.target.dataset.v;
    if (!v) return;
    seg(id, v);
    fn(v);
  });
}
$('#style').append(...STYLES.map(([key, label]) => h('option', { value: key }, label)));
$('#style').addEventListener('change', (e) => selectStyle(e.target.value));
$('#undo').onclick = () => travel(undo, redo);
$('#redo').onclick = () => travel(redo, undo);
$('#save').onclick = save;
$('#revert').onclick = revert;
document.addEventListener('keydown', onKey);
window.addEventListener('beforeunload', (e) => { if (dirty()) { e.preventDefault(); e.returnValue = ''; } });
frame.addEventListener('load', attach);
$('#error').onclick = (e) => { e.currentTarget.hidden = true; };
attach();  // the frame may have finished loading before this script ran
seg('#scheme', scheme);

let lastBuild;
new EventSource('/__events').onmessage = (e) => {
  const d = JSON.parse(e.data);
  const box = $('#error');
  box.hidden = !d.error;
  box.textContent = d.error ? 'ビルドに失敗しました。表示は最後に成功したビルドのままです。\n\n' + d.error : '';
  if (lastBuild !== undefined && d.build > lastBuild) reloadFrame();
  lastBuild = d.build;
};

fetch('/__theme').then((r) => r.json()).then((t) => {
  theme = t;
  saved = JSON.stringify(t);
  render();
  status();
  apply();
});
