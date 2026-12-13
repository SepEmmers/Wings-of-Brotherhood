class_name AuditGalleryHtml
extends RefCounted

## Shared Rapid-Review + Grid-View HTML gallery generator for CanalNetworkAudit,
## GameplayWorldAudit, and PlaythroughVisualAudit. Supports:
##   - Keyboard triage: Right = Good, Left = Bad, 1..7 = Category tag, Shift+1..7 = Tag+Next, C = Comment, G = Grid
##   - Inline category chips & comments in both Rapid Review and Grid View
##   - Custom category creation + localStorage persistence
##   - One-click "Copy Bad Report" formatted as a category-grouped Markdown summary (with coords & comments)
##     so agents can fix grouped root causes without having to inspect every screenshot.

const FALLBACK_DEFAULT_CATS: Array[String] = [
	"Clipping",
	"No Water / Land",
	"Water Height",
	"Bridge / Arch",
	"Road / Seam",
	"Pier / Spawn",
	"Visual / Other",
]


static func write_gallery(
	html_path: String,
	title: String,
	store_key: String,
	filter_buttons: Array[Array],
	report: Dictionary,
	default_categories: Array[String] = []
) -> void:
	var html := build_html(title, store_key, filter_buttons, JSON.stringify(report), default_categories)
	var hf := FileAccess.open(html_path, FileAccess.WRITE)
	if hf != null:
		hf.store_string(html)
		hf.close()


static func build_html(
	title: String,
	store_key: String,
	filter_buttons: Array[Array],
	data_json: String,
	default_categories: Array[String] = []
) -> String:
	var cats: Array[String] = default_categories if not default_categories.is_empty() else FALLBACK_DEFAULT_CATS
	var btn_html := ""
	for i in range(filter_buttons.size()):
		var pair: Array = filter_buttons[i]
		var cls := " class=\"active\"" if i == 0 else ""
		btn_html += "<button data-f=\"%s\"%s>%s</button>\n" % [str(pair[0]), cls, str(pair[1])]

	var tpl := r"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<title>__TITLE__</title>
<style>
  * { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, -apple-system, sans-serif; background: #111419; color: #e6edf3; height: 100vh; display: flex; flex-direction: column; overflow: hidden; }
  header { background: #1a1f26; border-bottom: 1px solid #30363d; padding: 9px 14px; display: flex; flex-wrap: wrap; gap: 8px; align-items: center; justify-content: space-between; flex-shrink: 0; }
  .stats { font-size: 12px; color: #9da7b3; margin-top: 2px; }
  .stats b { color: #e6edf3; }
  .stats .g { color: #56d364; }
  .stats .r { color: #ff7b72; }
  .controls { display: flex; flex-wrap: wrap; gap: 5px; align-items: center; }
  button { background: #262c34; color: #e6edf3; border: 1px solid #444c56; border-radius: 6px; padding: 5px 9px; cursor: pointer; font-size: 12px; }
  button:hover { background: #323942; }
  button.active { background: #1f6feb; border-color: #388bfd; }
  button.copy-btn { background: #238636; border-color: #2ea043; font-weight: 600; }
  button.mode-btn { background: #3b2e5a; border-color: #8957e5; font-weight: 600; }
  button.danger-btn { background: #3d1d20; border-color: #f85149; color: #ffb4ae; }

  #review-wrap { flex: 1; display: flex; flex-direction: column; align-items: center; justify-content: space-between; padding: 10px 16px 12px; overflow: hidden; }
  .prog-bar { width: 100%; max-width: 1220px; height: 5px; background: #21262d; border-radius: 99px; overflow: hidden; margin-bottom: 6px; flex-shrink: 0; }
  .prog-fill { height: 100%; background: #388bfd; width: 0%; transition: width 0.15s ease; }
  .review-meta { width: 100%; max-width: 1220px; display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 6px; flex-shrink: 0; }
  .shot-id { font-family: ui-monospace, monospace; font-size: 13px; color: #79c0ff; font-weight: 700; }
  .lbl { font-size: 12px; color: #adbac7; }
  .detail-line { font-family: ui-monospace, monospace; font-size: 11px; color: #d2a8ff; margin-top: 2px; }
  .badges { display: flex; flex-wrap: wrap; gap: 4px; align-items: center; }
  .badge { font-size: 11px; padding: 2px 6px; border-radius: 4px; font-weight: 700; }
  .b-ok { background: #1b4721; color: #56d364; }
  .b-err { background: #5a1e1e; color: #ff7b72; }
  .b-warn { background: #523b12; color: #e3b341; }
  .b-good { background: #14532d; color: #4ade80; border: 1px solid #22c55e; }
  .b-bad { background: #7f1d1d; color: #fca5a5; border: 1px solid #ef4444; }
  .b-cat { background: #2d2647; color: #d2a8ff; border: 1px solid #8957e5; }

  .stage { flex: 1; min-height: 0; width: 100%; max-width: 1220px; display: flex; align-items: center; justify-content: center; position: relative; border-radius: 10px; background: #0a0d12; border: 2px solid #262c34; overflow: hidden; transition: border-color 0.12s ease, box-shadow 0.12s ease; }
  .stage.flash-good { border-color: #2ea043; box-shadow: 0 0 28px rgba(46,160,67,0.45); }
  .stage.flash-bad { border-color: #f85149; box-shadow: 0 0 28px rgba(248,81,73,0.45); }
  .stage img { max-width: 100%; max-height: 100%; object-fit: contain; display: block; }
  .empty-state { text-align: center; padding: 24px; color: #adbac7; max-width: 720px; }
  .empty-state h2 { margin: 0 0 10px; color: #e6edf3; }
  .empty-state pre { text-align: left; background: #0d1117; border: 1px solid #30363d; border-radius: 6px; padding: 10px; max-height: 36vh; overflow: auto; font-size: 12px; white-space: pre-wrap; }

  .triage-bar { width: 100%; max-width: 1220px; display: flex; flex-direction: column; gap: 7px; margin-top: 8px; flex-shrink: 0; }
  .cat-row { display: flex; flex-wrap: wrap; gap: 5px; align-items: center; justify-content: center; }
  .chip { background: #1c2128; color: #c9d1d9; border: 1px solid #444c56; border-radius: 99px; padding: 4px 10px; font-size: 12px; cursor: pointer; user-select: none; }
  .chip:hover { border-color: #8957e5; }
  .chip.on { background: #4c1d95; border-color: #a78bfa; color: #fff; font-weight: 600; }
  .chip .k { opacity: 0.65; margin-right: 4px; font-family: ui-monospace, monospace; font-size: 11px; }
  .note-row { display: flex; gap: 8px; justify-content: center; align-items: center; }
  .note-input { flex: 1; max-width: 680px; background: #0d1117; color: #e6edf3; border: 1px solid #30363d; border-radius: 6px; padding: 6px 10px; font-size: 13px; }
  .note-input:focus { outline: none; border-color: #58a6ff; }

  .action-bar { display: flex; align-items: center; justify-content: center; gap: 10px; }
  .act-bad { background: #7f1d1d; border: 1px solid #ef4444; color: #fff; font-size: 14px; font-weight: 700; padding: 8px 22px; border-radius: 8px; }
  .act-bad:hover { background: #991b1b; }
  .act-good { background: #14532d; border: 1px solid #22c55e; color: #fff; font-size: 14px; font-weight: 700; padding: 8px 22px; border-radius: 8px; }
  .act-good:hover { background: #166534; }
  .act-nav { padding: 8px 12px; font-size: 12px; border-radius: 8px; }
  .hint { font-size: 11px; color: #768390; text-align: center; }

  #grid-wrap { flex: 1; overflow-y: auto; display: none; padding: 14px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(360px, 1fr)); gap: 12px; }
  .card { background: #1a1f26; border: 2px solid #30363d; border-radius: 8px; overflow: hidden; display: flex; flex-direction: column; }
  .card.v-bad { border-color: #f85149; }
  .card.v-good { border-color: #2ea043; }
  .card img { width: 100%; height: 185px; object-fit: cover; display: block; background: #0d1117; cursor: pointer; }
  .card .meta { padding: 9px 10px; display: flex; flex-direction: column; gap: 6px; }
  .card .row { display: flex; justify-content: space-between; align-items: center; gap: 6px; }
  .card .g-acts { display: flex; gap: 4px; }
  .card .g-acts button { padding: 3px 8px; font-size: 11px; }
  .card .g-acts button.is-bad { background: #7f1d1d; border-color: #ef4444; font-weight: 700; }
  .card .g-acts button.is-good { background: #14532d; border-color: #22c55e; font-weight: 700; }
  .card .g-cats { display: flex; flex-wrap: wrap; gap: 4px; }
  .card .g-cats .chip { padding: 2px 7px; font-size: 11px; }
  .card .g-note { width: 100%; background: #0d1117; color: #e6edf3; border: 1px solid #30363d; border-radius: 5px; padding: 5px 8px; font-size: 12px; }
  .card .g-note:focus { outline: none; border-color: #58a6ff; }
</style>
</head>
<body>
<header>
  <div>
    <strong>__TITLE__</strong>
    <div class="stats" id="stats"></div>
  </div>
  <div class="controls">
__FILTER_BUTTONS__
    <button class="mode-btn" id="modeBtn">Grid View</button>
    <button class="copy-btn" id="copyBtn">Copy Bad Report (0)</button>
    <button class="danger-btn" id="resetBtn" title="Clear saved marks, categories &amp; comments">Reset</button>
  </div>
</header>

<div id="review-wrap">
  <div class="prog-bar"><div class="prog-fill" id="progFill"></div></div>
  <div class="review-meta">
    <div>
      <span class="shot-id" id="rId"></span>
      <span class="lbl" id="rLbl" style="margin-left:8px;"></span>
      <div class="detail-line" id="rDetail" style="display:none;"></div>
    </div>
    <div class="badges" id="rBadges"></div>
  </div>
  <div class="stage" id="stage">
    <img id="rImg" src="" alt="" />
    <div class="empty-state" id="rEmpty" style="display:none;"></div>
  </div>
  <div class="triage-bar">
    <div class="cat-row" id="rCats"></div>
    <div class="note-row">
      <input type="text" class="note-input" id="rNote" placeholder="Optional comment why it's bad (press [C] to type, [Enter] to mark Bad &amp; next, [Esc] to leave)..." />
      <button id="addCatBtn" title="Add custom issue category">+ Category</button>
    </div>
    <div class="action-bar">
      <button class="act-bad" id="btnBad">&larr; Bad [Left]</button>
      <button class="act-nav" id="btnPrev">Undo / Prev [Backspace]</button>
      <button class="act-nav" id="btnSkip">Skip [Down]</button>
      <button class="act-good" id="btnGood">Good [Right] &rarr;</button>
    </div>
    <div class="hint"><b>&larr;</b> Bad &amp; Next &nbsp;|&nbsp; <b>&rarr;</b> Good &amp; Next &nbsp;|&nbsp; <b>1–7</b> Toggle Category &nbsp;|&nbsp; <b>Shift+1–7</b> Tag Bad &amp; Next &nbsp;|&nbsp; <b>C</b> Comment &nbsp;|&nbsp; <b>Backspace/Z</b> Prev &nbsp;|&nbsp; <b>G</b> Grid</div>
  </div>
</div>

<div id="grid-wrap"><div class="grid" id="grid"></div></div>

<script>
const REPORT = __REPORT_JSON__;
const STORE_KEY = '__STORE_KEY__';
const DEFAULT_CATS = __DEFAULT_CATS_JSON__;
const WARN_CODES = new Set(['BANK_SCRAPE', 'WATER_Y_JUMP', 'FLOATING_PROP', 'SUNKEN_PROP', 'UV_STRETCH', 'UNTEXTURED_MESH']);

let state = { verdicts: {}, cats: {}, notes: {}, customCats: [] };
try {
  const saved = JSON.parse(localStorage.getItem(STORE_KEY) || '{}') || {};
  if (saved.verdicts) state.verdicts = saved.verdicts;
  else if (!saved.cats && !saved.notes) state.verdicts = saved; // backwards-compat
  if (saved.cats) state.cats = saved.cats;
  if (saved.notes) state.notes = saved.notes;
  if (Array.isArray(saved.customCats)) state.customCats = saved.customCats;
} catch (e) {}

let curFilter = 'all';
let viewMode = 'review';
let filtered = [];
let curIdx = 0;

function allCategories() { return DEFAULT_CATS.concat(state.customCats); }
function saveState() { try { localStorage.setItem(STORE_KEY, JSON.stringify(state)); } catch (e) {} }

function getFilteredShots() {
  return REPORT.shots.filter(s => {
    const hasIss = s.issues && s.issues.length > 0;
    const v = state.verdicts[s.id] || '';
    if (curFilter === 'all') return true;
    if (curFilter === 'unreviewed') return !v;
    if (curFilter === 'bad') return v === 'bad';
    if (curFilter === 'issues') return hasIss;
    if (curFilter.startsWith('leg')) return s.leg === parseInt(curFilter.slice(3));
    if (curFilter.startsWith('code:')) {
      const wants = curFilter.slice(5).split(',');
      return hasIss && wants.some(w => s.issues.includes(w));
    }
    if (s.kind === curFilter) return true;
    if (s.tier && s.tier === curFilter) return true;
    return false;
  });
}

function buildGroupedBadReport() {
  const badShots = REPORT.shots.filter(s => state.verdicts[s.id] === 'bad');
  if (badShots.length === 0) return 'No shots marked Bad.';
  const groups = {};
  for (const s of badShots) {
    const scats = (state.cats[s.id] && state.cats[s.id].length > 0) ? state.cats[s.id] : ['Uncategorized'];
    for (const c of scats) {
      if (!groups[c]) groups[c] = [];
      groups[c].push(s);
    }
  }
  const lines = [`Bad Shots Summary (${badShots.length} total):`];
  for (const cat of Object.keys(groups)) {
    const arr = groups[cat];
    lines.push(`\n### ${cat} (${arr.length})`);
    for (const s of arr) {
      const note = (state.notes[s.id] || '').trim();
      const auto = (s.issues && s.issues.length) ? ` [auto: ${s.issues.join(', ')}]` : '';
      const coord = (s.x !== undefined && s.y !== undefined) ? ` (${s.rid} @ ${s.x},${s.y})` : '';
      const det = (s.detail && String(s.detail).trim()) ? ` {${String(s.detail).trim()}}` : '';
      lines.push(`- \`${s.id}\`${coord}${auto}${det}${note ? ' — ' + note : ''}`);
    }
  }
  return lines.join('\n');
}

function updateStats() {
  let goodN = 0, badN = 0;
  for (const s of REPORT.shots) {
    if (state.verdicts[s.id] === 'good') goodN++;
    else if (state.verdicts[s.id] === 'bad') badN++;
  }
  const posStr = filtered.length > 0 ? `${Math.min(curIdx + 1, filtered.length)} / ${filtered.length}` : '0 / 0';
  document.getElementById('stats').innerHTML =
    `Showing: <b>${posStr}</b> &nbsp;|&nbsp; Good: <b class="g">${goodN}</b> &nbsp;|&nbsp; Bad: <b class="r">${badN}</b> &nbsp;|&nbsp; Total: <b>${REPORT.shots.length}</b>`;
  document.getElementById('copyBtn').textContent = `Copy Bad Report (${badN})`;
}

function toggleCat(shotId, catName, autoBad) {
  if (!state.cats[shotId]) state.cats[shotId] = [];
  const arr = state.cats[shotId];
  const idx = arr.indexOf(catName);
  if (idx >= 0) arr.splice(idx, 1);
  else {
    arr.push(catName);
    if (autoBad) state.verdicts[shotId] = 'bad';
  }
  saveState();
}

function renderReviewCats(shotId) {
  const row = document.getElementById('rCats');
  row.innerHTML = '';
  const active = state.cats[shotId] || [];
  allCategories().forEach((cat, i) => {
    const btn = document.createElement('span');
    btn.className = 'chip' + (active.includes(cat) ? ' on' : '');
    btn.innerHTML = (i < 9 ? `<span class="k">${i + 1}</span>` : '') + cat;
    btn.onclick = () => {
      toggleCat(shotId, cat, true);
      renderReview();
    };
    row.appendChild(btn);
  });
}

function renderReview() {
  updateStats();
  const img = document.getElementById('rImg');
  const empty = document.getElementById('rEmpty');
  const fill = document.getElementById('progFill');
  const noteEl = document.getElementById('rNote');

  if (filtered.length === 0 || curIdx >= filtered.length) {
    img.style.display = 'none';
    empty.style.display = 'block';
    document.getElementById('rId').textContent = 'Done';
    document.getElementById('rLbl').textContent = '';
    const rDetEmpty = document.getElementById('rDetail');
    rDetEmpty.textContent = '';
    rDetEmpty.style.display = 'none';
    document.getElementById('rBadges').innerHTML = '';
    document.getElementById('rCats').innerHTML = '';
    noteEl.value = '';
    noteEl.disabled = true;
    fill.style.width = '100%';
    const summary = buildGroupedBadReport();
    empty.innerHTML = `<h2>All photos in this filter reviewed!</h2>
      <p>Click <b>Copy Bad Report</b> above to paste this grouped summary to the agent:</p>
      <pre>${summary.replace(/</g, '&lt;')}</pre>`;
    return;
  }

  img.style.display = 'block';
  empty.style.display = 'none';
  noteEl.disabled = false;
  const s = filtered[curIdx];
  const hasIss = s.issues && s.issues.length > 0;
  const v = state.verdicts[s.id] || '';
  const scats = state.cats[s.id] || [];
  img.src = s.file;
  document.getElementById('rId').textContent = s.id;
  document.getElementById('rLbl').textContent = s.label;
  const rDet = document.getElementById('rDetail');
  if (s.detail && String(s.detail).trim().length > 0) {
    rDet.textContent = s.detail;
    rDet.style.display = 'block';
  } else {
    rDet.textContent = '';
    rDet.style.display = 'none';
  }
  let bHtml = '';
  if (v === 'good') bHtml += '<span class="badge b-good">GOOD</span>';
  else if (v === 'bad') bHtml += '<span class="badge b-bad">BAD</span>';
  for (const c of scats) bHtml += `<span class="badge b-cat">${c}</span>`;
  bHtml += hasIss
    ? s.issues.map(c => `<span class="badge ${WARN_CODES.has(c) ? 'b-warn' : 'b-err'}">${c}</span>`).join('')
    : '<span class="badge b-ok">AUTO CLEAN</span>';
  document.getElementById('rBadges').innerHTML = bHtml;
  noteEl.value = state.notes[s.id] || '';
  renderReviewCats(s.id);
  fill.style.width = `${((curIdx + 1) / filtered.length) * 100}%`;

  if (curIdx + 1 < filtered.length) {
    const pre = new Image();
    pre.src = filtered[curIdx + 1].file;
  }
}

function renderGrid() {
  updateStats();
  const grid = document.getElementById('grid');
  grid.innerHTML = '';
  const catsAll = allCategories();

  filtered.forEach((s, idx) => {
    const hasIss = s.issues && s.issues.length > 0;
    const v = state.verdicts[s.id] || '';
    const scats = state.cats[s.id] || [];
    const card = document.createElement('div');
    card.className = 'card' + (v === 'bad' ? ' v-bad' : (v === 'good' ? ' v-good' : ''));

    let badges = hasIss
      ? s.issues.map(c => `<span class="badge ${WARN_CODES.has(c) ? 'b-warn' : 'b-err'}">${c}</span>`).join('')
      : '<span class="badge b-ok">CLEAN</span>';
    const detHtml = (s.detail && String(s.detail).trim().length > 0)
      ? `<div class="detail-line">${String(s.detail).replace(/</g, '&lt;')}</div>`
      : '';

    card.innerHTML = `
      <img src="${s.file}" loading="lazy" alt="${s.id}" title="Click to open in Rapid Review" />
      <div class="meta">
        <div class="row">
          <span class="shot-id">${s.id}</span>
          <div class="g-acts">
            <button class="btn-g-bad ${v === 'bad' ? 'is-bad' : ''}">Bad</button>
            <button class="btn-g-good ${v === 'good' ? 'is-good' : ''}">Good</button>
          </div>
        </div>
        <div class="badges">${badges}</div>
        <div class="lbl">${s.label}</div>
        ${detHtml}
        <div class="g-cats"></div>
        <input type="text" class="g-note" placeholder="Why is it bad? (comment...)" value="${(state.notes[s.id] || '').replace(/"/g, '&quot;')}" />
      </div>`;

    card.querySelector('img').onclick = () => { curIdx = idx; setMode('review'); };
    card.querySelector('.btn-g-bad').onclick = () => { state.verdicts[s.id] = 'bad'; saveState(); refresh(false); };
    card.querySelector('.btn-g-good').onclick = () => { state.verdicts[s.id] = 'good'; saveState(); refresh(false); };

    const gCats = card.querySelector('.g-cats');
    catsAll.forEach(cat => {
      const ch = document.createElement('span');
      ch.className = 'chip' + (scats.includes(cat) ? ' on' : '');
      ch.textContent = cat;
      ch.onclick = () => { toggleCat(s.id, cat, true); refresh(false); };
      gCats.appendChild(ch);
    });

    const gNote = card.querySelector('.g-note');
    gNote.oninput = (e) => {
      state.notes[s.id] = e.target.value;
      if (e.target.value.trim().length > 0 && state.verdicts[s.id] !== 'bad') {
        state.verdicts[s.id] = 'bad';
        card.className = 'card v-bad';
        card.querySelector('.btn-g-bad').classList.add('is-bad');
        card.querySelector('.btn-g-good').classList.remove('is-good');
        updateStats();
      }
      saveState();
    };

    grid.appendChild(card);
  });
}

function refresh(resetIndex) {
  filtered = getFilteredShots();
  if (resetIndex) curIdx = 0;
  if (curIdx > filtered.length) curIdx = filtered.length;
  if (viewMode === 'review') renderReview();
  else renderGrid();
}

function setMode(m) {
  viewMode = m;
  document.getElementById('review-wrap').style.display = (m === 'review') ? 'flex' : 'none';
  document.getElementById('grid-wrap').style.display = (m === 'grid') ? 'block' : 'none';
  document.getElementById('modeBtn').textContent = (m === 'review') ? 'Grid View' : 'Rapid Review';
  refresh(false);
}

function markCurrent(val) {
  if (viewMode !== 'review' || filtered.length === 0 || curIdx >= filtered.length) return;
  const s = filtered[curIdx];
  state.verdicts[s.id] = val;
  saveState();
  const stage = document.getElementById('stage');
  stage.classList.remove('flash-good', 'flash-bad');
  void stage.offsetWidth;
  stage.classList.add(val === 'good' ? 'flash-good' : 'flash-bad');
  setTimeout(() => stage.classList.remove('flash-good', 'flash-bad'), 140);
  if (curFilter === 'unreviewed' || curFilter === 'bad') {
    filtered = getFilteredShots();
    if (curIdx >= filtered.length) curIdx = filtered.length;
  } else {
    curIdx++;
  }
  renderReview();
}

function goPrev() { if (viewMode === 'review' && curIdx > 0) { curIdx--; renderReview(); } }
function skipNext() { if (viewMode === 'review' && curIdx < filtered.length) { curIdx++; renderReview(); } }

document.getElementById('rNote').addEventListener('input', (e) => {
  if (filtered[curIdx]) {
    state.notes[filtered[curIdx].id] = e.target.value;
    if (e.target.value.trim().length > 0) state.verdicts[filtered[curIdx].id] = 'bad';
    saveState();
    updateStats();
  }
});
document.getElementById('rNote').addEventListener('keydown', (e) => {
  if (e.key === 'Enter') { e.preventDefault(); e.target.blur(); markCurrent('bad'); }
  else if (e.key === 'Escape') { e.preventDefault(); e.target.blur(); }
});

document.getElementById('addCatBtn').onclick = () => {
  const name = prompt('New issue category name (e.g. "Z-Fighting", "Floating Tree"):');
  if (!name || !name.trim()) return;
  const clean = name.trim();
  if (!allCategories().includes(clean)) {
    state.customCats.push(clean);
    saveState();
    refresh(false);
  }
};

document.getElementById('btnBad').onclick = () => markCurrent('bad');
document.getElementById('btnGood').onclick = () => markCurrent('good');
document.getElementById('btnPrev').onclick = () => goPrev();
document.getElementById('btnSkip').onclick = () => skipNext();
document.getElementById('modeBtn').onclick = () => setMode(viewMode === 'review' ? 'grid' : 'review');

document.getElementById('resetBtn').onclick = () => {
  if (!confirm('Clear all saved Good/Bad marks, categories, and comments?')) return;
  state = { verdicts: {}, cats: {}, notes: {}, customCats: state.customCats };
  saveState();
  refresh(true);
};

document.querySelectorAll('button[data-f]').forEach(btn => {
  btn.onclick = () => {
    document.querySelectorAll('button[data-f]').forEach(b => b.classList.remove('active'));
    btn.classList.add('active');
    curFilter = btn.dataset.f;
    refresh(true);
  };
});

document.getElementById('copyBtn').onclick = () => {
  const txt = buildGroupedBadReport();
  navigator.clipboard.writeText(txt).then(() => {
    const b = document.getElementById('copyBtn');
    b.textContent = 'Copied Report!';
    setTimeout(() => updateStats(), 1400);
  });
};

document.addEventListener('keydown', (e) => {
  if (e.target && (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) return;
  if (e.key === 'ArrowRight') { e.preventDefault(); markCurrent('good'); }
  else if (e.key === 'ArrowLeft') { e.preventDefault(); markCurrent('bad'); }
  else if (e.key === 'Backspace' || e.key === 'z' || e.key === 'Z' || e.key === 'ArrowUp') { e.preventDefault(); goPrev(); }
  else if (e.key === 'ArrowDown') { e.preventDefault(); skipNext(); }
  else if (e.key === 'g' || e.key === 'G') { e.preventDefault(); setMode(viewMode === 'review' ? 'grid' : 'review'); }
  else if ((e.key === 'c' || e.key === 'C') && viewMode === 'review') { e.preventDefault(); document.getElementById('rNote').focus(); }
  else if (viewMode === 'review' && filtered[curIdx]) {
    const digit = parseInt(e.code.replace('Digit', ''), 10);
    const catsAll = allCategories();
    if (!isNaN(digit) && digit >= 1 && digit <= catsAll.length) {
      e.preventDefault();
      toggleCat(filtered[curIdx].id, catsAll[digit - 1], true);
      if (e.shiftKey) markCurrent('bad');
      else renderReview();
    }
  }
});

refresh(true);
</script>
</body>
</html>"""

	return (
		tpl
		.replace("__TITLE__", title)
		.replace("__STORE_KEY__", store_key)
		.replace("__FILTER_BUTTONS__", btn_html)
		.replace("__DEFAULT_CATS_JSON__", JSON.stringify(cats))
		.replace("__REPORT_JSON__", data_json)
	)
