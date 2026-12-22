"use strict";

const STYLES = {
  A: { name: "A - Gold Classic", note: "Today's look, polished: left sidebar, gold on charcoal" },
  B: { name: "B - Arcane Glass", note: "Modern: top tabs, translucent cards, blue glow" },
  C: { name: "C - Ember Compact", note: "Dense dashboard: icon rail, tables, side summary" },
  D: { name: "D - Parchment Scroll", note: "Lore feel: light parchment, serif, top tabs" },
};
const LAYOUT = { A: "side", B: "top", C: "rail", D: "top" };
const PAGES = [
  { id: "advisor", label: "Advisor", ic: "\u2726" },
  { id: "character", label: "Character", ic: "\u263A" },
  { id: "gear", label: "Gear", ic: "\u26E8" },
  { id: "skills", label: "Skills", ic: "\u26A1" },
  { id: "champion", label: "Champion", ic: "\u2605" },
  { id: "advice", label: "AI Advice", ic: "\u270E" },
  { id: "compare", label: "Compare", ic: "\u21C4" },
];

/* ---------- mock data ---------- */
const GOALS = [["\u2694", "Max damage", "Top DPS"], ["\u26E8", "Tank", "Hold the line"], ["\u271A", "Healer", "Keep everyone up"], ["\u2694", "PvP", "Cyrodiil & BGs"], ["\u2696", "Balanced", "Solo friendly"]];
const CONTENT = ["Trials", "Dungeons", "Overland", "Arenas", "Cyrodiil", "Battlegrounds"];
const LEVELS = [["Tweaks", "Skills & CP only"], ["Moderate", "Sets may change"], ["Full rework", "Anything goes"]];
const STATS = [
  ["Max Health", "28,410", "hp", 71], ["Max Magicka", "14,230", "mg", 55], ["Max Stamina", "36,870", "st", 88],
  ["Weapon Damage", "2,914", "", 0], ["Spell Damage", "2,420", "", 0], ["Weapon Critical", "48.2%", "", 0],
  ["Spell Critical", "41.0%", "", 0], ["Penetration", "13,440", "", 0], ["Physical Resist", "17,860", "", 0], ["Spell Resist", "16,990", "", 0],
];
const SETS = [["Pillar of Nirn", 5, "Mighty monster set"], ["Kinras's Wrath", 3, "Weapon damage stacks"], ["Powerful Assault", 2, "Group buff"]];
const GEAR = [
  ["Head", "Pillar of Nirn", "Legendary", "#f0a830"], ["Shoulders", "Pillar of Nirn", "Legendary", "#f0a830"], ["Chest", "Kinras's Wrath", "Epic", "#b25cf0"],
  ["Hands", "Pillar of Nirn", "Legendary", "#f0a830"], ["Waist", "Kinras's Wrath", "Epic", "#b25cf0"], ["Legs", "Pillar of Nirn", "Legendary", "#f0a830"],
  ["Feet", "Kinras's Wrath", "Epic", "#b25cf0"], ["Neck", "Powerful Assault", "Epic", "#b25cf0"], ["Ring 1", "Powerful Assault", "Epic", "#b25cf0"],
  ["Ring 2", "Plain Ring", "Superior", "#4a9bff"], ["Main hand", "Inferno Staff", "Legendary", "#f0a830"], ["Off hand", "Inferno Staff", "Legendary", "#f0a830"],
];
const FRONT = [["\u2739", "Molten Whip"], ["\u2736", "Barbed Trap"], ["\u2735", "Flames of Oblivion"], ["\u2756", "Standard of Might"], ["\u2741", "Lava Whip"], ["\u2742", "Ultimate: Magma Armor", true]];
const BACK = [["\u2739", "Cephaliarch's Flail"], ["\u2736", "Engulfing Flames"], ["\u2735", "Shooting Star"], ["\u2756", "Empty"], ["\u2741", "Empty"], ["\u2742", "Ultimate: Meteor", true]];
const LINES = [["Ardent Flame", "Rank 12", 80], ["Draconic Power", "Rank 9", 62], ["Earthen Heart", "Rank 7", 48], ["Fighters Guild", "Rank 10", 70], ["Psijic Order", "Rank 4", 28]];
const CP = {
  Warfare: ["#e5a43a", [["Backstabber", 20], ["Exploiter", 50], ["Fighting Finesse", 75], ["Thaumaturge", 30]]],
  Fitness: ["#d9534f", [["Bastion", 40], ["Defiance", 60], ["Resilience", 90], ["Sprinter", 10]]],
  Craft: ["#4aa8e8", [["Meticulous Disassembly", 15], ["Steed's Blessing", 20], ["Treasure Hunter", 10], ["Gifted Rider", 5]]],
};
const ADVICE = [
  ["skills", "high", "Swap Molten Whip for Lava Whip", "Molten Whip", "Lava Whip", "Lava Whip is the stronger single-target DoT in your rotation and scales with Weapon Damage.", true],
  ["sets", "high", "Replace Kinras's Wrath with Mother's Sorrow", "Kinras's Wrath", "Mother's Sorrow", "You are already close to the critical cap; penetration matters more for trial bosses.", false],
  ["champion", "medium", "Slot Fighting Finesse in Warfare", "Backstabber", "Fighting Finesse", "Fighting Finesse adds crit damage against bosses.", false],
  ["attributes", "low", "Move 6 points from Health to Stamina", "36 / 24 / 12", "30 / 24 / 18", "Your rotation is stamina-heavy and you have a healthy mana pool.", false],
];
const COMPARE = [
  ["Max Health", "28,410", "28,410", "27,900", "-510", "-1.8%"], ["Max Stamina", "36,870", "36,870", "39,200", "+2,330", "+6.3%"],
  ["Weapon Damage", "2,914", "2,914", "3,150", "+236", "+8.1%"], ["Weapon Critical", "48.2%", "48.2%", "51.0%", "+2.8", "+5.8%"],
  ["Penetration", "13,440", "13,440", "17,100", "+3,660", "+27%"], ["Physical Resist", "17,860", "17,860", "17,860", "0", "0%"],
];
const CHANGES = [["Molten Whip", "Lava Whip", "applied"], ["Kinras's Wrath", "Mother's Sorrow", "todo"], ["Backstabber", "Fighting Finesse", "detected"], ["36/24/12", "30/24/18", "todo"]];

/* ---------- html helpers ---------- */
const sec = (t, sub, n) => `<div class="sec">${n ? `<span class="num">${n}</span>` : ""}<h4>${t}</h4>${sub ? `<small>${sub}</small>` : ""}</div>`;
const chip = (t, on) => `<span class="chip${on ? " on" : ""}">${t}</span>`;
const btn = (t, cls = "") => `<span class="btn ${cls}">${t}</span>`;
const bar = (cls, pct) => `<div class="bar"><i class="${cls}" style="width:${pct}%"></i></div>`;
const sevColor = (p) => ({ high: "bad", medium: "warn", low: "info" }[p]);
const statusPill = (s) => ({ applied: `<span class="pill ok">Applied</span>`, detected: `<span class="pill info">Detected in game</span>`, todo: `<span class="pill warn">To do</span>` }[s]);

/* ---------- pages (v = style letter) ---------- */
function advisor(v) {
  const conn = `<div class="card row"><div class="ico">\u2726</div><div class="grow"><b>Connected to Anthropic</b><div class="muted small">Model: claude-sonnet - companion running</div></div><span class="pill ok">Ready</span></div>`;
  const goals = (cols) => `<div class="${cols}">${GOALS.map((g, i) => `<div class="card card-goal${i === 0 ? " active" : ""}"><div class="ico">${g[0]}</div><b>${g[1]}</b><span class="muted small">${g[2]}</span></div>`).join("")}</div>`;
  const content = `<div class="chips">${CONTENT.map((c, i) => chip(c, i === 0)).join("")}</div>`;
  const levels = `<div class="g3">${LEVELS.map((l, i) => `<div class="card${i === 1 ? " active" : ""}"><b>${l[0]}</b><div class="muted small">${l[1]}</div></div>`).join("")}</div>`;
  if (v === "B") {
    const steps = ["Connect", "Goal", "Content", "Change", "Analyze"];
    return `<div class="progress" style="margin-bottom:12px">${steps.map((s, i) => `<div class="step-ball ${i <= 3 ? "on" : ""}">${i + 1}</div>${i < 4 ? `<div class="step-line ${i < 3 ? "on" : ""}"></div>` : ""}`).join("")}</div>
      ${conn}${sec("What should your build excel at?")}${goals("g5")}${sec("Where will you play?")}${content}
      ${sec("How much can change?")}${levels}
      <div class="row" style="margin-top:14px;justify-content:space-between"><span class="muted small">Your gear, sets, skills, CP and stats are sent to your own AI account.</span>${btn("\u2726 Analyze my build", "big")}</div>`;
  }
  if (v === "C") {
    return `<div class="rowtop"><div class="grow col">${conn}${sec("Goal")}<div class="chips">${GOALS.map((g, i) => chip(g[0] + " " + g[1], i === 0)).join("")}</div>
      ${sec("Content")}${content}${sec("Change level")}<div class="chips">${LEVELS.map((l, i) => chip(l[0], i === 1)).join("")}</div></div>
      <div class="side-panel"><div class="stat-tile"><span>Summary</span><b style="font-size:15px">Max damage - Trials</b><div class="muted small">Change level: Moderate</div></div>
      <div class="stat-tile"><span>Last analysis</span><b style="font-size:15px">2 h ago</b><div class="muted small">4 suggestions, 1 applied</div></div>
      ${btn("\u2726 Analyze", "big")}${btn("Review my build", "sec2")}<div class="hint">UI reloads for a few seconds.</div></div></div>`;
  }
  // A and D: numbered step headers
  return `${sec("Connect your AI", "Ready", 1)}${conn}${sec("Choose your goal", "What should your build excel at?", 2)}${goals("g5")}
    ${sec("Where will you play?", "Content changes the best choices", 3)}${content}${sec("How much can change?", "The AI will respect this strictly", 4)}${levels}
    ${sec("Analyze", "", 5)}<div class="card active row"><div class="ico">\u2694</div><div class="grow"><b>Max damage build for Trials</b><div class="muted small">Change level: Moderate</div></div>${btn("Analyze my build")}${btn("Review", "sec2")}</div>`;
}

function character(v) {
  const resources = STATS.slice(0, 3).map((s) => `<div class="card"><div class="row"><b class="grow">${s[0]}</b><span>${s[1]}</span></div>${bar(s[2], s[3])}</div>`).join("");
  const others = STATS.slice(3);
  const hero = `<div class="card row"><div class="ico lg">\u2694</div><div class="grow"><b style="font-size:18px">Vaeril the Ashen</b><div class="muted small">Dragonknight - Redguard - Level 50 - CP 810</div></div><div class="col" style="text-align:right"><span class="small muted">Mundus</span><b class="accent">The Shadow</b></div></div>`;
  const attrs = `<div class="g3">${[["Health", "hp", 36], ["Magicka", "mg", 12], ["Stamina", "st", 24]].map((a) => `<div class="card"><div class="row"><b class="grow">${a[0]}</b><span>${a[2]}</span></div>${bar(a[1], a[2] * 2.5)}</div>`).join("")}</div>`;
  const buffs = `<div class="chips">${["Mundus: The Shadow", "Food: Garlic-Fried Fish", "Potion: Essence of Spell Power", "Passive: Elf Bane"].map((b) => chip(b)).join("")}</div>`;
  if (v === "B" || v === "C") {
    return `${hero}${sec("Combat stats", "Hover for details")}<div class="${v === "B" ? "g3" : "g5"}">${STATS.map((s) => `<div class="stat-tile"><span>${s[0]}</span><b>${s[1]}</b></div>`).join("")}</div>${sec("Attributes")}${attrs}${sec("Buffs")}${buffs}`;
  }
  return `${hero}${sec("Attributes", "No unspent points")}${attrs}${sec("Combat stats", "Hover for details")}<div class="col">${resources}</div>
    <table class="t" style="margin-top:8px">${others.map((s) => `<tr><td>${s[0]}</td><td class="n">${s[1]}</td></tr>`).join("")}</table>${sec("Long-lasting buffs")}${buffs}`;
}

function gear(v) {
  const sets = SETS.map((s) => `<div class="card row"><div class="ico">\u26E8</div><div class="grow"><b>${s[0]}</b><div class="muted small">${s[2]}</div></div><span class="pill ${s[1] >= 5 ? "ok" : "info"}">${s[1]} pieces</span></div>`).join("");
  if (v === "B" || v === "D") {
    return `${sec("Sets", "3 equipped")}<div class="g3">${SETS.map((s) => `<div class="card"><b>${s[0]}</b><div class="muted small">${s[2]}</div><div style="margin-top:6px"><span class="pill ok">${s[1]} pieces</span></div></div>`).join("")}</div>
      ${sec("Equipped items", "Hover an item for its tooltip")}<div class="g4">${GEAR.map((g) => `<div class="card row" style="padding:8px"><div class="ico sm" style="border-color:${g[3]};color:${g[3]}">\u25C6</div><div class="grow"><div class="small muted">${g[0]}</div><div class="small" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${g[1]}</div></div></div>`).join("")}</div>`;
  }
  if (v === "C") {
    return `<div class="rowtop"><div class="grow">${sec("Equipped items")}<table class="t"><tr><th>Slot</th><th>Set</th><th>Quality</th></tr>${GEAR.map((g) => `<tr><td>${g[0]}</td><td>${g[1]}</td><td style="color:${g[3]}">${g[2]}</td></tr>`).join("")}</table></div>
      <div class="side-panel">${sec("Sets")}${SETS.map((s) => `<div class="stat-tile"><span>${s[1]} / 5 pieces</span><b style="font-size:15px">${s[0]}</b></div>`).join("")}</div></div>`;
  }
  return `${sec("Sets", "3 equipped")}<div class="col">${sets}</div>${sec("Equipped items", "Hover an item for its tooltip")}<div class="g2">${GEAR.map((g) => `<div class="card row" style="padding:6px 10px"><div class="ico sm" style="border-color:${g[3]};color:${g[3]}">\u25C6</div><div class="grow"><b class="small">${g[1]}</b><div class="small muted">${g[0]} - ${g[2]}</div></div></div>`).join("")}</div>`;
}

function skillBar(title, arr, v) {
  return `<div class="card"><div class="row" style="margin-bottom:8px"><b class="grow">${title}</b><span class="muted small">${v === "C" ? "Slots 1-5 + R" : "5 skills + ultimate"}</span></div>
    <div class="g5" style="grid-template-columns:repeat(6,1fr)">${arr.map((s) => `<div class="skill${s[2] ? " ult" : ""}"><div class="ico" style="${s[1] === "Empty" ? "opacity:.35" : ""}">${s[0]}</div>${s[1].replace("Ultimate: ", "")}</div>`).join("")}</div></div>`;
}
function skills(v) {
  const lines = LINES.map((l) => `<div class="card"><div class="row"><b class="grow">${l[0]}</b><span class="muted small">${l[1]}</span></div>${bar("", l[2])}</div>`).join("");
  if (v === "C") {
    return `<div class="g2">${skillBar("Front bar", FRONT, v)}${skillBar("Back bar", BACK, v)}</div>${sec("Skill lines & passives")}<table class="t"><tr><th>Line</th><th>Rank</th><th>Progress</th></tr>${LINES.map((l) => `<tr><td>${l[0]}</td><td>${l[1]}</td><td style="width:40%">${bar("", l[2])}</td></tr>`).join("")}</table>`;
  }
  if (v === "B") {
    return `${sec("Action bars", "Hover a skill for details")}<div class="col">${skillBar("Front bar", FRONT, v)}${skillBar("Back bar", BACK, v)}</div>${sec("Skill lines")}<div class="g3">${lines}</div>`;
  }
  return `${sec("Action bars", "Hover a skill for details")}<div class="col">${skillBar("Front bar", FRONT, v)}${skillBar("Back bar", BACK, v)}</div>${sec("Skill lines & passives", "Only lines with purchased skills")}<div class="col">${lines}</div>`;
}

function champion(v) {
  const tree = (name) => { const [color, stars] = CP[name]; return `<div class="card" style="border-top:3px solid ${color}"><div class="row" style="margin-bottom:6px"><b class="grow" style="color:${color}">${name}</b><span class="muted small">${stars.reduce((a, s) => a + s[1], 0)} pts</span></div>${stars.map((s) => `<div class="star" style="margin:5px 0"><div class="ico sm" style="color:${color}">\u2605</div><div class="grow small">${s[0]}</div><b class="small">${s[1]}</b></div>`).join("")}</div>`; };
  const head = `<div class="card row"><div class="ico lg">\u2605</div><div class="grow"><b style="font-size:18px">810 Champion Points</b><div class="muted small">12 stars slotted - 0 unspent</div></div>${chip("Warfare 260", false)}${chip("Fitness 300", false)}${chip("Craft 250", false)}</div>`;
  if (v === "C") return `${head}${sec("Slotted stars")}<table class="t"><tr><th>Tree</th><th>Star</th><th class="n">Points</th></tr>${Object.keys(CP).flatMap((k) => CP[k][1].map((s) => `<tr><td style="color:${CP[k][0]}">${k}</td><td>${s[0]}</td><td class="n">${s[1]}</td></tr>`)).join("")}</table>`;
  return `${head}${sec("Slotted stars")}<div class="g3">${Object.keys(CP).map(tree).join("")}</div>`;
}

function advice(v) {
  const summary = `<div class="card active"><div class="row"><div class="ico">\u270E</div><div class="grow"><b>Summary</b><div class="muted small">Your build is stamina-leaning with strong sustain. Biggest wins: penetration and crit damage.</div></div><span class="pill info">1.9k tokens - $0.02</span></div></div>`;
  const filters = `<div class="chips">${["All 4", "Skills 1", "Sets 1", "Champion 1", "Attributes 1"].map((c, i) => chip(c, i === 0)).join("")}</div>`;
  const card = (a) => `<div class="card"><div class="rowtop"><div class="ico">${{ skills: "\u26A1", sets: "\u26E8", champion: "\u2605", attributes: "\u263A" }[a[0]]}</div><div class="grow"><div class="row"><b class="grow">${a[2]}</b><span class="pill ${sevColor(a[1])}">${a[1]}</span></div>
    <div class="small" style="margin:3px 0"><span class="muted">${a[3]}</span><span class="arrow">\u2192</span><b class="accent">${a[4]}</b></div><div class="muted small">${a[5]}</div>
    <div class="row" style="margin-top:6px">${btn("Why?", "ghost")}${btn("Alternative?", "ghost")}<span class="grow"></span>${a[6] ? `<span class="pill ok">\u2713 Applied</span>` : `<span class="pill warn">To do</span>`}</div></div></div></div>`;
  if (v === "C") {
    return `${summary}${sec("Recommendations", "Filter by category")}${filters}<table class="t" style="margin-top:8px"><tr><th>Pri</th><th>Category</th><th>Change</th><th>Status</th></tr>${ADVICE.map((a) => `<tr><td><span class="pill ${sevColor(a[1])}">${a[1]}</span></td><td>${a[0]}</td><td>${a[3]} <span class="arrow">\u2192</span> <b class="accent">${a[4]}</b></td><td>${a[6] ? "\u2713" : "\u2022"}</td></tr>`).join("")}</table>`;
  }
  if (v === "B") {
    return `${summary}${sec("Recommendations", "Filter by category")}${filters}<div class="g2" style="margin-top:10px">${ADVICE.map(card).join("")}</div>`;
  }
  return `${summary}${sec("Recommendations", "Filter by category")}${filters}<div class="col" style="margin-top:10px">${ADVICE.map(card).join("")}</div>`;
}

function compare(v) {
  const table = `<table class="t"><tr><th>Stat</th><th class="n">Before</th><th class="n">Now</th><th class="n">After (est.)</th><th class="n">Change</th></tr>${COMPARE.map((r) => {
    const up = r[4].startsWith("+"), down = r[4].startsWith("-");
    return `<tr><td>${r[0]}</td><td class="n muted">${r[1]}</td><td class="n">${r[2]}</td><td class="n accent">${r[3]}</td><td class="n ${up ? "delta-up" : down ? "delta-down" : "muted"}">${r[4]} (${r[5]})</td></tr>`;
  }).join("")}</table>`;
  const since = `<div class="card"><b class="small muted">FRONT BAR</b><div class="diff-add">+ Lava Whip</div><div class="diff-rem">- Molten Whip</div></div>`;
  const changes = CHANGES.map((c) => `<div class="card row"><div class="grow"><span class="muted">${c[0]}</span><span class="arrow">\u2192</span><b class="accent">${c[1]}</b></div>${statusPill(c[2])}</div>`).join("");
  if (v === "B") {
    return `${sec("Stats: before and after", "After values are rough AI estimates")}<div class="g3">${COMPARE.slice(0, 3).map((r) => { const up = r[4].startsWith("+"); return `<div class="stat-tile"><span>${r[0]}</span><b>${r[3]}</b><div class="small ${up ? "delta-up" : "delta-down"}">${r[1]} \u2192 ${r[3]} (${r[5]})</div></div>`; }).join("")}</div>
      <div class="g2">${`<div>${sec("Changed since the analysis")}${since}</div>`}<div>${sec("Changes", "2 of 4 applied")}<div class="col">${changes}</div></div></div>`;
  }
  if (v === "C") {
    return `<div class="rowtop"><div class="grow">${sec("Stats: before and after")}${table}</div><div class="side-panel">${sec("Since analysis")}${since}${sec("Changes", "1 of 4")}${CHANGES.map((c) => `<div class="small">${statusPill(c[2])}<div>${c[0]} \u2192 ${c[1]}</div></div>`).join("")}</div></div>`;
  }
  return `${sec("Stats: before and after", "After values are rough AI estimates, not game numbers")}${table}${sec("Changed since the analysis", "Compared with the build sent to the AI")}${since}${sec("Changes: current to recommended", "1 of 4 suggestions applied")}<div class="col">${changes}</div>`;
}

const RENDER = { advisor, character, gear, skills, champion, advice, compare };

/* ---------- window frame ---------- */
function windowHtml(style, page) {
  const layout = LAYOUT[style];
  const nav = PAGES.map((p) => `<button data-page="${p.id}" class="${p.id === page ? "on" : ""}" title="${p.label}"><span class="ic">${p.ic}</span><span class="lb">${p.label}</span></button>`).join("");
  return `<div class="win s-${style} layout-${layout}">
    <div class="head"><div class="logo">AI</div><h3>AI Build Advisor</h3><span class="sub">v0.1 - Vaeril the Ashen</span><span class="spacer"></span><span class="status"><i></i>Companion online</span><span class="x">\u2715</span></div>
    <div class="body"><div class="nav">${nav}</div><div class="content"><div class="content-inner">${RENDER[page](style)}</div><div class="fade"></div></div></div></div>`;
}

/* ---------- gallery ---------- */
const state = { mode: "grid", page: "advisor", style: "A", picks: JSON.parse(localStorage.getItem("aibaPicks") || "{}") };
const $ = (s) => document.querySelector(s);
new URLSearchParams(location.hash.slice(1)).forEach((value, key) => { if (key in state && key !== "picks") state[key] = value; });

function fitShots() {
  document.querySelectorAll(".shot").forEach((shot) => {
    const scale = Math.min(1, shot.clientWidth / 900);
    const scaler = shot.firstElementChild;
    scaler.style.transform = `scale(${scale})`;
    shot.style.height = 620 * scale + "px";
  });
}

function renderChoices() {
  $("#choiceList").innerHTML = PAGES.map((p) => `<div><span>${p.label}</span><b class="${state.picks[p.id] ? "accent" : "none"}">${state.picks[p.id] ? STYLES[state.picks[p.id]].name : "not chosen"}</b></div>`).join("");
}

function render() {
  $("#pageTabs").innerHTML = PAGES.map((p) => `<button data-page="${p.id}" class="${p.id === state.page ? "on" : ""}">${p.label}${state.picks[p.id] ? " \u2713" : ""}</button>`).join("");
  $("#modeSeg").querySelectorAll("button").forEach((b) => b.classList.toggle("on", b.dataset.mode === state.mode));
  const styleSeg = $("#styleSeg");
  styleSeg.classList.toggle("hidden", state.mode !== "single");
  styleSeg.innerHTML = Object.keys(STYLES).map((k) => `<button data-style="${k}" class="${k === state.style ? "on" : ""}">${STYLES[k].name}</button>`).join("");

  const keys = state.mode === "grid" ? Object.keys(STYLES) : [state.style];
  $("#stage").innerHTML = `<div class="${state.mode === "grid" ? "grid4" : ""}">${keys.map((k) => `<div class="variant">
    <div class="variant-head"><div><b>${STYLES[k].name}</b><small>${STYLES[k].note}</small></div>
      <button class="pick ${state.picks[state.page] === k ? "picked" : ""}" data-pick="${k}">${state.picks[state.page] === k ? "\u2713 Chosen" : "Choose for " + PAGES.find((p) => p.id === state.page).label}</button></div>
    <div class="shot"><div class="scaler" style="width:900px;height:620px">${windowHtml(k, state.page)}</div></div></div>`).join("")}</div>`;
  renderChoices();
  fitShots();
}

document.addEventListener("click", (e) => {
  const t = e.target.closest("button");
  if (!t) return;
  if (t.dataset.mode) { state.mode = t.dataset.mode; render(); }
  else if (t.dataset.style) { state.style = t.dataset.style; render(); }
  else if (t.dataset.pick) { state.picks[state.page] = t.dataset.pick; localStorage.setItem("aibaPicks", JSON.stringify(state.picks)); render(); }
  else if (t.dataset.page) { state.page = t.dataset.page; render(); }
});
$("#copyChoices").onclick = () => {
  const text = "UI choices:\n" + PAGES.map((p) => `- ${p.label}: ${state.picks[p.id] ? STYLES[state.picks[p.id]].name : "not chosen"}`).join("\n");
  (navigator.clipboard ? navigator.clipboard.writeText(text) : Promise.reject()).then(() => { $("#copyMsg").textContent = "Copied - paste it in the chat"; }, () => { $("#copyMsg").textContent = text; });
};
$("#clearChoices").onclick = () => { state.picks = {}; localStorage.removeItem("aibaPicks"); render(); };
window.addEventListener("resize", fitShots);
render();
