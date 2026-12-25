import { createHexagonPrismScene } from "./hexagon-prism.js";

const FACET_ORDER = [
  "clear-modern",
  "anchor-literal",
  "patristic-byzantine",
  "catholic-literary",
  "messianic-hebraic",
  "plain-global",
];

const VERSION_SHORT_NAME = {
  "clear-modern": "Modern",
  "anchor-literal": "Literal",
  "patristic-byzantine": "Patristic",
  "catholic-literary": "Literary",
  "messianic-hebraic": "Hebraic",
  "plain-global": "Global",
};

const state = {
  bundle: null,
  bookCache: new Map(),
  page: "home", // 'home' | 'read' | 'methodology'
  facetIdx: 0, // 0..5 around the 6-sided Axiom Hexagon (0 = AIBM)
  versionSlug: "clear-modern", // Active AIB version inside Reader
  specimenIdx: 0,
  book: "MRK",
  chapter: 1,
  flowing: true,
  compareAll: false,
  cycleTimer: null,
};

function esc(str) {
  return String(str ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function readUrl() {
  const p = new URLSearchParams(window.location.search);
  const pg = p.get("page");
  if (["home", "read", "methodology"].includes(pg)) state.page = pg;
  if (p.get("book")) state.book = p.get("book").toUpperCase();
  const ch = parseInt(p.get("ch") ?? "", 10);
  if (ch >= 1) state.chapter = ch;
  const f = parseInt(p.get("facet") ?? "", 10);
  if (f >= 0 && f < 6) {
    state.facetIdx = f;
    state.versionSlug = FACET_ORDER[f];
  }
  const ver = p.get("version");
  if (ver && FACET_ORDER.includes(ver)) {
    state.versionSlug = ver;
    state.facetIdx = FACET_ORDER.indexOf(ver);
  }
  if (p.get("flow") === "0") state.flowing = false;
  if (p.get("compare") === "1") state.compareAll = true;
}

function syncUrl(push = false) {
  const p = new URLSearchParams();
  if (state.page !== "home") p.set("page", state.page);
  if (state.page === "home" && state.facetIdx !== 0) {
    p.set("facet", String(state.facetIdx));
  }
  if (state.page === "read") {
    if (state.versionSlug !== "clear-modern") p.set("version", state.versionSlug);
    p.set("book", state.book);
    p.set("ch", String(state.chapter));
    if (!state.flowing) p.set("flow", "0");
    if (state.compareAll) p.set("compare", "1");
  }
  const qs = p.toString();
  const next = `${window.location.pathname}${qs ? `?${qs}` : ""}${window.location.hash}`;
  if (push) window.history.pushState(null, "", next);
  else window.history.replaceState(null, "", next);
}

/* ==========================================================================
   Theme & Motion Controls (Modern Web Guidance `dark-mode-toggle` + `motion`)
   ========================================================================== */
function setupThemeAndMotion(prism) {
  const metaEl = document.querySelector('meta[name="color-scheme"]');
  const themeBtn = document.getElementById("theme-toggle-btn");

  function getSystemScheme() {
    return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }

  function getRenderedScheme() {
    let stored = null;
    try { stored = localStorage.getItem("aib-color-scheme"); } catch (_) {}
    if (stored === "dark" || stored === "light") return stored;
    return getSystemScheme();
  }

  themeBtn.addEventListener("click", () => {
    const target = getRenderedScheme() === "dark" ? "light" : "dark";
    const sys = getSystemScheme();
    try {
      if (target === sys) {
        localStorage.removeItem("aib-color-scheme");
        metaEl.content = "light dark";
      } else {
        localStorage.setItem("aib-color-scheme", target);
        metaEl.content = target;
      }
    } catch (_) {
      metaEl.content = target;
    }
    prism.refreshTheme();
  });

  window.addEventListener("storage", (e) => {
    if (e.key === "aib-color-scheme") {
      metaEl.content = e.newValue ?? "light dark";
      prism.refreshTheme();
    }
  });

  const motionBtn = document.getElementById("motion-toggle-btn");
  const pauseIcon = document.getElementById("motion-icon-pause");
  const playIcon = document.getElementById("motion-icon-play");

  function syncMotionUi(paused) {
    pauseIcon.hidden = paused;
    playIcon.hidden = !paused;
    const label = paused ? "Play 3D Hexagon and verse motion" : "Pause 3D Hexagon and verse motion";
    motionBtn.title = label;
    motionBtn.setAttribute("aria-label", label);
    if (paused) stopVerseAutoCycle();
    else startVerseAutoCycle();
  }

  syncMotionUi(prism.isPaused());
  motionBtn.addEventListener("click", () => {
    const nowPaused = prism.togglePause();
    syncMotionUi(nowPaused);
  });
}

/* ==========================================================================
   Scroll Choreography — 3D Hexagon Spins & Whooshes From Right to Left
   ========================================================================== */
function setupMastheadHeightObserver() {
  const masthead = document.querySelector(".masthead");
  if (!masthead) return;
  const syncHeight = () => {
    const h = Math.floor(masthead.getBoundingClientRect().height);
    if (h > 0) {
      document.documentElement.style.setProperty("--masthead-h", `${h}px`);
    }
  };
  syncHeight();
  const ro = new ResizeObserver(syncHeight);
  ro.observe(masthead);
  window.addEventListener("resize", syncHeight);
}

function setupScrollWhoosh(prism) {
  const track = document.querySelector(".hexagon-scroll-track");
  const carrier = document.getElementById("prism-carrier");
  if (!track || !carrier) return;

  function onScroll() {
    if (state.page !== "home") return;
    const rect = track.getBoundingClientRect();
    const scrollable = Math.max(1, rect.height - window.innerHeight);
    const scrolled = Math.max(0, Math.min(scrollable, -rect.top));
    const progress = scrolled / scrollable; // 0 at Hero top -> 1 at end of Act II

    prism.setScrollProgress(progress);

    // Complete horizontal crossover from right column (0%) to left column (-127%)
    // strictly inside the transition window [0.18 .. 0.54] before Act II text enters center-screen!
    if (window.innerWidth >= 1024 && !prism.isPaused()) {
      const t = Math.max(0, Math.min(1, (progress - 0.18) / 0.36));
      const ease = t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
      const shiftPct = -ease * 127;
      carrier.style.transform = `translate3d(${shiftPct.toFixed(2)}%, 0, 0)`;
    } else if (window.innerWidth >= 1024) {
      const snapShift = progress > 0.36 ? -127 : 0;
      carrier.style.transform = `translate3d(${snapShift}%, 0, 0)`;
    } else {
      carrier.style.transform = "";
    }
  }

  window.addEventListener("scroll", onScroll, { passive: true });
  window.addEventListener("resize", onScroll);
  onScroll();
}

/* ==========================================================================
   Act I & II: Animated Common Verses + 6 Hexagon Facets
   ========================================================================== */
function getHeroPassages() {
  const specimens = state.bundle?.specimens || [];
  // Focus each specimen on 1-2 crisp, iconic verses so above-the-fold stays effortlessly readable
  const picks = [
    { id: "jhn-1-1-5", verses: ["1", "4", "5"], ref: "John 1:1, 4–5" },
    { id: "jhn-3-16-18", verses: ["16", "17"], ref: "John 3:16–17" },
    { id: "psa-23-1-6", verses: ["1", "2", "3"], ref: "Psalm 23:1–3" },
    { id: "gal-2-20", verses: ["20"], ref: "Galatians 2:20" },
    { id: "gal-5-22-23", verses: ["22", "23"], ref: "Galatians 5:22–23" },
  ];
  return picks
    .map((pk) => {
      const sp = specimens.find((s) => s.id === pk.id);
      if (!sp) return null;
      return { ...pk, sp };
    })
    .filter(Boolean);
}

function renderHeroVerse(animateWords = true) {
  if (!state.bundle) return;
  const passages = getHeroPassages();
  if (!passages.length) return;

  const cur = passages[state.specimenIdx % passages.length];
  const facets = state.bundle.flavors || [];
  const facetOrder = [
    "clear-modern",
    "anchor-literal",
    "patristic-byzantine",
    "catholic-literary",
    "messianic-hebraic",
    "plain-global",
  ];
  const activeSlug = facetOrder[state.facetIdx] || "clear-modern";
  const flMeta = facets.find((f) => f.slug === activeSlug) || facets[0];
  const numerals = ["I", "II", "III", "IV", "V", "VI"];

  // Passage selector buttons
  document.getElementById("hero-verse-tabs").innerHTML = passages
    .map(
      (p, idx) => `
      <button type="button" class="passage-tab" data-specimen-idx="${idx}" aria-pressed="${idx === state.specimenIdx}">
        ${esc(p.ref)}
      </button>
    `
    )
    .join("");

  // Original Greek / Hebrew root whisper
  const origEl = document.getElementById("hero-original-line");
  const origText = cur.verses.map((v) => cur.sp.root_verses[v] || "").join(" ");
  origEl.textContent = origText;
  origEl.dir = cur.sp.rtl ? "rtl" : "ltr";
  origEl.lang = cur.sp.rtl ? "he" : "grc";

  // English verse for the active Hexagon facet
  const flVerses = cur.sp.flavors?.[activeSlug]?.verses || cur.sp.flavors?.["clear-modern"]?.verses || {};
  const englishCombined = cur.verses.map((v) => flVerses[v] || "").filter(Boolean).join(" ");

  const quoteEl = document.getElementById("hero-english-quote");
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (animateWords && !reduced) {
    const words = englishCombined.split(/\s+/);
    quoteEl.innerHTML = words
      .map(
        (w, i) =>
          `<span class="verse-word-anim" style="animation-delay:${Math.min(i * 16, 380)}ms">${esc(w)}</span>`
      )
      .join(" ");
  } else {
    quoteEl.textContent = englishCombined;
  }

  document.getElementById("hero-verse-ref").textContent = cur.ref;
  const primarySuffix = activeSlug === "clear-modern" ? " · Active Primary Version" : " · WIP Sample Version";
  document.getElementById("hero-axiom-tag").textContent =
    `${flMeta?.short_code || ""} — ${flMeta?.display_name || activeSlug}${primarySuffix}`;

  // 6 Explicit AIB Version Cards under quote
  document.getElementById("hero-facet-bar").innerHTML = FACET_ORDER
    .map((slug, idx) => {
      const f = facets.find((x) => x.slug === slug);
      const code = f?.short_code || slug;
      const isPrimary = slug === "clear-modern";
      return `
        <button type="button" class="facet-btn" data-facet-idx="${idx}" aria-pressed="${idx === state.facetIdx}" title="${esc(f?.tagline || "")}">
          <span><span class="facet-btn-code">${esc(code)}</span> · ${esc(VERSION_SHORT_NAME[slug])}</span>
          <span class="facet-badge ${isPrimary ? "active" : ""}">${isPrimary ? "Active" : "WIP"}</span>
        </button>
      `;
    })
    .join("");

  // Live 1-sentence Axiom Lens explanation + direct link to read that version's books/samples
  const explainerEl = document.getElementById("hero-axiom-explainer");
  if (explainerEl && flMeta) {
    const isPrimary = activeSlug === "clear-modern";
    const sampleBook = isPrimary ? "MRK" : "GAL";
    const scopeNote = isPrimary
      ? "Active full-book release (Gospels, Galatians & Philemon)."
      : "Work-in-Progress preview — full Galatians, Philemon & 5 famous passages translated.";
    explainerEl.innerHTML = `
      <span>
        <strong>${esc(flMeta.short_code)} (${esc(flMeta.display_name)}):</strong>
        ${esc(flMeta.tagline)} <em>${esc(scopeNote)}</em>
      </span>
      <button type="button" class="axiom-sample-link" data-read-version="${esc(activeSlug)}" data-read-book="${sampleBook}">
        ${isPrimary ? "Read AIBM →" : `Read ${esc(flMeta.short_code)} Samples →`}
      </button>
    `;
  }

  // Sync Act II 6-facet ledger active state
  const ledgerEl = document.getElementById("six-facets-ledger");
  if (ledgerEl) {
    ledgerEl.innerHTML = FACET_ORDER
      .map((slug, idx) => {
        const f = facets.find((x) => x.slug === slug);
        if (!f) return "";
        return `
          <button type="button" class="ledger-row" data-facet-idx="${idx}" aria-pressed="${idx === state.facetIdx}">
            <span class="ledger-num">${numerals[idx]}</span>
            <span class="ledger-code">${esc(f.short_code)}</span>
            <span class="ledger-desc"><strong>${esc(f.display_name)}</strong> — ${esc(f.tagline)}</span>
            <span class="ledger-state">${f.active_focus ? "Active Edition" : "WIP · Samples"}</span>
          </button>
        `;
      })
      .join("");
  }
}

function startVerseAutoCycle() {
  stopVerseAutoCycle();
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  state.cycleTimer = window.setInterval(() => {
    if (state.page !== "home") return;
    const passages = getHeroPassages();
    if (!passages.length) return;
    state.specimenIdx = (state.specimenIdx + 1) % passages.length;
    renderHeroVerse(true);
  }, 8500);
}

function stopVerseAutoCycle() {
  if (state.cycleTimer) {
    clearInterval(state.cycleTimer);
    state.cycleTimer = null;
  }
}

/* ==========================================================================
   Act III & Methodology Data Hydration
   ========================================================================== */
function renderDownloadsAndMethodology() {
  if (!state.bundle) return;
  const books = state.bundle.books || [];

  // Prefer showing Mark 1 or Galatians 5 in the adjacent Text + JSON preview panes
  const sampleSpec = state.bundle.specimens.find((s) => s.id === "jhn-1-1-5") || state.bundle.specimens[0];
  const sampleVerses = sampleSpec?.flavors?.["clear-modern"]?.verses || {};

  const txtSample = [
    "# Axiom Modern (AIBM) — Axiom Interpretive Bible",
    "# License: CC0 1.0 Universal (Public Domain — Free for any use)",
    "",
    "== John 1 ==",
    ...Object.entries(sampleVerses).map(([v, t]) => `JHN 1:${v}\t${t}`),
  ].join("\n");
  document.getElementById("preview-txt-sheet").textContent = txtSample;

  const jsonObj = {
    edition: "AIBM",
    license: "CC0-1.0",
    books: {
      JHN: {
        name: "John",
        chapters: {
          "1": sampleVerses,
        },
      },
    },
  };
  const jsonText = JSON.stringify(jsonObj, null, 2);
  document.getElementById("preview-json-sheet").textContent = jsonText;

  const copyBtn = document.getElementById("copy-json-btn");
  copyBtn.onclick = async () => {
    try {
      await navigator.clipboard.writeText(jsonText);
      copyBtn.textContent = "Copied ✓";
      setTimeout(() => { copyBtn.textContent = "Copy JSON"; }, 1800);
    } catch (_) {}
  };

  // Available Books Table
  document.getElementById("home-books-tbody").innerHTML = books
    .map((b) => {
      const scope = b.is_complete
        ? (b.multi_flavor_sample ? "Complete Book (AIBM + 6 Axioms)" : "Complete Book (AIBM)")
        : `In Progress (${b.translated_chapters} of ${b.chapter_count} chapters)`;
      return `
        <tr>
          <td data-label="Book">
            <button type="button" class="book-jump-link" data-open-book="${esc(b.code)}">
              ${esc(b.name)}
            </button>
          </td>
          <td data-label="Chapters" class="num">${b.translated_chapters} / ${b.chapter_count}</td>
          <td data-label="Verses" class="num">${b.translated_verses.toLocaleString()}</td>
          <td data-label="Scope">${esc(scope)}</td>
          <td data-label="Direct Files" class="num">
            <a href="${esc(b.downloads.txt)}" download class="file-link">.txt</a>
            <a href="${esc(b.downloads.json)}" download class="file-link">.json</a>
            <a href="${esc(b.downloads.usfm)}" download class="file-link">.usfm</a>
          </td>
        </tr>
      `;
    })
    .join("");

  // Methodology Figure 2: Blind Root Packet Sample
  if (sampleSpec) {
    document.getElementById("fig2-blind-sample").textContent = sampleSpec.blind_packet_preview;
  }

  // Methodology Figure 3: Empirical Compute Cost Bar Chart
  const ec = state.bundle.economics;
  const maxUsd = Math.max(48, ec.full_bible_1x_flex_usd);
  const bars = [
    {
      title: "Gospel of Mark (16 chapters · 673 verses)",
      sub: "Measured completed run on Gemini 4 Carbon Flex + Decision 2",
      usd: 0.94,
    },
    {
      title: "All Four Gospels (89 chapters · 3,773 verses)",
      sub: "47.5% of the entire New Testament",
      usd: ec.gospels_1x_flex_usd,
    },
    {
      title: "Complete New Testament (260 chapters · 7,957 verses)",
      sub: "All 27 NT books in 1 Axiom edition",
      usd: ec.nt_1x_flex_usd,
    },
    {
      title: "Entire 66-Book Bible (1,189 chapters · 31,102 verses)",
      sub: "Hebrew OT + Greek NT in 1 Axiom edition (~$0.0015 / verse)",
      usd: ec.full_bible_1x_flex_usd,
    },
  ];

  document.getElementById("fig3-cost-chart").innerHTML = bars
    .map((b) => {
      const pct = Math.max(2.5, Math.min(100, (b.usd / maxUsd) * 100));
      return `
        <div class="chart-row">
          <div class="chart-label">
            <strong>${esc(b.title)}</strong>
            <span>${esc(b.sub)}</span>
          </div>
          <div class="chart-track" aria-hidden="true">
            <div class="chart-fill" style="width:${pct.toFixed(1)}%"></div>
          </div>
          <div class="chart-val">$${b.usd.toFixed(2)}</div>
        </div>
      `;
    })
    .join("");
}

/* ==========================================================================
   Page 2: Serene Book-Grade Scripture Reader
   ========================================================================== */
async function loadBookJson(code) {
  if (state.bookCache.has(code)) return state.bookCache.get(code);
  const res = await fetch(`./data/books/${encodeURIComponent(code)}.json`);
  if (!res.ok) throw new Error(`Could not load ${code}`);
  const data = await res.json();
  state.bookCache.set(code, data);
  return data;
}

async function renderReader() {
  if (!state.bundle) return;
  const books = state.bundle.books || [];
  const flavors = state.bundle.flavors || [];
  const mount = document.getElementById("reader-mount");
  if (!books.length) return;

  if (!FACET_ORDER.includes(state.versionSlug)) state.versionSlug = "clear-modern";
  const activeFl = flavors.find((f) => f.slug === state.versionSlug) || flavors[0];
  const isPrimaryVersion = state.versionSlug === "clear-modern";

  // Populate AIB Version Switcher in Reader bar
  const verSel = document.getElementById("reader-version-select");
  verSel.innerHTML = FACET_ORDER.map((slug) => {
    const f = flavors.find((x) => x.slug === slug);
    const statusLabel = slug === "clear-modern" ? "Active" : "WIP";
    return `<option value="${esc(slug)}">${esc(f?.short_code || slug)} · ${esc(VERSION_SHORT_NAME[slug])} (${statusLabel})</option>`;
  }).join("");
  verSel.value = state.versionSlug;

  if (!books.some((b) => b.code === state.book)) {
    const preferred = books.find((b) => b.code === "MRK" && b.translated_chapters > 0)
      || books.find((b) => b.is_complete)
      || books[0];
    state.book = preferred.code;
    state.chapter = 1;
  }

  const bkMeta = books.find((b) => b.code === state.book);
  const bookSel = document.getElementById("reader-book-select");
  bookSel.innerHTML = books
    .map((b) => {
      let note = "";
      if (isPrimaryVersion) {
        note = b.is_complete ? "" : ` (${b.translated_chapters}/${b.chapter_count})`;
      } else {
        note = b.multi_flavor_sample ? " · Sample" : " · AIBM";
      }
      return `<option value="${esc(b.code)}">${esc(b.name)}${esc(note)}</option>`;
    })
    .join("");
  bookSel.value = state.book;

  document.getElementById("reader-dl-link").href = isPrimaryVersion
    ? bkMeta.downloads.txt
    : `./downloads/${activeFl.short_code}_en_samples.txt`;

  const bookData = await loadBookJson(state.book);
  const chList = Object.keys(bookData.chapters || {})
    .map(Number)
    .sort((a, b) => a - b);
  if (!chList.includes(state.chapter)) state.chapter = chList[0] || 1;

  const chSel = document.getElementById("reader-ch-select");
  chSel.innerHTML = chList.map((c) => `<option value="${c}">Chapter ${c}</option>`).join("");
  chSel.value = String(state.chapter);

  const idx = chList.indexOf(state.chapter);
  document.getElementById("reader-prev-ch").disabled = idx <= 0;
  document.getElementById("reader-next-ch").disabled = idx < 0 || idx >= chList.length - 1;

  const chObj = bookData.chapters[String(state.chapter)] || { flavors: {} };
  const flavorsInChapter = Object.keys(chObj.flavors || {});
  const chapterHasMulti = flavorsInChapter.length > 1;

  const compareBtn = document.getElementById("reader-compare-btn");
  compareBtn.setAttribute("aria-pressed", String(state.compareAll));

  const flowBtn = document.getElementById("reader-flowing-btn");
  flowBtn.setAttribute("aria-pressed", String(state.flowing));
  flowBtn.textContent = state.flowing ? "Paragraphs" : "Verses";

  const bracket = (bookData.bracketed_pericopes || []).find((bp) => bp.chapter === state.chapter);
  const apparatusHtml = bracket
    ? `<aside class="apparatus-marginalia">
         <strong>Textual Note (${esc(bookData.name)} ${state.chapter}:${bracket.verse_start}–${bracket.verse_end}):</strong>
         The earliest surviving Greek manuscripts omit these verses. Following the ESV critical-text convention,
         Axiom Modern retains them inside <code>[[double brackets]]</code>.
       </aside>`
    : "";

  // Build always-visible 6-Version Pill Switcher & Axiom Charter Explainer Banner
  const pillsHtml = FACET_ORDER.map((slug) => {
    const f = flavors.find((x) => x.slug === slug);
    const hasDataHere = Boolean(chObj.flavors?.[slug] && Object.keys(chObj.flavors[slug]).length > 0);
    const tag = slug === "clear-modern" ? "" : `<span class="rv-wip-dot">· ${hasDataHere ? "Sample" : "WIP"}</span>`;
    return `
      <button type="button" class="rv-pill" data-switch-version="${esc(slug)}" aria-pressed="${slug === state.versionSlug}">
        <span>${esc(f?.short_code || slug)} · ${esc(VERSION_SHORT_NAME[slug])}</span> ${tag}
      </button>
    `;
  }).join("");

  const axiomsListHtml = (activeFl?.axioms || [])
    .slice(0, 4)
    .map((ax) => `<li>${esc(ax)}</li>`)
    .join("");

  const versionBannerHtml = `
    <section class="reader-version-banner" aria-label="Active AIB Version and Interpretive Axioms">
      <div class="reader-version-pills" role="group" aria-label="Switch AIB Version">${pillsHtml}</div>
      <div class="reader-axiom-summary">
        <strong>${esc(activeFl.short_code)} — ${esc(activeFl.display_name)}</strong>
        (${isPrimaryVersion ? "Active Primary Release" : "Work-in-Progress Sample Edition"}):
        ${esc(activeFl.creed_summary)}
      </div>
      <details class="reader-axiom-details">
        <summary>Inspect ${esc(activeFl.short_code)} Translation Axioms &amp; Tradition (${esc(activeFl.tradition_family)})</summary>
        <ul style="margin:8px 0 0; padding-inline-start:18px; line-height:1.5;">${axiomsListHtml}</ul>
      </details>
    </section>
  `;

  const sampleJumpButtonsHtml = `
    <div class="wip-jump-grid">
      <button type="button" class="btn-editorial solid" data-jump-sample="GAL:1">Read Galatians 1–6 (All 6 Versions)</button>
      <button type="button" class="btn-editorial outline" data-jump-sample="PHM:1">Philemon 1</button>
      <button type="button" class="btn-editorial outline" data-jump-sample="JHN:1">John 1:1–5</button>
      <button type="button" class="btn-editorial outline" data-jump-sample="JHN:3">John 3:16–21</button>
      <button type="button" class="btn-editorial outline" data-jump-sample="PHP:2">Philippians 2:5–11</button>
      <button type="button" class="btn-editorial outline" data-jump-sample="PSA:23">Psalm 23</button>
    </div>
  `;

  if (state.compareAll) {
    if (!chapterHasMulti) {
      mount.innerHTML = `
        <article class="book-folio">
          ${versionBannerHtml}
          <div class="wip-notice-card">
            <h3>6-Version Parallel Comparison on ${esc(bookData.name)} ${state.chapter} is WIP</h3>
            <p>
              Full-book batching is currently focused on <strong>AIBM (Axiom Modern)</strong> first.
              To compare all <strong>6 AIB Axiom Versions (<code>AIBM</code>, <code>AIBL</code>, <code>AIBP</code>, <code>AIBC</code>, <code>AIBH</code>, <code>AIBG</code>)</strong>
              side-by-side right now, jump to any of our completed 6-version sample chapters below—or switch back to single-column reading for ${esc(bookData.name)} ${state.chapter}:
            </p>
            ${sampleJumpButtonsHtml}
            <div style="margin-top:12px;">
              <button type="button" class="axiom-sample-link" data-exit-compare="1">← Back to reading ${esc(bookData.name)} ${state.chapter} in AIBM</button>
            </div>
          </div>
        </article>
      `;
      return;
    }

    const shownFlavors = flavors.filter((f) => chObj.flavors[f.slug]);
    const allV = new Set();
    for (const f of shownFlavors) {
      for (const k of Object.keys(chObj.flavors[f.slug] || {})) allV.add(Number(k));
    }
    const sortedV = [...allV].sort((a, b) => a - b);
    const ths = [
      `<th scope="col" class="v-col-sticky">${esc(bookData.code)} ${state.chapter}</th>`,
      ...shownFlavors.map((f) => `<th scope="col">${esc(f.short_code)} · ${esc(f.display_name)}</th>`),
    ].join("");
    const trs = sortedV
      .map((vn) => {
        const tds = shownFlavors
          .map((f) => `<td data-label="${esc(f.short_code)}">${esc(chObj.flavors[f.slug]?.[String(vn)] || "— (WIP)")}</td>`)
          .join("");
        return `<tr><td class="v-col-sticky">${vn}</td>${tds}</tr>`;
      })
      .join("");

    mount.innerHTML = `
      <div class="parallel-wide-wrap">
        ${apparatusHtml}
        <p class="parallel-scroll-hint">Comparing all 6 AIB Axiom Versions on ${esc(bookData.name)} ${state.chapter} · scroll horizontally or vertically</p>
        <div class="table-wrapper parallel-scroller" tabindex="0" role="region" aria-label="Six-Axiom Parallel Scripture Comparison">
          <table class="clean-table parallel-table">
            <thead><tr>${ths}</tr></thead>
            <tbody>${trs}</tbody>
          </table>
        </div>
      </div>
    `;
    return;
  }

  const versesMap = chObj.flavors[state.versionSlug] || {};
  const aibmVersesMap = chObj.flavors["clear-modern"] || {};
  const vNums = Object.keys(versesMap)
    .map(Number)
    .sort((a, b) => a - b);
  const aibmCount = Object.keys(aibmVersesMap).length;

  // If the user selected a WIP version on a chapter that only has AIBM so far, explain clearly & offer 1-click sample jumps!
  if (!vNums.length) {
    mount.innerHTML = `
      <article class="book-folio">
        ${versionBannerHtml}
        <div class="wip-notice-card">
          <h3>${esc(activeFl.short_code)} (${esc(activeFl.display_name)}) — Work in Progress on ${esc(bookData.name)} ${state.chapter}</h3>
          <p>
            We are translating the full New Testament in <strong>AIBM (Axiom Modern)</strong> first so a complete, free modern Bible is ready quickly.
            <strong>${esc(activeFl.short_code)}</strong> already has complete sample translations ready to read on <strong>Galatians (Ch. 1–6)</strong>,
            <strong>Philemon</strong>, and <strong>5 Famous Benchmark Passages</strong>:
          </p>
          ${sampleJumpButtonsHtml}
          <div style="margin-top:14px;">
            <button type="button" class="axiom-sample-link" data-switch-version="clear-modern">
              ← Read ${esc(bookData.name)} ${state.chapter} in AIBM (Axiom Modern) right now
            </button>
          </div>
        </div>
      </article>
    `;
    return;
  }

  const partialSampleBanner = (!isPrimaryVersion && aibmCount > vNums.length)
    ? `<div class="wip-notice-card">
         <h3>Benchmark Passage Sample (${esc(bookData.name)} ${state.chapter}:${vNums[0]}–${vNums[vNums.length - 1]} in ${esc(activeFl.short_code)})</h3>
         <p>
           Showing the ${vNums.length} benchmarked verses translated in <strong>${esc(activeFl.short_code)}</strong> for this chapter.
           For full-chapter samples of ${esc(activeFl.short_code)}, open <strong>Galatians 1–6</strong> or <strong>Philemon</strong>—or switch to <strong>AIBM</strong> to read all ${aibmCount} verses of ${esc(bookData.name)} ${state.chapter}.
         </p>
         <div class="wip-jump-grid">
           <button type="button" class="btn-editorial outline" data-jump-sample="GAL:1">Full Galatians 1–6 in ${esc(activeFl.short_code)}</button>
           <button type="button" class="btn-editorial outline" data-switch-version="clear-modern">All ${aibmCount} Verses in AIBM</button>
         </div>
       </div>`
    : "";

  const bodyHtml = state.flowing
    ? `<p style="margin:0;">${vNums.map((vn) => `<span class="v-num">${vn}</span>${esc(versesMap[String(vn)])} `).join("")}</p>`
    : vNums
        .map((vn) => `<div class="folio-verse-block"><span class="v-num">${vn}</span>${esc(versesMap[String(vn)])}</div>`)
        .join("");

  const prevCh = idx > 0 ? chList[idx - 1] : null;
  const nextCh = idx >= 0 && idx < chList.length - 1 ? chList[idx + 1] : null;

  mount.innerHTML = `
    <article class="book-folio">
      ${versionBannerHtml}
      <p class="folio-book-kicker">${esc(activeFl.short_code)} · ${esc(activeFl.display_name)} · CC0 Public Domain</p>
      <h1 class="folio-title">${esc(bookData.name)} ${state.chapter}</h1>
      ${apparatusHtml}
      ${partialSampleBanner}
      ${bodyHtml}
      <nav class="folio-chapter-nav" aria-label="Chapter pagination">
        ${prevCh ? `<button type="button" class="text-toggle-btn" data-step-ch="${prevCh}">← Chapter ${prevCh}</button>` : `<span></span>`}
        ${nextCh ? `<button type="button" class="text-toggle-btn" data-step-ch="${nextCh}">Chapter ${nextCh} →</button>` : `<span></span>`}
      </nav>
    </article>
  `;
}

/* ==========================================================================
   Page Router & Event Wiring
   ========================================================================== */
async function showPage(pageName, push = true) {
  state.page = pageName;
  document.getElementById("page-home").hidden = pageName !== "home";
  document.getElementById("page-read").hidden = pageName !== "read";
  document.getElementById("page-methodology").hidden = pageName !== "methodology";

  for (const link of document.querySelectorAll(".editorial-nav [data-nav-page]")) {
    if (link.dataset.navPage === pageName) link.setAttribute("aria-current", "page");
    else link.removeAttribute("aria-current");
  }

  syncUrl(push);
  if (!window.location.hash) window.scrollTo({ top: 0, behavior: "instant" });

  if (pageName === "read") {
    await renderReader();
  }
}

async function init() {
  readUrl();

  const prism = createHexagonPrismScene(document.getElementById("three-hexagon-mount"), {
    onFacetSelect(_facet, idx) {
      state.facetIdx = idx;
      state.versionSlug = FACET_ORDER[idx] || "clear-modern";
      stopVerseAutoCycle();
      syncUrl(false);
      renderHeroVerse(true);
    },
  });

  setupMastheadHeightObserver();
  setupThemeAndMotion(prism);
  setupScrollWhoosh(prism);

  const res = await fetch("./data/site-bundle.json");
  state.bundle = await res.json();

  prism.selectFacet(state.facetIdx, false);
  renderHeroVerse(false);
  renderDownloadsAndMethodology();
  startVerseAutoCycle();

  // Global delegated clicks
  document.addEventListener("click", async (e) => {
    const navEl = e.target.closest("[data-nav-page]");
    if (navEl) {
      e.preventDefault();
      window.history.replaceState(null, "", window.location.pathname);
      await showPage(navEl.dataset.navPage, true);
      return;
    }

    if (e.target.closest("#nav-download-jump")) {
      e.preventDefault();
      if (state.page !== "home") await showPage("home", true);
      document.getElementById("download")?.scrollIntoView({ behavior: "smooth" });
      return;
    }

    const spBtn = e.target.closest("[data-specimen-idx]");
    if (spBtn) {
      stopVerseAutoCycle();
      state.specimenIdx = Number(spBtn.dataset.specimenIdx);
      renderHeroVerse(true);
      return;
    }

    const facetBtn = e.target.closest("[data-facet-idx]");
    if (facetBtn) {
      stopVerseAutoCycle();
      const idx = Number(facetBtn.dataset.facetIdx);
      state.facetIdx = idx;
      state.versionSlug = FACET_ORDER[idx] || "clear-modern";
      prism.selectFacet(idx, false);
      syncUrl(false);
      renderHeroVerse(true);
      return;
    }

    const readVerBtn = e.target.closest("[data-read-version]");
    if (readVerBtn) {
      state.versionSlug = readVerBtn.dataset.readVersion;
      state.facetIdx = Math.max(0, FACET_ORDER.indexOf(state.versionSlug));
      state.book = readVerBtn.dataset.readBook || "GAL";
      state.chapter = 1;
      state.compareAll = false;
      await showPage("read", true);
      return;
    }

    const swVer = e.target.closest("[data-switch-version]");
    if (swVer) {
      state.versionSlug = swVer.dataset.switchVersion;
      state.facetIdx = Math.max(0, FACET_ORDER.indexOf(state.versionSlug));
      state.compareAll = false;
      syncUrl(true);
      await renderReader();
      return;
    }

    const jumpSample = e.target.closest("[data-jump-sample]");
    if (jumpSample) {
      const [bk, chS] = jumpSample.dataset.jumpSample.split(":");
      state.book = bk;
      state.chapter = Number(chS) || 1;
      syncUrl(true);
      await renderReader();
      window.scrollTo({ top: 0, behavior: "smooth" });
      return;
    }

    if (e.target.closest("[data-exit-compare]")) {
      state.compareAll = false;
      syncUrl(false);
      await renderReader();
      return;
    }

    const openBk = e.target.closest("[data-open-book]");
    if (openBk) {
      state.book = openBk.dataset.openBook;
      state.chapter = 1;
      await showPage("read", true);
      return;
    }

    const stepCh = e.target.closest("[data-step-ch]");
    if (stepCh) {
      state.chapter = Number(stepCh.dataset.stepCh);
      syncUrl(true);
      await renderReader();
      window.scrollTo({ top: 0, behavior: "smooth" });
    }
  });

  // Reader toolbar controls
  document.getElementById("reader-version-select").addEventListener("change", async (e) => {
    state.versionSlug = e.target.value;
    state.facetIdx = Math.max(0, FACET_ORDER.indexOf(state.versionSlug));
    state.compareAll = false;
    syncUrl(true);
    await renderReader();
  });

  document.getElementById("reader-book-select").addEventListener("change", async (e) => {
    state.book = e.target.value;
    state.chapter = 1;
    syncUrl(true);
    await renderReader();
  });

  document.getElementById("reader-ch-select").addEventListener("change", async (e) => {
    state.chapter = Number(e.target.value) || 1;
    syncUrl(true);
    await renderReader();
  });

  document.getElementById("reader-prev-ch").addEventListener("click", async () => {
    const bd = await loadBookJson(state.book);
    const chs = Object.keys(bd.chapters).map(Number).sort((a, b) => a - b);
    const i = chs.indexOf(state.chapter);
    if (i > 0) {
      state.chapter = chs[i - 1];
      syncUrl(true);
      await renderReader();
    }
  });

  document.getElementById("reader-next-ch").addEventListener("click", async () => {
    const bd = await loadBookJson(state.book);
    const chs = Object.keys(bd.chapters).map(Number).sort((a, b) => a - b);
    const i = chs.indexOf(state.chapter);
    if (i >= 0 && i < chs.length - 1) {
      state.chapter = chs[i + 1];
      syncUrl(true);
      await renderReader();
    }
  });

  document.getElementById("reader-flowing-btn").addEventListener("click", async () => {
    state.flowing = !state.flowing;
    syncUrl(false);
    await renderReader();
  });

  document.getElementById("reader-compare-btn").addEventListener("click", async () => {
    state.compareAll = !state.compareAll;
    syncUrl(false);
    await renderReader();
  });

  window.addEventListener("popstate", async () => {
    readUrl();
    prism.selectFacet(state.facetIdx, false);
    renderHeroVerse(false);
    await showPage(state.page, false);
  });

  await showPage(state.page, false);
}

init();
