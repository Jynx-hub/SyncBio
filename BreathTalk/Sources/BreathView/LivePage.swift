/// The live screen: one self-contained page (no CDN, no fonts to fetch, so it works with the venue Wi-Fi down).
/// It opens `/events`, draws the wave on a canvas at 60 fps, and shows the breaths, letters, words, suggestions,
/// signal quality and the phone and band. Sized in vw/vh for a 1080p projector; `f` toggles full screen.
///
/// Everything from the stream goes in through `textContent`, never as HTML.
public enum LivePage {
    public static let html = #"""
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>BreathTalk · live</title>
<style>
:root {
  --bg: #0a0e13; --panel: #121821; --line: #1f2935; --text: #eef3f8; --dim: #7f8b99;
  --dot: #38d6f5; --dash: #f7b733; --good: #3ddc84; --fair: #f7b733; --bad: #ff4d5e; --accent: #9b8cff;
}
* { box-sizing: border-box; }
html, body { margin: 0; height: 100%; background: var(--bg); color: var(--text);
  font-family: -apple-system, "SF Pro Display", "Helvetica Neue", Arial, sans-serif; overflow: hidden; }
body { display: flex; flex-direction: column; padding: 1.2vh 1.6vw; gap: 1.2vh; }
.dim { color: var(--dim); }

header { display: flex; align-items: center; gap: 1.2vw; flex-wrap: wrap; }
.brand { font-size: 2.2vw; font-weight: 800; letter-spacing: -0.02em; }
.label { font-size: 1.1vw; color: var(--dim); margin-right: auto; }
.chip { font-size: 1.05vw; padding: 0.5vh 0.9vw; border-radius: 0.6vw; background: var(--panel);
  border: 1px solid var(--line); white-space: nowrap; }
.chip b { font-weight: 700; }
.chip.ok { border-color: color-mix(in srgb, var(--good) 60%, transparent); }
.chip.warn { border-color: var(--fair); color: var(--fair); }
.chip.bad { border-color: var(--bad); color: var(--bad); }
.dotmark { display: inline-block; width: 0.7vw; height: 0.7vw; border-radius: 50%; margin-right: 0.4vw;
  background: var(--dim); vertical-align: middle; }
.ok .dotmark { background: var(--good); } .warn .dotmark { background: var(--fair); } .bad .dotmark { background: var(--bad); }

.banner { font-size: 1.6vw; font-weight: 700; padding: 1vh 1.2vw; border-radius: 0.7vw; display: none; }
.banner.show { display: block; }
.banner small { font-weight: 500; font-size: 1.15vw; margin-left: 1vw; opacity: 0.85; }
#bad { background: color-mix(in srgb, var(--bad) 22%, var(--bg)); border: 2px solid var(--bad); color: #ffd6da; }
#waiting { background: color-mix(in srgb, var(--fair) 16%, var(--bg)); border: 2px solid var(--fair); color: #ffe7b8; }
#settle { background: var(--panel); border: 1px solid var(--line); }
.bar { height: 0.8vh; background: var(--line); border-radius: 1vh; overflow: hidden; margin-top: 0.8vh; }
.bar > div { height: 100%; width: 0; background: var(--accent); transition: width 0.2s linear; }

#wavebox { position: relative; flex: none; height: 40vh; overflow: hidden; background: var(--panel); border: 1px solid var(--line); border-radius: 1vw; }
#wave { position: absolute; inset: 0; width: 100%; height: 100%; display: block; }
#waveMsg { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center;
  font-size: 1.8vw; color: var(--dim); pointer-events: none; }

main { flex: 1; display: grid; gap: 1.2vw; min-height: 0; }
main.morse { grid-template-columns: 1fr 1.6fr; grid-template-rows: 1fr auto; }
main.game { grid-template-columns: 1fr; }
.panel { background: var(--panel); border: 1px solid var(--line); border-radius: 1vw; padding: 1.4vh 1.4vw; min-height: 0; overflow: hidden; }
.caption { font-size: 0.95vw; text-transform: uppercase; letter-spacing: 0.12em; color: var(--dim); }

#symbols { font-size: 6vw; font-weight: 800; line-height: 1.1; min-height: 1.2em; letter-spacing: 0.08em; }
#symbols .dot { color: var(--dot); } #symbols .dash { color: var(--dash); }
#symbols .unsure { opacity: 0.55; } #symbols sup { font-size: 0.35em; color: var(--dim); }
#status { font-size: 1.5vw; margin-top: 0.4vh; }
#status.pending { color: var(--fair); }
#lastLetter { font-size: 1.3vw; color: var(--dim); margin-top: 0.6vh; min-height: 1.4em; }

#word { font-size: 7vw; font-weight: 800; line-height: 1; letter-spacing: 0.02em; min-height: 1em; word-break: break-all; }
#word::after { content: ""; display: inline-block; width: 0.07em; height: 0.85em; margin-left: 0.08em; vertical-align: -0.08em;
  background: var(--accent); animation: blink 1s steps(1) infinite; }
@keyframes blink { 50% { opacity: 0; } }
#phrase { font-size: 1.8vw; margin-top: 0.8vh; color: var(--fair); font-weight: 700; }
#sentence { font-size: 2.6vw; margin-top: 0.8vh; color: #cfd8e3; }

#suggestRow { grid-column: 1 / -1; display: flex; align-items: center; gap: 0.8vw; flex-wrap: wrap; }
.sugg { font-size: 1.7vw; padding: 0.7vh 1vw; border-radius: 0.7vw; background: var(--bg); border: 1px solid var(--line); }
.sugg.sel { border: 2px solid var(--accent); background: color-mix(in srgb, var(--accent) 18%, var(--bg)); }
.sugg small { font-size: 0.9vw; color: var(--dim); margin-left: 0.5vw; }
#hint { margin-left: auto; font-size: 1vw; color: var(--dim); }

#gamePanel { display: flex; flex-direction: column; gap: 0.8vh; }
#gameStatus { font-size: 1.5vw; }
#go { align-self: flex-start; font: inherit; font-size: 1.6vw; font-weight: 800; padding: 0.8vh 2.4vw; border-radius: 0.7vw;
  border: 2px solid var(--good); background: color-mix(in srgb, var(--good) 22%, var(--bg)); color: var(--text); cursor: pointer; }
#gameTarget { font-size: 1.5vw; color: var(--fair); }
.row { display: grid; grid-template-columns: 2vw 44vw 1fr 12vw; align-items: center; gap: 1.5vw; }
.row svg { width: 100%; height: 7vh; }
.row .word { font-size: 2.6vw; font-weight: 800; }
.row .pat { font-size: 1vw; color: var(--dim); }
.row.out { opacity: 0.25; }
.row .mark { font-size: 2vw; color: var(--fair); }
.row.lit { background: rgba(255, 200, 60, 0.14); border-radius: 1vw; box-shadow: inset 0 -0.5vh 0 0 rgba(255, 200, 60, 0.15); }
.row.lit .word { color: var(--fair); }
.row.reading { background: rgba(255, 200, 60, 0.32); border-radius: 1vw; }
.row.reading .word::after { content: " · reading…"; font-size: 1.4vw; font-weight: 600; color: var(--fair); }
#scanBar { height: 0.8vh; background: rgba(255, 255, 255, 0.08); border-radius: 0.4vh; overflow: hidden; }
#scanBar div { height: 100%; background: var(--fair); }
#gameSaid { font-size: 2.2vw; color: #cfd8e3; }

#ticker { font-size: 1vw; color: var(--dim); line-height: 1.45; height: 7.4em; overflow: hidden; font-family: ui-monospace, Menlo, monospace; }
#ticker .speak { color: var(--text); font-weight: 700; } #ticker .note { color: #9fb3c8; }

#toast { position: fixed; left: 50%; bottom: 12vh; transform: translate(-50%, 2vh); opacity: 0;
  font-size: 5vw; font-weight: 800; padding: 2vh 3vw; border-radius: 1.4vw; background: var(--accent); color: #0a0a14;
  box-shadow: 0 2vh 6vh rgba(0,0,0,0.5); transition: opacity 0.25s, transform 0.25s; pointer-events: none; max-width: 90vw; text-align: center; }
#toast.show { opacity: 1; transform: translate(-50%, 0); }
#finished { position: fixed; right: 1.6vw; bottom: 1.6vh; font-size: 1.1vw; background: var(--panel);
  border: 1px solid var(--line); border-radius: 0.6vw; padding: 0.8vh 1vw; display: none; }
#finished.show { display: block; }
</style>
</head>
<body>
<header>
  <div class="brand">BreathTalk</div>
  <div class="label" id="label">connecting…</div>
  <div id="chips" style="display:flex; gap:0.6vw; flex-wrap:wrap;"></div>
</header>
<div class="banner" id="bad"></div>
<div class="banner" id="waiting"></div>
<div class="banner" id="settle"><span id="settleText"></span><div class="bar"><div id="settleBar"></div></div></div>
<div id="wavebox"><canvas id="wave"></canvas><div id="waveMsg"></div></div>
<main id="main" class="morse">
  <section class="panel" id="symbolPanel">
    <div class="caption">Breaths now</div>
    <div id="symbols"></div>
    <div id="status">ready</div>
    <div class="bar"><div id="gapBar"></div></div>
    <div id="lastLetter"></div>
  </section>
  <section class="panel" id="wordPanel">
    <div class="caption">Word</div>
    <div id="word"></div>
    <div id="phrase"></div>
    <div id="sentence"></div>
  </section>
  <section class="panel" id="suggestRow"></section>
  <section class="panel" id="gamePanel" style="display:none">
    <div id="gameStatus"></div>
    <button id="go" type="button" style="display:none">Go</button>
    <div id="gameTarget"></div>
    <div id="rows"></div>
    <div id="gameSaid"></div>
  </section>
</main>
<div id="ticker"></div>
<div id="toast"></div>
<div id="finished"></div>
<script>
"use strict";
const $ = id => document.getElementById(id);
const el = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; return e; };
const fmt = (x, d = 1) => x == null ? "–" : Number(x).toFixed(d);

let meta = { label: "", source: "live", speed: 1 };
let S = null, trace = [], breaths = [], log = [];
let frameWall = 0, finished = null, online = false, lastLetter = null;
let gapMax = { key: null, value: 0 };
const SPAN = 30;

// Source seconds now: the last frame's time, moved on by wall time at the run's speed, for at most 0.3 s.
function nowT() {
  if (!S) return 0;
  if (finished) return S.t;
  return S.t + Math.min(0.3, (performance.now() - frameWall) / 1000 * meta.speed);
}

function setState(state) {
  S = state; frameWall = performance.now();
  render();
}

function trimTrace() {
  const last = trace.length ? trace[trace.length - 1][0] : 0;
  let cut = 0; while (cut < trace.length && trace[cut][0] < last - 40) cut++;
  if (cut) trace.splice(0, cut);
  const keep = (S ? S.t : last) - 90;
  breaths = breaths.filter(b => b.end >= keep);
}

function addLog(line) { log.push(line); if (log.length > 50) log.shift(); renderTicker(); }

let toastTimer = null;
function toast(text) {
  const t = $("toast"); t.textContent = "🔊 “" + text + "”"; t.classList.add("show");
  clearTimeout(toastTimer); toastTimer = setTimeout(() => t.classList.remove("show"), 4500);
}

function connect() {
  const es = new EventSource("/events");
  es.onopen = () => { online = true; renderChips(); };
  es.onerror = () => { online = false; renderChips(); };
  es.addEventListener("snapshot", e => {
    const d = JSON.parse(e.data);
    meta = { label: d.label, source: d.source, speed: d.speed || 1 };
    trace = d.trace || []; breaths = d.breaths || []; log = d.log || [];
    finished = d.finished || null;
    $("label").textContent = d.label;
    renderTicker(); renderFinished(); setState(d.state);
  });
  es.addEventListener("frame", e => {
    const d = JSON.parse(e.data);
    for (const p of d.trace) trace.push(p);
    trimTrace(); setState(d.state);
  });
  es.addEventListener("breath", e => { const d = JSON.parse(e.data); breaths.push(d); addLog({ t: d.t, kind: "breath", text: d.text }); });
  es.addEventListener("decoded", e => {
    const d = JSON.parse(e.data); addLog({ t: d.t, kind: "decoded", text: d.text });
    if (d.kind === "letter") lastLetter = d.letter;
  });
  es.addEventListener("game", e => { const d = JSON.parse(e.data); addLog({ t: d.t, kind: "game", text: d.text }); });
  es.addEventListener("speak", e => { const d = JSON.parse(e.data); addLog({ t: d.t, kind: "speak", text: "SPEAK “" + d.text + "”" }); toast(d.text); });
  es.addEventListener("signal", e => { const d = JSON.parse(e.data); addLog({ t: d.t, kind: "signal", text: "source → " + d.source }); });
  es.addEventListener("note", e => { const d = JSON.parse(e.data); addLog({ t: d.t, kind: "note", text: d.text }); });
  es.addEventListener("finish", e => { finished = JSON.parse(e.data); renderFinished(); });
}

// ---------- top bar and banners ----------
function chip(cls, html) { const c = el("div", "chip " + cls); c.append(el("span", "dotmark")); for (const part of html) c.append(part); return c; }
function b(text) { return el("b", null, text); }
function t(text) { return document.createTextNode(text); }

function renderChips() {
  const box = $("chips"); box.replaceChildren();
  if (!online) box.append(chip("bad", [b("Screen"), t(" reconnecting…")]));
  if (!S) return;
  const link = S.link, q = S.quality;
  if (meta.source === "live") {
    if (link && link.phoneConnected) box.append(chip("ok", [b("Phone"), t(" " + (link.device || "connected"))]));
    else box.append(chip("warn", [b("Phone"), t(" waiting" + (link && link.linkCode ? " · code " + link.linkCode : ""))]));
    const band = link && link.band;
    if (band) {
      let text = " " + band.band + (band.streaming ? " · streaming" : "");
      if (band.battery != null) text += " · " + band.battery + "%";
      const notWorn = band.worn === false;
      box.append(chip(notWorn ? "bad" : band.streaming ? "ok" : "warn", [b("Band"), t(text + (notWorn ? " · NOT WORN" : ""))]));
    } else {
      box.append(chip("warn", [b("Band"), t(" –")]));
    }
  } else {
    const speed = meta.speed !== 1 ? " ×" + meta.speed : "";
    box.append(chip("ok", [b(meta.source.toUpperCase()), t(speed)]));
  }
  if (meta.source !== "keys") {
    if (!S.hasBeats) box.append(chip("warn", [b("Data"), t(" none yet")]));
    else if (q.beatAgeSeconds != null && q.beatAgeSeconds > 5) box.append(chip("bad", [b("Data"), t(" no beats for " + Math.round(q.beatAgeSeconds) + " s")]));
    else box.append(chip("ok", [b("Data"), t(" receiving")]));
    const stale = q.beatAgeSeconds != null && q.beatAgeSeconds > 5;
    box.append(chip(S.heartRate && !stale ? "ok" : "", [b("HR"), t(" " + (S.heartRate ? Math.round(S.heartRate) + " bpm" : "–") + (S.activeSignal ? " · " + S.activeSignal : ""))]));
    const cls = q.level === "good" ? "ok" : q.level === "fair" ? "warn" : q.level === "bad" ? "bad" : "";
    const score = q.score != null ? " " + q.score : "";
    const snr = q.snrDb != null ? " · " + fmt(q.snrDb) + " dB" : q.snrUnknown ? " · SNR unknown" : "";
    box.append(chip(cls, [b("Signal"), t(score + " " + q.level + snr)]));
  }
}

function renderBanners() {
  const q = S.quality, link = S.link;
  const bad = $("bad");
  const sig = S.signal;
  const pct = x => x != null ? Math.round(x * 100) + "%" : "–";
  if (sig && sig.state === "holding" && meta.source !== "keys") {
    // The signal checks hold breaths back: say why, and what was dropped.
    bad.replaceChildren(t("Weak signal, adjust the band"),
      el("small", null, "beat coverage " + pct(sig.coverage) + " over 10 s · " + sig.heldBreaths + " breath" + (sig.heldBreaths === 1 ? "" : "s") + " held back"));
    bad.classList.add("show");
  } else if (q.bad && meta.source !== "keys") {
    let why = "";
    if (q.beatAgeSeconds != null && q.beatAgeSeconds > 5) why = "no heartbeats for " + Math.round(q.beatAgeSeconds) + " s";
    else if (q.snrDb != null) why = "SNR " + fmt(q.snrDb) + " dB";
    bad.replaceChildren(t("Bad signal: check the band's fit"), el("small", null, why));
    bad.classList.add("show");
  } else bad.classList.remove("show");

  const waiting = $("waiting");
  if (meta.source === "live" && link && !link.phoneConnected) {
    const parts = [];
    if (link.linkCode) parts.push("link code " + link.linkCode);
    if (link.addressHint) parts.push("not found? type " + link.addressHint + " into the app");
    waiting.replaceChildren(t("Waiting for the iPhone bridge"), el("small", null, parts.join(" · ")));
    waiting.classList.add("show");
  } else waiting.classList.remove("show");

  const settle = $("settle");
  if (S.settling && sig && sig.state === "waitingForSteadyBeats") {
    $("settleText").textContent = "Adjust the band: waiting for steady beats (coverage " + pct(sig.coverage) + " over 10 s)";
    $("settleBar").style.width = "0%";
    settle.classList.add("show");
  } else if (S.settling) {
    $("settleText").textContent = "Settling: breathe normally " + Math.floor(S.settleProgress * S.settleSeconds) + " / " + Math.round(S.settleSeconds) + " s"
      + (sig && sig.settleRestarts ? " · noisy, warming up again (" + sig.settleRestarts + ")" : "");
    $("settleBar").style.width = (100 * S.settleProgress).toFixed(1) + "%";
    settle.classList.add("show");
  } else settle.classList.remove("show");
}

// ---------- Morse ----------
function renderMorse() {
  const sym = $("symbols"); sym.replaceChildren();
  for (const s of S.symbols) {
    const span = el("span", s.kind + (s.uncertain ? " unsure" : ""), s.kind === "dot" ? "•" : "—");
    if (s.uncertain) span.append(el("sup", null, "?"));
    sym.append(span);
  }
  const status = $("status");
  let text = S.pending ? "breathing in…" + (S.inhaleSeconds != null ? " " + fmt(S.inhaleSeconds) + " s" : "") : "ready";
  let gap = null, key = null;
  if (S.letterGapRemaining != null) { gap = S.letterGapRemaining; key = "letter"; text += " · letter closes in " + fmt(gap) + " s"; }
  else if (S.wordGapRemaining != null && S.word) { gap = S.wordGapRemaining; key = "word"; text += " · word ends in " + fmt(gap) + " s"; }
  status.textContent = text; status.className = S.pending ? "pending" : "";
  if (key !== gapMax.key || gap > gapMax.value) gapMax = { key, value: gap || 0 };
  $("gapBar").style.width = gap != null && gapMax.value > 0 ? (100 * gap / gapMax.value).toFixed(1) + "%" : "0";
  $("lastLetter").textContent = lastLetter ? "last letter: " + lastLetter : "";

  $("word").textContent = S.word;
  $("sentence").textContent = S.sentence.join(" ");
  const within = S.phrase ? Math.floor(S.phrase.breatheWithin) : 0;
  $("phrase").textContent = S.phrase ? (S.phrase.shortcut || "") + " → “" + S.phrase.text + "” in " + Math.ceil(S.phrase.remaining) + " s · "
    + (within > 0 ? "breathe within " + within + " s to keep spelling" : "stay still") : "";

  const row = $("suggestRow"); row.replaceChildren(el("span", "caption", "Next"));
  S.suggestions.forEach((s, i) => {
    const c = el("span", "sugg" + (i === S.selected ? " sel" : ""), s.isPhrase ? "“" + s.text + "”" : s.text);
    c.append(el("small", null, "saves " + s.breathsSaved));
    row.append(c);
  });
  if (!S.suggestions.length) row.append(el("span", "dim", "–"));
  row.append(el("span", null, "..-- accept · ---. next · .-.- speak · ---- undo")); row.lastChild.id = "hint";
}

// ---------- wave game ----------
const LEAD = 30, GAP = 30, W = { dot: 60, dash: 170 }, BASE = 52, HIGH = 10;
function lineGeometry(pattern) {
  let x = LEAD; const hills = [];
  for (const k of pattern) { hills.push({ start: x, width: W[k] }); x += W[k] + GAP; }
  return { hills, width: x };
}
function hillPath(g) {
  let d = "M0 " + BASE;
  for (const h of g.hills) {
    d += " L" + h.start + " " + BASE;
    d += " C" + (h.start + h.width * 0.3) + " " + BASE + " " + (h.start + h.width * 0.2) + " " + HIGH + " " + (h.start + h.width / 2) + " " + HIGH;
    d += " C" + (h.start + h.width * 0.8) + " " + HIGH + " " + (h.start + h.width * 0.7) + " " + BASE + " " + (h.start + h.width) + " " + BASE;
  }
  return d + " L" + g.width + " " + BASE;
}
function ballPoint(ball, g, pattern) {
  if (ball.segment >= g.hills.length) return { x: g.width - 8, y: BASE };
  const h = g.hills[ball.segment];
  if (ball.forming == null) return { x: h.start - 8, y: BASE };
  const typical = pattern[ball.segment] === "dot" ? 2.5 : 6;
  const p = Math.min(1, Math.max(0, ball.forming / typical));
  return { x: h.start + p * h.width, y: BASE - (BASE - HIGH) * Math.sin(Math.PI * p) };
}
function renderGame() {
  const g = S.game;
  let status = S.pending ? "breathing in…" : "ready";
  if (S.signal && S.signal.state === "holding") status = "weak signal: the words wait until the signal is back";
  else if (S.settling) status = "settling: the words wait until breaths can be found";
  else if (g.lit != null) {
    const label = g.confirm ? g.confirm[g.lit] : g.choices[g.lit] ? g.choices[g.lit].text : "";
    status = g.reading != null && g.choices[g.reading] ? "reading… “" + g.choices[g.reading].text + "”"
      : S.pending ? "holding while your breath shows…"
      : "breathe now to pick “" + label + "”" + (g.litRemaining != null ? " · next in " + Math.ceil(g.litRemaining) + " s" : "");
  }
  else if (g.stepRemaining != null) status += " · next breath within " + Math.ceil(g.stepRemaining) + " s, or the ball goes back";
  else if (g.refreshRemaining != null) status += " · new words in " + Math.ceil(g.refreshRemaining) + " s";
  $("gameStatus").textContent = status;
  $("go").style.display = g.started === false ? "" : "none";
  if (g.challenge) {
    const target = g.target != null && g.choices[g.target] ? "breathe “" + g.choices[g.target].text + "”" : "–";
    const s = g.score;
    let tally = s.hits + "/" + (s.hits + s.misses) + " hit · streak " + s.streak + " (best " + s.bestStreak + ")";
    if (s.secondsPerWord != null) tally += " · " + Math.round(s.secondsPerWord) + " s a word";
    $("gameTarget").textContent = "▸ " + target + "    " + tally;
  } else $("gameTarget").textContent = "";

  const rows = $("rows"); rows.replaceChildren();
  if (g.lit != null && g.dwell) {
    const bar = el("div", "", ""); bar.id = "scanBar";
    const fill = el("div", "", ""); fill.style.width = Math.round(100 * (1 - (g.litRemaining ?? 0) / g.dwell)) + "%";
    bar.append(fill); rows.append(bar);
  }
  if (g.confirm && g.lit != null) {
    // Scan mode, the ball reached a reply: Say it or Back.
    g.confirm.forEach((label, i) => {
      const row = el("div", "row" + (i === g.lit ? " lit" : " out"));
      row.append(el("span", "mark", i === g.lit ? "▶" : ""), el("span", "", ""), el("span", "word", label), el("span", "pat", ""));
      rows.append(row);
    });
    $("gameSaid").textContent = S.sentence.length ? "said: " + S.sentence.join(" · ") : "";
    return;
  }
  if (!g.choices.length) rows.append(el("div", "dim", "dealing words…"));
  const geoms = g.choices.map(c => lineGeometry(c.pattern));
  const width = Math.max(1, ...geoms.map(x => x.width));
  g.choices.forEach((c, i) => {
    const live = g.remaining.includes(i);
    const row = el("div", "row" + (live ? "" : " out") + (i === g.lit ? " lit" : "") + (i === g.reading ? " reading" : ""));
    row.append(el("span", "mark", i === g.lit ? "▶" : i === g.target ? "▸" : ""));
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("viewBox", "0 0 " + width + " 62"); svg.setAttribute("preserveAspectRatio", "xMinYMid meet");
    const path = document.createElementNS(svg.namespaceURI, "path");
    path.setAttribute("d", hillPath(geoms[i])); path.setAttribute("fill", "none");
    path.setAttribute("stroke", live ? "#3ddc84" : "#7f8b99"); path.setAttribute("stroke-width", "4"); path.setAttribute("stroke-linecap", "round");
    svg.append(path);
    const leaningAway = g.ball.leaning && g.ball.segment < c.pattern.length && c.pattern[g.ball.segment] !== g.ball.leaning;
    if (live && !leaningAway) {
      const p = ballPoint(g.ball, geoms[i], c.pattern);
      const ball = document.createElementNS(svg.namespaceURI, "circle");
      ball.setAttribute("cx", p.x); ball.setAttribute("cy", p.y - 6); ball.setAttribute("r", 8); ball.setAttribute("fill", "#eef3f8");
      svg.append(ball);
    }
    row.append(svg, el("span", "word", c.isPhrase ? "“" + c.text + "”" : c.text),
               el("span", "pat", c.pattern.map(k => k === "dot" ? "short" : "long").join(" · ")));
    rows.append(row);
  });
  $("gameSaid").textContent = S.sentence.length ? "said: " + S.sentence.join(" · ") : "";
}

function renderTicker() {
  const box = $("ticker"); box.replaceChildren();
  for (const line of log.slice(-5).reverse()) {
    const div = el("div", line.kind, "[" + fmt(line.t, 1).padStart(6) + "s] " + line.text);
    box.append(div);
  }
}
function renderFinished() {
  const f = $("finished");
  if (!finished) { f.classList.remove("show"); return; }
  f.textContent = "Run finished · spoken: " + (finished.spoken.length ? finished.spoken.map(s => "“" + s + "”").join(", ") : "nothing");
  f.classList.add("show");
}

function render() {
  if (!S) return;
  renderChips(); renderBanners();
  const game = S.mode === "game";
  $("main").className = game ? "game" : "morse";
  for (const id of ["symbolPanel", "wordPanel", "suggestRow"]) $(id).style.display = game ? "none" : "";
  $("gamePanel").style.display = game ? "" : "none";
  if (game && S.game) renderGame(); else renderMorse();
}

// ---------- the wave ----------
const canvas = $("wave"), ctx = canvas.getContext("2d");
function draw() {
  requestAnimationFrame(draw);
  const dpr = window.devicePixelRatio || 1, w = canvas.clientWidth, h = canvas.clientHeight;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) { canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr); }
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, w, h);
  const msg = $("waveMsg");
  if (!S) { msg.textContent = "connecting…"; return; }
  const end = nowT(), start = end - SPAN;
  const visible = trace.filter(p => p[0] >= start - 1);
  const high = S.thresholdHigh, low = S.thresholdLow;
  let top = Math.max(6, (high || 4) * 1.8), bottom = -Math.max(3, (high || 4) * 0.7);
  for (const p of visible) { top = Math.max(top, p[1] * 1.1); bottom = Math.min(bottom, p[1] * 1.1); }
  const padTop = h * 0.2, padBottom = h * 0.08;
  const x = tt => (tt - start) / SPAN * w;
  const y = v => padTop + (top - v) / (top - bottom) * (h - padTop - padBottom);

  if (!visible.length && !breaths.length) {
    msg.textContent = meta.source === "keys" ? "hold space to inhale: 1–2 s short, 5–6 s long"
      : meta.source === "live" ? "waiting for heartbeats: open the Bridge app, pair the band, tap Start" : "waiting for heartbeat data…";
  } else msg.textContent = "";

  // Seconds grid.
  ctx.strokeStyle = "#1a2330"; ctx.lineWidth = 1; ctx.fillStyle = "#4a5666"; ctx.font = (h * 0.045) + "px -apple-system, sans-serif";
  for (let s = Math.max(0, Math.ceil(start / 5) * 5); s <= end; s += 5) { ctx.beginPath(); ctx.moveTo(x(s), padTop * 0.8); ctx.lineTo(x(s), h); ctx.stroke(); ctx.fillText(s + "s", x(s) + 4, h - 6); }

  // Breaths: shaded over their span, a big dot or dash above.
  for (const br of breaths) {
    if (br.end < start || br.start > end) continue;
    const color = br.kind === "dot" ? "56,214,245" : "247,183,51";
    const x0 = x(br.start), x1 = Math.max(x(br.end), x0 + 3);
    ctx.fillStyle = "rgba(" + color + ",0.16)"; ctx.fillRect(x0, padTop * 0.85, x1 - x0, h - padTop * 0.85);
    if (br.uncertain) {
      ctx.save(); ctx.beginPath(); ctx.rect(x0, padTop * 0.85, x1 - x0, h - padTop * 0.85); ctx.clip();
      ctx.strokeStyle = "rgba(" + color + ",0.35)"; ctx.lineWidth = 2;
      for (let k = x0 - h; k < x1; k += 14) { ctx.beginPath(); ctx.moveTo(k, h); ctx.lineTo(k + h, 0); ctx.stroke(); }
      ctx.restore();
    }
    // A breath read from a patchy stretch of beats (confidence under 0.5) is drawn dim.
    const weak = br.confidence != null && br.confidence < 0.5;
    ctx.fillStyle = "rgba(" + color + "," + (weak ? 0.4 : 1) + ")"; ctx.textAlign = "center"; ctx.textBaseline = "middle";
    ctx.font = "800 " + (padTop * 0.9) + "px -apple-system, sans-serif";
    const markX = Math.min(w - padTop * 0.6, Math.max(padTop * 0.6, (x0 + x1) / 2));
    ctx.fillText((br.kind === "dot" ? "•" : "—") + (br.uncertain ? "?" : ""), markX, padTop * 0.45);
    if (br.confidence != null) {
      ctx.font = (padTop * 0.3) + "px -apple-system, sans-serif";
      ctx.fillText(Math.round(br.confidence * 100) + "%", markX, padTop * 0.95);
    }
    ctx.textAlign = "start"; ctx.textBaseline = "alphabetic";
  }

  // A breath forming now.
  if (S.pending && S.inhaleSeconds != null) {
    const x0 = x(S.t - S.inhaleSeconds), x1 = x(end);
    ctx.fillStyle = "rgba(238,243,248,0.08)"; ctx.fillRect(x0, padTop * 0.85, x1 - x0, h - padTop * 0.85);
    ctx.fillStyle = "#f7b733"; ctx.font = "700 " + (h * 0.06) + "px -apple-system, sans-serif";
    const label = "breathing in… " + fmt(S.inhaleSeconds) + " s";
    ctx.fillText(label, Math.max(8, Math.min(x0 + 6, w - ctx.measureText(label).width - 12)), padTop * 0.95 + h * 0.05);
  }

  // Thresholds.
  const hline = (v, dash, color, label) => {
    if (v == null) return;
    ctx.setLineDash(dash); ctx.strokeStyle = color; ctx.lineWidth = 2;
    ctx.beginPath(); ctx.moveTo(0, y(v)); ctx.lineTo(w, y(v)); ctx.stroke(); ctx.setLineDash([]);
    ctx.fillStyle = color; ctx.font = (h * 0.04) + "px -apple-system, sans-serif"; ctx.fillText(label, 8, y(v) - 5);
  };
  ctx.strokeStyle = "#2a3644"; ctx.lineWidth = 1; ctx.beginPath(); ctx.moveTo(0, y(0)); ctx.lineTo(w, y(0)); ctx.stroke();
  hline(high, [12, 8], "rgba(255,77,94,0.8)", "breath threshold");
  hline(low, [3, 6], "rgba(247,183,51,0.7)", "");

  // The wave.
  if (visible.length > 1) {
    const grad = ctx.createLinearGradient(0, padTop, 0, h);
    grad.addColorStop(0, "rgba(155,140,255,0.35)"); grad.addColorStop(1, "rgba(155,140,255,0)");
    ctx.beginPath(); ctx.moveTo(x(visible[0][0]), y(visible[0][1]));
    for (const p of visible) ctx.lineTo(x(p[0]), y(p[1]));
    ctx.lineWidth = 3.5; ctx.strokeStyle = "#c9c1ff"; ctx.lineJoin = "round"; ctx.stroke();
    ctx.lineTo(x(visible[visible.length - 1][0]), y(bottom)); ctx.lineTo(x(visible[0][0]), y(bottom)); ctx.closePath();
    ctx.fillStyle = grad; ctx.fill();
  }
}

// Go: starts the game without a deep breath, as Enter does in the terminal.
function go() { fetch("/go", { method: "POST" }).catch(() => {}); }
$("go").addEventListener("click", go);
document.addEventListener("keydown", e => {
  if (e.key === "Enter" && S && S.game && S.game.started === false) { e.preventDefault(); go(); }
  if (e.key === "f") { if (document.fullscreenElement) document.exitFullscreen(); else document.documentElement.requestFullscreen(); }
});
connect();
requestAnimationFrame(draw);
</script>
</body>
</html>
"""#
}
