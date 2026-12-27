import { createHexagonPrismScene } from "./hexagon-prism.js";
import { createPlansController } from "./plans-page.js";

// Centralized App Store & Google Play URLs
export const MOBILE_STORE_URLS = {
  ios: "https://apps.apple.com/us/app/axiom-interpretive-bible/id6852313995",
  android: "https://play.google.com/store/apps/details?id=org.aibproject.android",
};

const FACET_ORDER = [
  "clear-modern",
  "anchor-literal",
  "patristic-byzantine",
  "catholic-literary",
  "messianic-hebraic",
  "plain-global",
];

const VERSION_SHORT_NAME = {
  "clear-modern": "AIB Modern",
  "anchor-literal": "Literal",
  "patristic-byzantine": "Patristic",
  "catholic-literary": "Literary",
  "messianic-hebraic": "Hebraic",
  "plain-global": "Global",
};

const CODE_TO_SLUG = {
  AIBM: "clear-modern",
  AIBL: "anchor-literal",
  AIBP: "patristic-byzantine",
  AIBC: "catholic-literary",
  AIBH: "messianic-hebraic",
  AIBG: "plain-global",
};

const SLUG_TO_CODE = {
  "clear-modern": "AIBM",
  "anchor-literal": "AIBL",
  "patristic-byzantine": "AIBP",
  "catholic-literary": "AIBC",
  "messianic-hebraic": "AIBH",
  "plain-global": "AIBG",
};

const state = {
  bundle: null,
  prism: null,
  plans: null,
  bookCache: new Map(),
  page: "home", // 'home' | 'read' | 'plans' | 'editions' | 'methodology'
  facetIdx: 0, // 0..5 around the 6-sided Axiom Hexagon (0 = AIBM Main)
  versionSlug: "clear-modern", // Global active AIB edition across the entire site
  specimenIdx: 0,
  compareSpecimenIdx: 0,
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
  const pathClean = window.location.pathname.replace(/\/+$/, "");
  const pg =
    p.get("page") ||
    (pathClean === "/privacy" ? "privacy" : pathClean === "/terms" ? "terms" : null);
  if (["home", "read", "plans", "editions", "methodology", "privacy", "terms"].includes(pg)) state.page = pg;
  if (state.plans) state.plans.readUrlFilters(p);
  if (p.get("book")) state.book = p.get("book").toUpperCase();
  const ch = parseInt(p.get("ch") ?? "", 10);
  if (ch >= 1) state.chapter = ch;

  // Support clean `?edition=AIBM` as well as legacy `?version=` / `?facet=`
  const ed = (p.get("edition") || "").toUpperCase();
  if (CODE_TO_SLUG[ed]) {
    state.versionSlug = CODE_TO_SLUG[ed];
    state.facetIdx = FACET_ORDER.indexOf(state.versionSlug);
  } else {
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
  }

  if (p.get("flow") === "0") state.flowing = false;
  if (p.get("compare") === "1") state.compareAll = true;
}

function syncUrl(push = false) {
  const p = new URLSearchParams();
  const basePath =
    state.page === "privacy" ? "/privacy" : state.page === "terms" ? "/terms" : "/";
  if (!["home", "privacy", "terms"].includes(state.page)) p.set("page", state.page);
  if (state.versionSlug !== "clear-modern") {
    p.set("edition", SLUG_TO_CODE[state.versionSlug] || "AIBM");
  }
  if (state.page === "read") {
    p.set("book", state.book);
    p.set("ch", String(state.chapter));
    if (!state.flowing) p.set("flow", "0");
    if (state.compareAll) p.set("compare", "1");
  } else if (state.page === "plans" && state.plans) {
    state.plans.writeUrlFilters(p);
  }
  const qs = p.toString();
  const next = `${basePath}${qs ? `?${qs}` : ""}${window.location.hash}`;
  if (push) window.history.pushState(null, "", next);
  else window.history.replaceState(null, "", next);
}

/* ==========================================================================
   Centralized Global Active Edition Switcher (Top Header + 3D Hexagon + All Pages)
   ========================================================================== */
function syncGlobalEditionPickerDom() {
  const sel = document.getElementById("global-edition-select");
  const wrap = document.getElementById("global-edition-control");
  if (sel && sel.value !== state.versionSlug) {
    sel.value = state.versionSlug;
  }
  if (wrap) {
    wrap.dataset.isMain = String(state.versionSlug === "clear-modern");
  }
}

async function setActiveEdition(slug, { pushUrl = false, animateHex = false } = {}) {
  if (!FACET_ORDER.includes(slug)) slug = "clear-modern";
  state.versionSlug = slug;
  state.facetIdx = FACET_ORDER.indexOf(slug);

  syncGlobalEditionPickerDom();
  if (state.prism) {
    state.prism.selectFacet(state.facetIdx, animateHex);
  }
  syncUrl(pushUrl);

  renderHeroVerse(true);
  renderEditionsPage();
  if (state.page === "read") {
    await renderReader();
  }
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
    const progress = scrolled / scrollable;

    prism.setScrollProgress(progress);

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
   Act I & II: Calm Living Verse Stage + Grouped Main vs WIP Ledger
   ========================================================================== */
function getHeroPassages() {
  const specimens = state.bundle?.specimens || [];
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
  const activeSlug = FACET_ORDER[state.facetIdx] || "clear-modern";
  const flMeta = facets.find((f) => f.slug === activeSlug) || facets[0];
  const isMain = activeSlug === "clear-modern";
  const numerals = ["I", "II", "III", "IV", "V", "VI"];

  // Active Edition Header Pill inside the Verse Stage
  const pillEl = document.getElementById("hero-edition-pill");
  if (pillEl && flMeta) {
    const badgeHtml = isMain
      ? `<span class="edition-role-badge main">★ Main Bible</span>`
      : `<span class="edition-role-badge wip">WIP Preview</span>`;
    const titleLabel = isMain ? "AIBM — AIB Modern" : `${flMeta.short_code} — ${flMeta.display_name}`;
    pillEl.innerHTML = `${badgeHtml} <span>${esc(titleLabel)}</span>`;
  }

  const resetBtn = document.getElementById("hero-reset-main-btn");
  if (resetBtn) {
    resetBtn.hidden = isMain;
  }

  // Primary Hero Read CTA adapts cleanly to Main vs WIP Preview
  const primaryReadBtn = document.getElementById("hero-primary-read-btn");
  if (primaryReadBtn && flMeta) {
    primaryReadBtn.textContent = isMain
      ? "Read Main Bible (AIBM) →"
      : `Read ${flMeta.short_code} Samples (Galatians) →`;
  }

  // Passage selector tabs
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

  // English verse for the active Edition
  const flVerses = cur.sp.flavors?.[activeSlug]?.verses || cur.sp.flavors?.["clear-modern"]?.verses || {};
  const englishCombined = cur.verses.map((v) => flVerses[v] || "").filter(Boolean).join(" ");

  const quoteEl = document.getElementById("hero-english-quote");
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (animateWords && !reduced) {
    const words = englishCombined.split(/\s+/);
    quoteEl.innerHTML = words
      .map(
        (w, i) =>
          `<span class="verse-word-anim" style="animation-delay:${Math.min(i * 15, 360)}ms">${esc(w)}</span>`
      )
      .join(" ");
  } else {
    quoteEl.textContent = englishCombined;
  }

  document.getElementById("hero-verse-ref").textContent = cur.ref;
  document.getElementById("hero-axiom-tag").textContent = flMeta?.tagline || "";

  // Act II: Clearly separated Main Dedicated Bible vs 5 Specialized WIP Previews
  const ledgerEl = document.getElementById("six-facets-ledger");
  if (ledgerEl) {
    const mainFl = facets.find((x) => x.slug === "clear-modern");
    const wipRows = FACET_ORDER.slice(1)
      .map((slug, offset) => {
        const idx = offset + 1;
        const f = facets.find((x) => x.slug === slug);
        if (!f) return "";
        return `
          <button type="button" class="ledger-row" data-facet-idx="${idx}" aria-pressed="${idx === state.facetIdx}">
            <span class="ledger-num">${numerals[idx]}</span>
            <span class="ledger-code">${esc(f.short_code)}</span>
            <span class="ledger-desc"><strong>${esc(f.display_name)}</strong> — ${esc(f.tagline)}</span>
            <span class="ledger-state">WIP · Samples</span>
          </button>
        `;
      })
      .join("");

    ledgerEl.innerHTML = `
      <p class="ledger-group-title">★ Dedicated Main Bible (Active Full-Canon Focus)</p>
      <button type="button" class="ledger-row is-main-row" data-facet-idx="0" aria-pressed="${state.facetIdx === 0}">
        <span class="ledger-num">I</span>
        <span class="ledger-code">AIBM</span>
        <span class="ledger-desc"><strong>AIB Modern</strong> — ${esc(mainFl?.tagline || "")}</span>
        <span class="ledger-state">Main Bible</span>
      </button>
      <p class="ledger-group-title">Five Specialized Axiom Previews (Work-in-Progress Samples)</p>
      ${wipRows}
    `;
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
   Page 3: Dedicated "6 Editions" Page — Main Spotlight + Comparison + 5 WIP Cards
   ========================================================================== */
function renderEditionsPage() {
  if (!state.bundle) return;
  const flavors = state.bundle.flavors || [];
  const corpus = state.bundle.corpus || {};
  const books = state.bundle.books || [];
  const passages = getHeroPassages();

  const mainFl = flavors.find((f) => f.slug === "clear-modern");
  const spotlightEl = document.getElementById("editions-main-spotlight");
  if (spotlightEl && mainFl) {
    const allComplete = books.length === 66 && books.every((b) => b.is_complete);
    const completeNames = allComplete
      ? "All 66 canonical books — Genesis through Revelation (1,189 chapters)"
      : books
          .filter((b) => b.translated_chapters > 0)
          .map((b) => (b.is_complete ? b.name : `${b.name} (${b.translated_chapters}/${b.chapter_count})`))
          .join(", ");

    const glossaryHtml = Object.entries(mainFl.glossary_rules || {})
      .slice(0, 6)
      .map(([k, v]) => `<span class="glossary-chip"><strong>${esc(k)}</strong> → ${esc(v)}</span>`)
      .join("");

    const axiomsHtml = (mainFl.axioms || [])
      .map((ax) => `<li>${esc(ax)}</li>`)
      .join("");

    spotlightEl.innerHTML = `
      <article class="main-edition-card">
        <div>
          <div>
            <span class="edition-role-badge main">★ Dedicated Main Edition · Active Release</span>
          </div>
          <h3 class="main-edition-title">AIB Modern (<code>AIBM</code>)</h3>
          <p class="main-edition-meta">
            ${esc(mainFl.tradition_family)} · Manuscripts: <code>${esc(mainFl.source_edition_nt)}</code> (Greek NT) &amp; <code>${esc(mainFl.source_edition_ot)}</code> (Hebrew OT) · Reading Level: ${esc(mainFl.target_reading_grade)}
          </p>
          <p class="main-edition-creed">${esc(mainFl.creed_summary)}</p>
          <p style="font-size:14px; color:var(--ink-secondary); margin:0 0 18px;">
            <strong>Published right now (${(corpus.aibm_verses_published || 0).toLocaleString()} verses):</strong>
            ${esc(completeNames)}.
          </p>
          <div class="hero-cta-row">
            <button type="button" class="btn-editorial solid" data-read-version="clear-modern" data-read-book="MRK">
              ${state.versionSlug === "clear-modern" ? "Read Main Bible (AIBM) →" : "Switch to AIBM & Read →"}
            </button>
            <a href="./downloads/AIBM_en.txt" download class="btn-editorial outline">↓ AIBM .txt</a>
            <a href="./downloads/AIBM_en.compact.json" download class="btn-editorial outline">↓ AIBM .json</a>
            <a href="./downloads/AIBM_en.usfm" download class="btn-editorial outline">↓ AIBM .usfm</a>
          </div>
        </div>

        <div>
          <p class="ledger-group-title" style="margin-top:0;">Published AIBM Translation Axioms</p>
          <ul class="axiom-checklist">${axiomsHtml}</ul>
          <div class="glossary-chip-wrap">${glossaryHtml}</div>
        </div>
      </article>
    `;
  }

  // Interactive 6-Edition Side-by-Side Comparison
  if (passages.length) {
    const cur = passages[state.compareSpecimenIdx % passages.length];
    document.getElementById("editions-compare-tabs").innerHTML = passages
      .map(
        (p, idx) => `
        <button type="button" class="passage-tab" data-compare-specimen="${idx}" aria-pressed="${idx === state.compareSpecimenIdx}">
          ${esc(p.ref)}
        </button>
      `
      )
      .join("");

    const origEl = document.getElementById("editions-compare-orig");
    origEl.textContent = cur.verses.map((v) => cur.sp.root_verses[v] || "").join(" ");
    origEl.dir = cur.sp.rtl ? "rtl" : "ltr";
    origEl.lang = cur.sp.rtl ? "he" : "grc";

    document.getElementById("editions-compare-tbody").innerHTML = FACET_ORDER
      .map((slug) => {
        const f = flavors.find((x) => x.slug === slug);
        if (!f) return "";
        const isMain = slug === "clear-modern";
        const isSelected = slug === state.versionSlug;
        const versesObj = cur.sp.flavors?.[slug]?.verses || {};
        const combined = cur.verses.map((v) => versesObj[v] || "").filter(Boolean).join(" ");
        const badge = isMain
          ? `<span class="edition-role-badge main">★ Main Bible</span>`
          : `<span class="edition-role-badge wip">WIP Preview</span>`;
        const targetBook = isMain ? "MRK" : "GAL";

        return `
          <tr class="${isSelected ? "is-selected-edition" : ""}">
            <td data-label="Edition">
              <div style="display:flex; flex-direction:column; gap:5px; align-items:flex-start;">
                <strong>${esc(f.short_code)} · ${esc(isMain ? "AIB Modern" : f.display_name)}</strong>
                ${badge}
              </div>
            </td>
            <td data-label="Guiding Axiom" style="font-size:13.5px; color:var(--ink-secondary); max-inline-size:32ch;">
              ${esc(f.tagline)}
            </td>
            <td data-label="Translation">
              <div class="compare-verse-prose">${esc(combined)}</div>
            </td>
            <td data-label="Action" class="num">
              <button type="button" class="axiom-sample-link" data-read-version="${esc(slug)}" data-read-book="${targetBook}">
                ${isMain ? "Read AIBM →" : `Read ${esc(f.short_code)} Sample →`}
              </button>
            </td>
          </tr>
        `;
      })
      .join("");
  }

  // 5 WIP Specialized Preview Cards
  const wipGrid = document.getElementById("editions-wip-grid");
  if (wipGrid) {
    wipGrid.innerHTML = FACET_ORDER.slice(1)
      .map((slug) => {
        const f = flavors.find((x) => x.slug === slug);
        if (!f) return "";
        const isSelected = slug === state.versionSlug;
        const glossaryHtml = Object.entries(f.glossary_rules || {})
          .slice(0, 4)
          .map(([k, v]) => `<span class="glossary-chip"><strong>${esc(k)}</strong> → ${esc(v)}</span>`)
          .join("");

        return `
          <article class="wip-edition-card ${isSelected ? "is-selected-edition" : ""}">
            <div>
              <span class="edition-role-badge wip">WIP Preview · Samples Ready</span>
              <h3 class="wip-card-title">${esc(f.short_code)} — ${esc(f.display_name)}</h3>
              <p class="wip-card-tradition">
                ${esc(f.tradition_family)} · NT Base: <code>${esc(f.source_edition_nt)}</code>
              </p>
              <p class="wip-card-tagline">${esc(f.creed_summary)}</p>
              <div class="wip-scope-box">
                <strong>Available Samples:</strong> Galatians 1–6 (full book), Philemon 1, John 1:1–5, John 3:16–21, Philippians 2:5–11 &amp; Psalm 23.
              </div>
              <div class="glossary-chip-wrap">${glossaryHtml}</div>
            </div>

            <div class="wip-card-actions">
              <button type="button" class="btn-editorial outline" data-read-version="${esc(slug)}" data-read-book="GAL">
                Switch &amp; Read Galatians 1 →
              </button>
              <a href="./downloads/${esc(f.short_code)}_en_samples.txt" download class="pane-action">
                ↓ Sample .txt
              </a>
            </div>
          </article>
        `;
      })
      .join("");
  }
}

/* ==========================================================================
   Act III & How It Works Data Hydration
   ========================================================================== */
function renderDownloadsAndMethodology() {
  if (!state.bundle) return;
  const books = state.bundle.books || [];

  const sampleSpec = state.bundle.specimens.find((s) => s.id === "jhn-1-1-5") || state.bundle.specimens[0];
  const sampleVerses = sampleSpec?.flavors?.["clear-modern"]?.verses || {};

  const txtSample = [
    "# AIB Modern (AIBM) — Dedicated Main Edition of the Axiom Interpretive Bible",
    "# License: CC0 1.0 Universal (Public Domain — Free for any use)",
    "",
    "== John 1 ==",
    ...Object.entries(sampleVerses).map(([v, t]) => `JHN 1:${v}\t${t}`),
  ].join("\n");
  document.getElementById("preview-txt-sheet").textContent = txtSample;

  const jsonObj = {
    edition: "AIBM",
    role: "Main Dedicated Edition",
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

  document.getElementById("home-books-tbody").innerHTML = books
    .map((b) => {
      const scope = b.is_complete
        ? (b.multi_flavor_sample ? "Complete in AIBM (+ All 5 WIP Editions)" : "Complete Book in AIBM (Main)")
        : `AIBM In Progress (${b.translated_chapters} of ${b.chapter_count} chapters)`;
      return `
        <tr>
          <td data-label="Book">
            <button type="button" class="book-jump-link" data-open-book="${esc(b.code)}">
              ${esc(b.name)}
            </button>
          </td>
          <td data-label="Chapters" class="num">${b.translated_chapters} / ${b.chapter_count}</td>
          <td data-label="Verses" class="num">${b.translated_verses.toLocaleString()}</td>
          <td data-label="Availability">${esc(scope)}</td>
          <td data-label="Direct Files" class="num">
            <a href="${esc(b.downloads.txt)}" download class="file-link">.txt</a>
            <a href="${esc(b.downloads.json)}" download class="file-link">.json</a>
            <a href="${esc(b.downloads.usfm)}" download class="file-link">.usfm</a>
          </td>
        </tr>
      `;
    })
    .join("");

  if (sampleSpec) {
    document.getElementById("fig2-blind-sample").textContent = sampleSpec.blind_packet_preview;
  }

  const ec = state.bundle.economics;
  const maxUsd = Math.max(64, ec.full_bible_1x_flex_usd);
  const bars = [
    {
      title: "Gospel of Mark (16 chapters · 678 verses)",
      sub: "Measured completed run on Gemini 4 Carbon Flex + Decision 2",
      usd: 0.94,
    },
    {
      title: "Complete Book of Psalms (150 chapters · 2,461 verses)",
      sub: "Measured completed run — All 150 Hebrew Psalms & superscriptions on Carbon Flex + Decision 2",
      usd: 4.83,
    },
    {
      title: "Complete 5-Book Torah (187 chapters · 5,852 verses)",
      sub: "Measured completed run — Genesis through Deuteronomy on Carbon Flex + Decision 2",
      usd: 11.14,
    },
    {
      title: "Complete New Testament (260 chapters · 7,941 verses)",
      sub: "Measured completed run — All 27 Greek NT books on Gemini 4 Carbon Flex + Decision 2",
      usd: ec.nt_1x_flex_usd,
    },
    {
      title: "Complete 66-Book Bible (1,189 chapters · 31,085 verses)",
      sub: "Measured completed run — All 39 Hebrew/Aramaic OT + 27 Greek NT books in AIBM (~$0.0020 / verse)",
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
   Page 2: Serene Book-Grade Scripture Reader (Driven by Top Global Edition Picker)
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
  const isMain = state.versionSlug === "clear-modern";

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
      if (isMain) {
        note = b.is_complete ? "" : ` (${b.translated_chapters}/${b.chapter_count})`;
      } else {
        note = b.multi_flavor_sample ? " ★ Sample" : " (AIBM only)";
      }
      return `<option value="${esc(b.code)}">${esc(b.name)}${esc(note)}</option>`;
    })
    .join("");
  bookSel.value = state.book;

  document.getElementById("reader-dl-link").href = isMain
    ? bkMeta.downloads.txt
    : `./downloads/${activeFl.short_code}_en_samples.txt`;

  const bookData = await loadBookJson(state.book);
  const chList = Object.keys(bookData.chapters || {})
    .map(Number)
    .sort((a, b) => a - b);
  if (!chList.includes(state.chapter)) state.chapter = chList[0] || 1;
  state.plans?.notifyReaderChapter(state.book, state.chapter);

  const chSel = document.getElementById("reader-ch-select");
  chSel.innerHTML = chList.map((c) => `<option value="${c}">Ch. ${c}</option>`).join("");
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
  const makeFootnoteHtml = () => {
    if (!bracket) return "";
    const isSingleVerse = bracket.verse_start === bracket.verse_end;
    const rangeNums = isSingleVerse
      ? `${bracket.verse_start}`
      : `${bracket.verse_start}–${bracket.verse_end}`;
    const noun = isSingleVerse ? `verse ${rangeNums}` : `verses ${rangeNums}`;
    return `
      <footer class="folio-footnotes" id="fn-apparatus" aria-label="Textual footnotes">
        <p class="folio-footnote-item">
          <span class="fn-star-mark" aria-hidden="true">*</span>
          <span><strong>${esc(bookData.name)} ${state.chapter}:${rangeNums}</strong> — Some of the earliest surviving Greek manuscripts do not include ${noun}.</span>
        </p>
      </footer>
    `;
  };

  // Quiet, non-intrusive 1-line edition eyebrow right above the chapter heading
  const editionEyebrowHtml = isMain
    ? `<div class="folio-edition-eyebrow">
         <span class="edition-role-badge main">★ Main Bible</span>
         <span><strong>AIBM · AIB Modern</strong> · CC0 Public Domain</span>
         <span>·</span>
         <a href="./?page=editions" data-nav-page="editions">About our 6 Editions</a>
       </div>`
    : `<div class="folio-edition-eyebrow">
         <span class="edition-role-badge wip">WIP Preview</span>
         <span><strong>${esc(activeFl.short_code)} · ${esc(activeFl.display_name)}</strong></span>
         <span>·</span>
         <button type="button" class="axiom-sample-link" data-switch-version="clear-modern" style="font-size:12.5px;">Switch to Main (AIBM)</button>
         <span>·</span>
         <a href="./?page=editions" data-nav-page="editions">Edition Axioms</a>
       </div>`;

  const sampleJumpButtonsHtml = `
    <div class="wip-jump-grid">
      <button type="button" class="btn-editorial solid" data-jump-sample="GAL:1">Read Galatians 1–6 (All 6 Editions)</button>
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
          ${editionEyebrowHtml}
          <h1 class="folio-title">${esc(bookData.name)} ${state.chapter}</h1>
          <div class="wip-notice-card">
            <h3>6-Edition Parallel Comparison on ${esc(bookData.name)} ${state.chapter} is WIP</h3>
            <p>
              Full-book translation is focused on our dedicated main Bible, <strong>AIB Modern (<code>AIBM</code>)</strong>, first.
              To compare all <strong>6 Editions (<code>AIBM</code> Main + 5 WIP Previews)</strong> side-by-side right now, open any of our completed 6-edition sample chapters:
            </p>
            ${sampleJumpButtonsHtml}
            <div style="margin-top:12px;">
              <button type="button" class="axiom-sample-link" data-exit-compare="1">← Return to reading ${esc(bookData.name)} ${state.chapter} in AIBM</button>
            </div>
          </div>
        </article>
      `;
      return;
    }

    const shownFlavors = FACET_ORDER
      .map((slug) => flavors.find((f) => f.slug === slug))
      .filter((f) => f && chObj.flavors[f.slug]);
    const allV = new Set();
    for (const f of shownFlavors) {
      for (const k of Object.keys(chObj.flavors[f.slug] || {})) allV.add(Number(k));
    }
    const sortedV = [...allV].sort((a, b) => a - b);
    const ths = [
      `<th scope="col" class="v-col-sticky">${esc(bookData.code)} ${state.chapter}</th>`,
      ...shownFlavors.map((f) => {
        const tag = f.slug === "clear-modern" ? " ★ Main" : " (WIP)";
        return `<th scope="col">${esc(f.short_code)} · ${esc(f.slug === "clear-modern" ? "AIB Modern" : f.display_name)}${tag}</th>`;
      }),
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
        <div class="table-wrapper parallel-scroller" tabindex="0" role="region" aria-label="Six-Edition Parallel Scripture Comparison">
          <table class="clean-table parallel-table">
            <thead><tr>${ths}</tr></thead>
            <tbody>${trs}</tbody>
          </table>
        </div>
        ${makeFootnoteHtml()}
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

  // If a WIP edition is active in the Top Picker on an AIBM-only chapter, explain cleanly & offer 1-click actions
  if (!vNums.length) {
    mount.innerHTML = `
      <article class="book-folio">
        ${editionEyebrowHtml}
        <h1 class="folio-title">${esc(bookData.name)} ${state.chapter}</h1>
        <div class="wip-notice-card">
          <h3>${esc(bookData.name)} ${state.chapter} is available in Main Edition (<code>AIBM</code>)</h3>
          <p>
            Full-book translation is focused on <strong>AIB Modern (<code>AIBM</code>)</strong> first.
            <strong>${esc(activeFl.short_code)} (${esc(activeFl.display_name)})</strong> currently includes sample chapters below:
          </p>
          <div class="wip-jump-grid" style="margin-block-end: 12px;">
            <button type="button" class="btn-editorial solid" data-switch-version="clear-modern">
              ★ Read ${esc(bookData.name)} ${state.chapter} in AIBM
            </button>
          </div>
          ${sampleJumpButtonsHtml}
        </div>
      </article>
    `;
    return;
  }

  const partialSampleBanner = (!isMain && aibmCount > vNums.length)
    ? `<div class="wip-notice-card">
         <h3>WIP Passage Sample (${esc(bookData.name)} ${state.chapter}:${vNums[0]}–${vNums[vNums.length - 1]} in ${esc(activeFl.short_code)})</h3>
         <p>
           Showing ${vNums.length} benchmarked verses in <strong>${esc(activeFl.short_code)}</strong>.
         </p>
         <div class="wip-jump-grid">
           <button type="button" class="btn-editorial solid" data-switch-version="clear-modern">★ All ${aibmCount} Verses in AIBM</button>
           <button type="button" class="btn-editorial outline" data-jump-sample="GAL:1">Galatians 1–6 in ${esc(activeFl.short_code)}</button>
         </div>
       </div>`
    : "";

  const hasBracketMarker = Boolean(
    bracket && String(versesMap[String(bracket.verse_start)] || "").includes("[[")
  );
  const renderVerseHtml = (vn) => {
    const raw = esc(versesMap[String(vn)]);
    const star = hasBracketMarker && vn === bracket.verse_start
      ? `<a href="#fn-apparatus" class="fn-star" data-scroll-fn="1" title="See manuscript footnote" aria-label="See manuscript footnote">*</a>`
      : "";
    return `<span class="v-num">${vn}</span>${star}${raw}`;
  };

  const bodyHtml = state.flowing
    ? `<p style="margin:0;">${vNums.map((vn) => `${renderVerseHtml(vn)} `).join("")}</p>`
    : vNums
        .map((vn) => `<div class="folio-verse-block">${renderVerseHtml(vn)}</div>`)
        .join("");

  const prevCh = idx > 0 ? chList[idx - 1] : null;
  const nextCh = idx >= 0 && idx < chList.length - 1 ? chList[idx + 1] : null;
  const footnoteHtml = hasBracketMarker ? makeFootnoteHtml() : "";

  mount.innerHTML = `
    <article class="book-folio">
      ${editionEyebrowHtml}
      <h1 class="folio-title">${esc(bookData.name)} ${state.chapter}</h1>
      ${partialSampleBanner}
      ${bodyHtml}
      ${footnoteHtml}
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
  if (!["home", "read", "plans", "editions", "methodology", "privacy", "terms"].includes(pageName)) pageName = "home";
  state.page = pageName;
  document.getElementById("page-home").hidden = pageName !== "home";
  document.getElementById("page-read").hidden = pageName !== "read";
  const plansEl = document.getElementById("page-plans");
  if (plansEl) plansEl.hidden = pageName !== "plans";
  document.getElementById("page-editions").hidden = pageName !== "editions";
  document.getElementById("page-methodology").hidden = pageName !== "methodology";
  const privEl = document.getElementById("page-privacy");
  if (privEl) privEl.hidden = pageName !== "privacy";
  const termsEl = document.getElementById("page-terms");
  if (termsEl) termsEl.hidden = pageName !== "terms";

  for (const link of document.querySelectorAll(".editorial-nav [data-nav-page]")) {
    if (link.dataset.navPage === pageName) link.setAttribute("aria-current", "page");
    else link.removeAttribute("aria-current");
  }

  syncUrl(push);
  if (!window.location.hash) window.scrollTo({ top: 0, behavior: "instant" });

  if (pageName === "read") {
    await renderReader();
  } else if (pageName === "plans" && state.plans) {
    await state.plans.ensureCatalogLoaded();
    state.plans.renderPlansPage();
  } else if (pageName === "editions") {
    renderEditionsPage();
  }
}

async function init() {
  state.plans = createPlansController({
    getBookName(code) {
      const b = (state.bundle?.books || []).find((x) => x.code === code);
      return b ? b.name : code;
    },
    async onOpenChapterInReader(bookCode, chapter) {
      state.compareAll = false;
      if (state.versionSlug !== "clear-modern") {
        await setActiveEdition("clear-modern", { pushUrl: false, animateHex: false });
      }
      state.book = bookCode;
      state.chapter = chapter;
      await showPage("read", true);
    },
    onFilterUrlSync() {
      if (state.page === "plans") syncUrl(false);
    },
  });

  readUrl();
  state.plans.setupDomListeners();

  for (const el of document.querySelectorAll("[data-store-link]")) {
    const key = el.dataset.storeLink;
    if (MOBILE_STORE_URLS[key]) el.href = MOBILE_STORE_URLS[key];
  }

  const prism = createHexagonPrismScene(document.getElementById("three-hexagon-mount"), {
    async onFacetSelect(_facet, idx) {
      stopVerseAutoCycle();
      const slug = FACET_ORDER[idx] || "clear-modern";
      await setActiveEdition(slug, { pushUrl: false, animateHex: false });
    },
  });
  state.prism = prism;

  setupMastheadHeightObserver();
  setupThemeAndMotion(prism);
  setupScrollWhoosh(prism);

  const res = await fetch("./data/site-bundle.json");
  state.bundle = await res.json();

  syncGlobalEditionPickerDom();
  prism.selectFacet(state.facetIdx, false);
  renderHeroVerse(false);
  renderEditionsPage();
  renderDownloadsAndMethodology();
  startVerseAutoCycle();

  // Persistent Top Global Active Edition Picker
  document.getElementById("global-edition-select").addEventListener("change", async (e) => {
    stopVerseAutoCycle();
    state.compareAll = false;
    await setActiveEdition(e.target.value, { pushUrl: true, animateHex: false });
  });

  // Hero Primary Read CTA
  document.getElementById("hero-primary-read-btn").addEventListener("click", async () => {
    state.compareAll = false;
    if (state.versionSlug !== "clear-modern") {
      state.book = "GAL";
      state.chapter = 1;
    }
    await showPage("read", true);
  });

  // Hero Reset to Main (AIBM) button
  document.getElementById("hero-reset-main-btn").addEventListener("click", async () => {
    stopVerseAutoCycle();
    await setActiveEdition("clear-modern", { pushUrl: false, animateHex: false });
  });

  // Global delegated clicks
  document.addEventListener("click", async (e) => {
    const navEl = e.target.closest("[data-nav-page]");
    if (navEl) {
      e.preventDefault();
      window.location.hash = "";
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

    const cmpSpBtn = e.target.closest("[data-compare-specimen]");
    if (cmpSpBtn) {
      state.compareSpecimenIdx = Number(cmpSpBtn.dataset.compareSpecimen);
      renderEditionsPage();
      return;
    }

    const facetBtn = e.target.closest("[data-facet-idx]");
    if (facetBtn) {
      stopVerseAutoCycle();
      const idx = Number(facetBtn.dataset.facetIdx);
      const slug = FACET_ORDER[idx] || "clear-modern";
      await setActiveEdition(slug, { pushUrl: false, animateHex: false });
      return;
    }

    const readVerBtn = e.target.closest("[data-read-version]");
    if (readVerBtn) {
      const slug = readVerBtn.dataset.readVersion;
      state.book = readVerBtn.dataset.readBook || (slug === "clear-modern" ? "MRK" : "GAL");
      state.chapter = 1;
      state.compareAll = false;
      await setActiveEdition(slug, { pushUrl: false, animateHex: false });
      await showPage("read", true);
      return;
    }

    const swVer = e.target.closest("[data-switch-version]");
    if (swVer) {
      state.compareAll = false;
      await setActiveEdition(swVer.dataset.switchVersion, { pushUrl: true, animateHex: false });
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
      await setActiveEdition("clear-modern", { pushUrl: false, animateHex: false });
      state.book = openBk.dataset.openBook;
      state.chapter = 1;
      state.compareAll = false;
      await showPage("read", true);
      return;
    }

    if (e.target.closest("[data-scroll-fn]")) {
      e.preventDefault();
      document.getElementById("fn-apparatus")?.scrollIntoView({ behavior: "smooth" });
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
    syncGlobalEditionPickerDom();
    prism.selectFacet(state.facetIdx, false);
    renderHeroVerse(false);
    renderEditionsPage();
    await showPage(state.page, false);
  });

  await showPage(state.page, false);
}

init();
