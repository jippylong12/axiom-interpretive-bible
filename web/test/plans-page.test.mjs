import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

import { createPlansController } from "../src/plans-page.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const catalogJson = JSON.parse(
  fs.readFileSync(path.join(__dirname, "../public/data/reading-plans.json"), "utf8")
);

function installMinimalBrowserMocks() {
  const storage = new Map();
  const elements = new Map();
  const makeEl = (id) => ({
    id,
    innerHTML: "",
    textContent: "",
    value: "",
    hidden: false,
    open: false,
    showModal() {
      this.open = true;
    },
    close() {
      this.open = false;
    },
    addEventListener() {},
  });

  for (const id of [
    "plans-catalog-mount",
    "plans-active-banner",
    "plans-status-tabs",
    "plans-count-label",
    "plans-search-input",
    "plans-category-select",
    "plans-duration-select",
    "plans-sort-select",
    "plans-clear-filters-btn",
    "reader-plan-banner-mount",
    "plan-detail-dialog",
    "plan-dialog-kicker",
    "plan-dialog-title",
    "plan-dialog-subtitle",
    "plan-dialog-meta",
    "plan-dialog-days",
    "plan-dialog-close",
  ]) {
    elements.set(id, makeEl(id));
  }

  globalThis.localStorage = {
    getItem: (k) => (storage.has(k) ? storage.get(k) : null),
    setItem: (k, v) => storage.set(k, String(v)),
    removeItem: (k) => storage.delete(k),
  };

  const listeners = { click: [], change: [] };
  globalThis.document = {
    getElementById: (id) => elements.get(id) || null,
    addEventListener: (type, fn) => {
      if (listeners[type]) listeners[type].push(fn);
    },
  };
  globalThis.window = {
    addEventListener() {},
  };
  globalThis.HTMLDialogElement = function HTMLDialogElement() {};
  globalThis.HTMLDialogElement.prototype.closedBy = "any";

  return { storage, elements, listeners };
}

test("ensureCatalogLoaded resets cached promise on transient fetch error and succeeds on retry", async () => {
  installMinimalBrowserMocks();
  let calls = 0;
  globalThis.fetch = async () => {
    calls += 1;
    if (calls === 1) {
      throw new Error("Transient offline error");
    }
    return {
      ok: true,
      async json() {
        return catalogJson;
      },
    };
  };

  const controller = createPlansController({
    getBookName: (c) => c,
    onOpenChapterInReader: async () => {},
  });

  await assert.rejects(() => controller.ensureCatalogLoaded(), /Transient offline error/);
  const loaded = await controller.ensureCatalogLoaded();
  assert.equal(loaded.plan_count, 60);
  assert.equal(calls, 2);
});

test("renderReaderPlanBanner prefers incomplete pass-2 day in bible-mcheyne-365 when pass-1 MAT 1 is already completed", async () => {
  const { storage, elements } = installMinimalBrowserMocks();
  globalThis.fetch = async () => ({
    ok: true,
    async json() {
      return catalogJson;
    },
  });

  const mcheyne = catalogJson.plans.find((p) => p.id === "bible-mcheyne-365");
  const mat1Days = mcheyne.days
    .filter((d) => d.chapters.some((c) => c.book_code === "MAT" && c.chapter === 1))
    .map((d) => d.day_number);
  assert.equal(mat1Days.length, 2);

  const now = Date.now();
  storage.set(
    "aib-reading-plans-v1",
    JSON.stringify({
      activePlanId: "bible-mcheyne-365",
      plans: {
        "bible-mcheyne-365": {
          enrolled: true,
          startedAt: now,
          completed: { [`${mat1Days[0]}:MAT:1`]: now },
        },
      },
    })
  );

  const controller = createPlansController({
    getBookName: (c) => (c === "MAT" ? "Matthew" : c),
    onOpenChapterInReader: async () => {},
  });
  await controller.ensureCatalogLoaded();
  controller.notifyReaderChapter("MAT", 1);

  const bannerHtml = elements.get("reader-plan-banner-mount").innerHTML;
  assert.match(bannerHtml, new RegExp(`data-plan-day="${mat1Days[1]}"`));
  assert.match(bannerHtml, /Mark Matthew 1 Complete/);
});

test("partial Day-1 completion keeps projected finish date steady and resetting second plan does not resurrect completed plan", async () => {
  const { storage, elements, listeners } = installMinimalBrowserMocks();
  globalThis.fetch = async () => ({
    ok: true,
    async json() {
      return catalogJson;
    },
  });

  const now = Date.now();
  const triduum = catalogJson.plans.find((p) => p.id === "easter-triduum-3");
  const day1Ch0 = triduum.days[0].chapters[0];

  // Start easter-triduum-3 with 0 readings complete and capture initial Est. finish label
  storage.set(
    "aib-reading-plans-v1",
    JSON.stringify({
      activePlanId: "easter-triduum-3",
      plans: {
        "easter-triduum-3": {
          enrolled: true,
          startedAt: now,
          completed: {},
        },
      },
    })
  );

  const controller = createPlansController({
    getBookName: (c) => c,
    onOpenChapterInReader: async () => {},
  });
  controller.setupDomListeners();
  await controller.ensureCatalogLoaded();
  controller.renderPlansPage();

  const initialBanner = elements.get("plans-active-banner").innerHTML;
  const initialEstMatch = initialBanner.match(/Est\. finish [A-Za-z]+ \d+, \d{4}/);
  assert.ok(initialEstMatch, "Expected initial Est. finish label");

  // Complete 1 of 2 Day-1 readings -> Est. finish must remain identical
  const fireClick = async (dataset) => {
    const target = {
      dataset,
      closest(sel) {
        const attr = sel.replace(/^\[data-/, "").replace(/\]$/, "");
        const camel = attr.replace(/-([a-z])/g, (_, c) => c.toUpperCase());
        return Object.hasOwn(dataset, camel) ? this : null;
      },
    };
    for (const fn of listeners.click) {
      await fn({ target });
    }
  };

  await fireClick({
    planToggleCh: "easter-triduum-3",
    planDay: "1",
    planBook: day1Ch0.book_code,
    planCh: String(day1Ch0.chapter),
    planNext: "1",
  });

  const partialBanner = elements.get("plans-active-banner").innerHTML;
  assert.ok(
    partialBanner.includes(initialEstMatch[0]),
    `Expected partial Day 1 banner to keep '${initialEstMatch[0]}', got: ${partialBanner}`
  );

  // Complete all 3 days of easter-triduum-3, then start gospels-30 and reset gospels-30
  for (const d of triduum.days) {
    for (const ch of d.chapters) {
      await fireClick({
        planToggleCh: "easter-triduum-3",
        planDay: String(d.day_number),
        planBook: ch.book_code,
        planCh: String(ch.chapter),
        planNext: "1",
      });
    }
  }

  await fireClick({ planStart: "gospels-30" });
  await fireClick({ planResetConfirm: "gospels-30" });

  const persisted = JSON.parse(storage.get("aib-reading-plans-v1"));
  assert.equal(persisted.activePlanId, null);
  assert.equal(elements.get("plans-active-banner").hidden, true);
  assert.match(elements.get("plans-catalog-mount").innerHTML, /Completed ✓/);
});
