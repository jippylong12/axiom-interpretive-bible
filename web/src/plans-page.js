/**
 * 60-Plan Offline Bible Reading Plans Tracker for aibproject.org.
 * Stores enrollment, start dates, and completed chapter timestamps 100% locally in localStorage.
 */

const STORAGE_KEY = "aib-reading-plans-v1";

const DURATION_RANGES = {
  any: [1, 3650],
  "3-10": [3, 10],
  "14-30": [14, 30],
  "40-90": [40, 90],
  "120-365": [120, 365],
};

function esc(str) {
  return String(str ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

function loadStoredState() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return { activePlanId: null, plans: {} };
    const parsed = JSON.parse(raw);
    return {
      activePlanId: typeof parsed.activePlanId === "string" ? parsed.activePlanId : null,
      plans: parsed.plans && typeof parsed.plans === "object" ? parsed.plans : {},
    };
  } catch (_) {
    return { activePlanId: null, plans: {} };
  }
}

function saveStoredState(nextState) {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(nextState));
  } catch (_) {}
}

function toLocalDayKey(epochMs) {
  const d = new Date(epochMs);
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

function formatShortDate(epochMs) {
  return new Date(epochMs).toLocaleDateString("en-US", {
    month: "short",
    day: "numeric",
    year: "numeric",
  });
}

function computeStreakDays(plan, completedMap, nowMs) {
  const completedDayDates = new Set();
  for (const day of plan.days) {
    if (!day.chapters.length) continue;
    let allDone = true;
    let maxTs = 0;
    for (const ch of day.chapters) {
      const ts = completedMap[`${day.day_number}:${ch.book_code}:${ch.chapter}`];
      if (!ts) {
        allDone = false;
        break;
      }
      if (ts > maxTs) maxTs = ts;
    }
    if (allDone && maxTs > 0) {
      completedDayDates.add(toLocalDayKey(maxTs));
    }
  }
  if (!completedDayDates.size) return 0;

  const cursorDate = new Date(nowMs);
  cursorDate.setHours(12, 0, 0, 0);
  const todayKey = toLocalDayKey(cursorDate.getTime());
  if (!completedDayDates.has(todayKey)) {
    cursorDate.setDate(cursorDate.getDate() - 1);
    if (!completedDayDates.has(toLocalDayKey(cursorDate.getTime()))) {
      return 0;
    }
  }

  let streak = 0;
  while (completedDayDates.has(toLocalDayKey(cursorDate.getTime()))) {
    streak += 1;
    cursorDate.setDate(cursorDate.getDate() - 1);
  }
  return streak;
}

export function createPlansController({ getBookName, onOpenChapterInReader, onFilterUrlSync }) {
  let catalogDoc = null;
  let loadPromise = null;
  let stored = loadStoredState();
  let inspectedPlanId = null;
  let pendingResetConfirm = false;
  let readerContextPlanDay = null; // { planId, dayNumber }

  const filters = {
    query: "",
    status: "all", // 'all' | 'in-progress' | 'completed'
    category: "all",
    duration: "any",
    sort: "recommended", // 'recommended' | 'shortest' | 'longest' | 'recent' | 'title'
  };

  async function ensureCatalogLoaded() {
    if (catalogDoc) return catalogDoc;
    if (!loadPromise) {
      loadPromise = fetch("./data/reading-plans.json")
        .then((res) => {
          if (!res.ok) throw new Error("Failed to load reading-plans.json");
          return res.json();
        })
        .then((doc) => {
          catalogDoc = doc;
          return doc;
        })
        .catch((err) => {
          loadPromise = null;
          throw err;
        });
    }
    return loadPromise;
  }

  function readUrlFilters(searchParams) {
    filters.query = searchParams.get("pq") || "";
    const st = searchParams.get("pstatus") || "all";
    filters.status = ["all", "in-progress", "completed"].includes(st) ? st : "all";
    const cat = searchParams.get("pcat") || "all";
    filters.category = [
      "all",
      "whole-bible",
      "new-testament",
      "wisdom",
      "old-testament",
      "topical",
      "seasonal",
    ].includes(cat)
      ? cat
      : "all";
    const len = searchParams.get("plen") || "any";
    filters.duration = Object.hasOwn(DURATION_RANGES, len) ? len : "any";
    const srt = searchParams.get("psort") || "recommended";
    filters.sort = ["recommended", "shortest", "longest", "recent", "title"].includes(srt)
      ? srt
      : "recommended";
  }

  function writeUrlFilters(searchParams) {
    if (filters.query.trim()) searchParams.set("pq", filters.query.trim());
    if (filters.status !== "all") searchParams.set("pstatus", filters.status);
    if (filters.category !== "all") searchParams.set("pcat", filters.category);
    if (filters.duration !== "any") searchParams.set("plen", filters.duration);
    if (filters.sort !== "recommended") searchParams.set("psort", filters.sort);
  }

  function buildSummary(plan, nowMs = Date.now()) {
    const rec = stored.plans[plan.id] || { enrolled: false, startedAt: null, completed: {} };
    const completedMap = rec.completed || {};
    let totalReadingsCount = 0;
    let completedReadingsCount = 0;
    let completedDaysCount = 0;
    let nextIncompleteDayNumber = plan.total_days;
    let foundIncompleteDay = false;
    let nextReading = null;

    let minTs = null;
    let maxTs = null;
    let maxCompletedDayTs = null;

    for (const day of plan.days) {
      let dayAllDone = day.chapters.length > 0;
      let dayMaxTs = null;
      for (const ch of day.chapters) {
        totalReadingsCount += 1;
        const key = `${day.day_number}:${ch.book_code}:${ch.chapter}`;
        const ts = completedMap[key];
        if (ts) {
          completedReadingsCount += 1;
          if (minTs === null || ts < minTs) minTs = ts;
          if (maxTs === null || ts > maxTs) maxTs = ts;
          if (dayMaxTs === null || ts > dayMaxTs) dayMaxTs = ts;
        } else {
          dayAllDone = false;
          if (!nextReading) {
            nextReading = {
              dayNumber: day.day_number,
              bookCode: ch.book_code,
              chapter: ch.chapter,
              dayLabel: day.label,
            };
          }
        }
      }
      if (dayAllDone) {
        completedDaysCount += 1;
        if (dayMaxTs !== null && (maxCompletedDayTs === null || dayMaxTs > maxCompletedDayTs)) {
          maxCompletedDayTs = dayMaxTs;
        }
      } else if (!foundIncompleteDay) {
        foundIncompleteDay = true;
        nextIncompleteDayNumber = day.day_number;
      }
    }

    if (!nextReading && plan.days.length && plan.days[0].chapters.length) {
      const d0 = plan.days[0];
      const c0 = d0.chapters[0];
      nextReading = {
        dayNumber: d0.day_number,
        bookCode: c0.book_code,
        chapter: c0.chapter,
        dayLabel: d0.label,
      };
    }

    const isEnrolled = Boolean(rec.enrolled) || completedReadingsCount > 0;
    const isActive = stored.activePlanId === plan.id;
    const isCompleted =
      totalReadingsCount > 0 &&
      completedReadingsCount >= totalReadingsCount &&
      completedDaysCount >= plan.total_days;
    const isInProgress = isEnrolled && !isCompleted;
    const progressPercent =
      totalReadingsCount > 0
        ? Math.min(100, Math.max(0, Math.round((completedReadingsCount / totalReadingsCount) * 100)))
        : 0;

    const startedAt = [rec.startedAt, minTs].filter((v) => typeof v === "number" && v > 0).sort((a, b) => a - b)[0] || null;
    const lastReadAt = maxTs || null;
    const completedAt = isCompleted ? lastReadAt || startedAt || nowMs : null;
    const streakDays = computeStreakDays(plan, completedMap, nowMs);

    let projectedFinishMs = null;
    if (isInProgress) {
      const remaining = Math.max(0, plan.total_days - completedDaysCount);
      const todayKey = toLocalDayKey(nowMs);
      const completedDayToday = maxCompletedDayTs ? toLocalDayKey(maxCompletedDayTs) === todayKey : false;
      const offsetDays = remaining <= 0 ? 0 : completedDayToday ? remaining : Math.max(0, remaining - 1);
      const proj = new Date(nowMs);
      proj.setHours(12, 0, 0, 0);
      proj.setDate(proj.getDate() + offsetDays);
      projectedFinishMs = proj.getTime();
    }

    return {
      plan,
      completedMap,
      isEnrolled,
      isActive,
      isCompleted,
      isInProgress,
      totalReadingsCount,
      completedReadingsCount,
      completedDaysCount,
      totalDays: plan.total_days,
      progressPercent,
      nextIncompleteDayNumber,
      nextReading,
      startedAt,
      lastReadAt,
      completedAt,
      projectedFinishMs,
      streakDays,
    };
  }

  function formatMetadataLine(summary, nowMs = Date.now()) {
    const parts = [];
    if (summary.startedAt) {
      parts.push(`Started ${formatShortDate(summary.startedAt)}`);
    }
    if (summary.lastReadAt) {
      const todayKey = toLocalDayKey(nowMs);
      const yest = new Date(nowMs);
      yest.setDate(yest.getDate() - 1);
      const lastKey = toLocalDayKey(summary.lastReadAt);
      if (lastKey === todayKey) parts.push("Last read Today");
      else if (lastKey === toLocalDayKey(yest.getTime())) parts.push("Last read Yesterday");
      else parts.push(`Last read ${formatShortDate(summary.lastReadAt)}`);
    }
    if (summary.isCompleted && summary.completedAt) {
      parts.push(`Completed ${formatShortDate(summary.completedAt)} ✓`);
    } else if (summary.projectedFinishMs) {
      parts.push(`Est. finish ${formatShortDate(summary.projectedFinishMs)}`);
    }
    return parts.join(" · ");
  }

  function getAllSummaries() {
    if (!catalogDoc) return [];
    const nowMs = Date.now();
    return (catalogDoc.plans || []).map((p) => buildSummary(p, nowMs));
  }

  function getActiveSummary(summaries) {
    if (!summaries.length) return null;
    return summaries.find((s) => s.isActive) || null;
  }

  function filterAndSortSummaries(summaries) {
    const tokens = filters.query
      .trim()
      .toLowerCase()
      .split(/\s+/)
      .filter(Boolean);
    const [minDays, maxDays] = DURATION_RANGES[filters.duration] || DURATION_RANGES.any;

    const matched = summaries.filter((s) => {
      if (filters.status === "in-progress" && !s.isInProgress) return false;
      if (filters.status === "completed" && !s.isCompleted) return false;
      if (filters.category !== "all" && s.plan.category !== filters.category) return false;
      if (s.totalDays < minDays || s.totalDays > maxDays) return false;
      if (!tokens.length) return true;

      const haystack = `${s.plan.title} ${s.plan.subtitle} ${s.plan.category_label} ${s.plan.category} ${s.plan.tags} ${s.totalDays} days ${s.totalDays}d ${s.plan.daily_pace_label}`.toLowerCase();
      return tokens.every((tok) => haystack.includes(tok));
    });

    const sorted = [...matched];
    if (filters.sort === "shortest") {
      sorted.sort((a, b) => a.totalDays - b.totalDays || a.plan.sort_order - b.plan.sort_order);
    } else if (filters.sort === "longest") {
      sorted.sort((a, b) => b.totalDays - a.totalDays || a.plan.sort_order - b.plan.sort_order);
    } else if (filters.sort === "recent") {
      sorted.sort((a, b) => {
        const aTs = a.lastReadAt ?? a.startedAt ?? null;
        const bTs = b.lastReadAt ?? b.startedAt ?? null;
        if (aTs !== null && bTs !== null && aTs !== bTs) return bTs - aTs;
        if (aTs !== null && bTs === null) return -1;
        if (aTs === null && bTs !== null) return 1;
        return a.plan.sort_order - b.plan.sort_order;
      });
    } else if (filters.sort === "title") {
      sorted.sort((a, b) => a.plan.title.localeCompare(b.plan.title) || a.plan.sort_order - b.plan.sort_order);
    } else {
      sorted.sort((a, b) => {
        if (a.isActive !== b.isActive) return a.isActive ? -1 : 1;
        if (a.isInProgress !== b.isInProgress) return a.isInProgress ? -1 : 1;
        if (a.isInProgress && b.isInProgress) {
          const aTs = a.lastReadAt ?? a.startedAt ?? 0;
          const bTs = b.lastReadAt ?? b.startedAt ?? 0;
          if (aTs !== bTs) return bTs - aTs;
        }
        return a.plan.sort_order - b.plan.sort_order;
      });
    }
    return sorted;
  }

  function ensurePlanRecord(planId, nowMs = Date.now()) {
    if (!stored.plans[planId]) {
      stored.plans[planId] = { enrolled: true, startedAt: nowMs, completed: {} };
    } else {
      stored.plans[planId].enrolled = true;
      if (!stored.plans[planId].startedAt) {
        stored.plans[planId].startedAt = nowMs;
      }
      if (!stored.plans[planId].completed) {
        stored.plans[planId].completed = {};
      }
    }
    return stored.plans[planId];
  }

  function enrollAndActivate(planId) {
    const nowMs = Date.now();
    ensurePlanRecord(planId, nowMs);
    stored.activePlanId = planId;
    saveStoredState(stored);
    refreshAllViews();
  }

  function setChapterCompleted(planId, dayNumber, bookCode, chapter, completed) {
    const nowMs = Date.now();
    const rec = ensurePlanRecord(planId, nowMs);
    const key = `${dayNumber}:${bookCode}:${chapter}`;
    if (completed) {
      rec.completed[key] = nowMs;
      if (!stored.activePlanId) stored.activePlanId = planId;
    } else {
      delete rec.completed[key];
    }
    saveStoredState(stored);
    refreshAllViews();
  }

  function setDayCompleted(planId, dayNumber, completed) {
    if (!catalogDoc) return;
    const plan = (catalogDoc.plans || []).find((p) => p.id === planId);
    const day = plan?.days?.find((d) => d.day_number === dayNumber);
    if (!day) return;
    const nowMs = Date.now();
    const rec = ensurePlanRecord(planId, nowMs);
    for (const ch of day.chapters) {
      const key = `${dayNumber}:${ch.book_code}:${ch.chapter}`;
      if (completed) rec.completed[key] = nowMs;
      else delete rec.completed[key];
    }
    if (completed && !stored.activePlanId) stored.activePlanId = planId;
    saveStoredState(stored);
    refreshAllViews();
  }

  function resetPlan(planId) {
    delete stored.plans[planId];
    if (stored.activePlanId === planId) {
      const plansById = new Map((catalogDoc?.plans || []).map((p) => [p.id, p]));
      const nextRemaining = Object.keys(stored.plans).find((id) => {
        if (!stored.plans[id]?.enrolled) return false;
        const plan = plansById.get(id);
        return plan ? buildSummary(plan).isInProgress : true;
      });
      stored.activePlanId = nextRemaining || null;
    }
    pendingResetConfirm = false;
    saveStoredState(stored);
    refreshAllViews();
  }

  function hasActiveFilters() {
    return (
      Boolean(filters.query.trim()) ||
      filters.status !== "all" ||
      filters.category !== "all" ||
      filters.duration !== "any"
    );
  }

  function clearFilters() {
    filters.query = "";
    filters.status = "all";
    filters.category = "all";
    filters.duration = "any";
    onFilterUrlSync?.();
    renderPlansPage();
  }

  function renderPlansPage() {
    const mount = document.getElementById("plans-catalog-mount");
    if (!mount || !catalogDoc) return;

    const allSummaries = getAllSummaries();
    const activeSummary = getActiveSummary(allSummaries);
    const filtered = filterAndSortSummaries(allSummaries);
    const inProgressCount = allSummaries.filter((s) => s.isInProgress).length;
    const completedCount = allSummaries.filter((s) => s.isCompleted).length;

    // Sync toolbar controls
    const searchInput = document.getElementById("plans-search-input");
    if (searchInput && searchInput.value !== filters.query) {
      searchInput.value = filters.query;
    }
    const catSelect = document.getElementById("plans-category-select");
    if (catSelect && catSelect.value !== filters.category) catSelect.value = filters.category;
    const durSelect = document.getElementById("plans-duration-select");
    if (durSelect && durSelect.value !== filters.duration) durSelect.value = filters.duration;
    const sortSelect = document.getElementById("plans-sort-select");
    if (sortSelect && sortSelect.value !== filters.sort) sortSelect.value = filters.sort;

    const clearBtn = document.getElementById("plans-clear-filters-btn");
    if (clearBtn) clearBtn.hidden = !hasActiveFilters();

    const countLabel = document.getElementById("plans-count-label");
    if (countLabel) {
      countLabel.textContent = hasActiveFilters()
        ? `${filtered.length} of ${allSummaries.length} plans`
        : `${allSummaries.length} offline plans`;
    }

    const statusTabsEl = document.getElementById("plans-status-tabs");
    if (statusTabsEl) {
      const tabs = [
        { id: "all", label: `All (${allSummaries.length})` },
        { id: "in-progress", label: inProgressCount > 0 ? `In Progress (${inProgressCount})` : "In Progress" },
        { id: "completed", label: completedCount > 0 ? `Completed (${completedCount})` : "Completed" },
      ];
      statusTabsEl.innerHTML = tabs
        .map(
          (t) => `
          <button type="button" class="plan-status-pill" data-plan-status="${t.id}" aria-pressed="${filters.status === t.id}">
            ${esc(t.label)}
          </button>
        `
        )
        .join("");
    }

    // Active Plan Banner
    const activeBannerEl = document.getElementById("plans-active-banner");
    if (activeBannerEl) {
      if (!activeSummary) {
        activeBannerEl.hidden = true;
        activeBannerEl.innerHTML = "";
      } else {
        activeBannerEl.hidden = false;
        const metaLine = formatMetadataLine(activeSummary);
        const nextRef = activeSummary.nextReading;
        const nextBookName = nextRef ? getBookName(nextRef.bookCode) : "";
        const ratioText = activeSummary.isCompleted
          ? `Completed · ${activeSummary.totalDays} of ${activeSummary.totalDays} days · 100%`
          : `Day ${activeSummary.nextIncompleteDayNumber} of ${activeSummary.totalDays} · ${activeSummary.progressPercent}%`;
        const streakBadge =
          activeSummary.streakDays > 0
            ? `<span class="plan-streak-pill">${activeSummary.streakDays === 1 ? "1-day streak" : `${activeSummary.streakDays}-day streak`}</span>`
            : "";

        activeBannerEl.innerHTML = `
          <div class="plan-active-card">
            <div class="plan-active-top">
              <div>
                <div class="plan-active-kicker-row">
                  <span class="edition-role-badge main">Active Plan</span>
                  <span class="plan-cat-tag">${esc(activeSummary.plan.category_label)}</span>
                  ${streakBadge}
                </div>
                <h2 class="plan-active-title">${esc(activeSummary.plan.title)}</h2>
                <p class="plan-active-ratio">${esc(ratioText)}</p>
                ${metaLine ? `<p class="plan-meta-line">${esc(metaLine)}</p>` : ""}
              </div>
              <div class="plan-active-actions">
                ${
                  !activeSummary.isCompleted && nextRef
                    ? `<button type="button" class="btn-editorial solid" data-plan-read="${esc(activeSummary.plan.id)}" data-plan-day="${nextRef.dayNumber}" data-plan-book="${esc(nextRef.bookCode)}" data-plan-ch="${nextRef.chapter}">
                         Read Day ${nextRef.dayNumber}: ${esc(nextBookName)} ${nextRef.chapter} →
                       </button>`
                    : ""
                }
                <button type="button" class="btn-editorial outline" data-plan-inspect="${esc(activeSummary.plan.id)}">
                  View Schedule (${activeSummary.completedDaysCount}/${activeSummary.totalDays}d)
                </button>
              </div>
            </div>
            <div class="plan-progress-track" aria-hidden="true">
              <div class="plan-progress-fill" style="width:${activeSummary.progressPercent}%"></div>
            </div>
          </div>
        `;
      }
    }

    // Catalog Table or Empty State
    if (!filtered.length) {
      const emptyTitle =
        filters.status === "in-progress" && !filters.query && filters.category === "all" && filters.duration === "any"
          ? "No Reading Plans in Progress"
          : filters.status === "completed" && !filters.query && filters.category === "all" && filters.duration === "any"
          ? "No Completed Reading Plans Yet"
          : "No Matching Reading Plans";
      const emptySub =
        filters.status === "in-progress"
          ? "Click Start on any plan below to track your daily chapters, streaks, and projected finish date locally in your browser."
          : filters.status === "completed"
          ? "Plans you complete 100% appear here with your start and completion dates."
          : "Try clearing or adjusting your search query, category, or duration filter.";
      mount.innerHTML = `
        <div class="plans-empty-box">
          <h3>${esc(emptyTitle)}</h3>
          <p>${esc(emptySub)}</p>
          ${hasActiveFilters() ? `<button type="button" class="btn-editorial outline" data-plan-clear-filters="1">Show All 60 Plans</button>` : ""}
        </div>
      `;
      return;
    }

    const rowsHtml = filtered
      .map((s) => {
        const metaLine = formatMetadataLine(s);
        const statusBadge = s.isActive
          ? `<span class="edition-role-badge main">Active</span>`
          : s.isCompleted
          ? `<span class="edition-role-badge wip">Completed ✓</span>`
          : s.isInProgress
          ? `<span class="edition-role-badge wip">Paused</span>`
          : "";

        const progressCellHtml = s.isEnrolled
          ? `
            <div class="plan-table-progress">
              <div class="plan-table-progress-row">
                <span><strong>${s.completedDaysCount}/${s.totalDays}</strong> days (${s.completedReadingsCount}/${s.totalReadingsCount} ch)</span>
                <strong>${s.progressPercent}%</strong>
              </div>
              <div class="plan-progress-track compact" aria-hidden="true">
                <div class="plan-progress-fill" style="width:${s.progressPercent}%"></div>
              </div>
              ${metaLine ? `<div class="plan-meta-caption">${esc(metaLine)}</div>` : ""}
            </div>
          `
          : `<span class="plan-unstarted-label">Not started · ~${s.plan.estimated_daily_minutes} min/day</span>`;

        const primaryBtnHtml = s.isActive
          ? `<button type="button" class="btn-editorial outline plan-row-btn" data-plan-inspect="${esc(s.plan.id)}">Checklist</button>`
          : s.isCompleted
          ? `<button type="button" class="btn-editorial outline plan-row-btn" data-plan-inspect="${esc(s.plan.id)}">Review</button>`
          : `<button type="button" class="btn-editorial ${s.isEnrolled ? "outline" : "solid"} plan-row-btn" data-plan-start="${esc(s.plan.id)}">${s.isEnrolled ? "Resume" : "Start"}</button>`;

        return `
          <tr class="${s.isActive ? "is-selected-edition" : ""}">
            <td data-label="Plan">
              <div class="plan-title-cell">
                <div class="plan-title-row">
                  <button type="button" class="book-jump-link" data-plan-inspect="${esc(s.plan.id)}">
                    ${esc(s.plan.title)}
                  </button>
                  ${statusBadge}
                </div>
                <p class="plan-subtitle-text">${esc(s.plan.subtitle)}</p>
              </div>
            </td>
            <td data-label="Category">
              <span class="plan-cat-tag">${esc(s.plan.category_label)}</span>
            </td>
            <td data-label="Length & Pace" class="num">
              <div class="plan-pace-cell">
                <strong>${s.totalDays} days</strong>
                <span>${s.plan.total_chapters} ch · ${esc(s.plan.daily_pace_label)}</span>
              </div>
            </td>
            <td data-label="Progress">
              ${progressCellHtml}
            </td>
            <td data-label="Action" class="num">
              <div class="plan-action-cell">
                ${primaryBtnHtml}
                ${!s.isActive && !s.isCompleted ? `<button type="button" class="pane-action" data-plan-inspect="${esc(s.plan.id)}">Schedule</button>` : ""}
              </div>
            </td>
          </tr>
        `;
      })
      .join("");

    mount.innerHTML = `
      <div class="table-wrapper" tabindex="0" role="region" aria-label="Offline Bible Reading Plans Catalog">
        <table class="clean-table plans-table">
          <thead>
            <tr>
              <th scope="col">Reading Plan</th>
              <th scope="col">Category</th>
              <th scope="col" class="num">Length &amp; Pace</th>
              <th scope="col">Local Progress &amp; Dates</th>
              <th scope="col" class="num">Action</th>
            </tr>
          </thead>
          <tbody>${rowsHtml}</tbody>
        </table>
      </div>
    `;
  }

  function renderDetailDialog() {
    const dialog = document.getElementById("plan-detail-dialog");
    if (!dialog || !catalogDoc || !inspectedPlanId) return;
    const plan = (catalogDoc.plans || []).find((p) => p.id === inspectedPlanId);
    if (!plan) return;

    const summary = buildSummary(plan, Date.now());
    const metaLine = formatMetadataLine(summary);

    document.getElementById("plan-dialog-kicker").textContent = `${plan.category_label} · ${plan.total_days} Days · ${plan.total_chapters} Chapters (${plan.daily_pace_label})`;
    document.getElementById("plan-dialog-title").textContent = plan.title;
    document.getElementById("plan-dialog-subtitle").textContent = plan.subtitle;

    const metaMount = document.getElementById("plan-dialog-meta");
    metaMount.innerHTML = `
      <div class="plan-dialog-stats-row">
        <span><strong>${summary.completedDaysCount}/${summary.totalDays}</strong> days · <strong>${summary.completedReadingsCount}/${summary.totalReadingsCount}</strong> chapters · <strong>${summary.progressPercent}%</strong></span>
        ${summary.streakDays > 0 ? `<span class="plan-streak-pill">${summary.streakDays === 1 ? "1-day streak" : `${summary.streakDays}-day streak`}</span>` : ""}
      </div>
      <div class="plan-progress-track" aria-hidden="true">
        <div class="plan-progress-fill" style="width:${summary.progressPercent}%"></div>
      </div>
      ${metaLine ? `<p class="plan-meta-line" style="margin:6px 0 0;">${esc(metaLine)}</p>` : ""}
      <div class="plan-dialog-controls-row">
        ${
          !summary.isActive && !summary.isCompleted
            ? `<button type="button" class="btn-editorial solid" data-plan-start="${esc(plan.id)}">${summary.isEnrolled ? "Make Active Plan" : "Start This Plan"}</button>`
            : ""
        }
        ${
          summary.isEnrolled
            ? pendingResetConfirm
              ? `<div class="plan-reset-confirm-bar" role="group" aria-label="Confirm resetting plan progress">
                   <span id="plan-reset-msg">Clear all ${summary.completedReadingsCount} completed chapters?</span>
                   <button type="button" class="btn-editorial outline" data-plan-reset-cancel="1" autofocus>Keep Progress</button>
                   <button type="button" class="btn-editorial danger" data-plan-reset-confirm="${esc(plan.id)}" aria-describedby="plan-reset-msg">Reset to 0%</button>
                 </div>`
              : `<button type="button" class="pane-action danger-link" data-plan-reset-ask="1">Reset Progress</button>`
            : ""
        }
      </div>
    `;

    const daysMount = document.getElementById("plan-dialog-days");
    daysMount.innerHTML = plan.days
      .map((day) => {
        const dayAllDone =
          day.chapters.length > 0 &&
          day.chapters.every((ch) => Boolean(summary.completedMap[`${day.day_number}:${ch.book_code}:${ch.chapter}`]));

        const chaptersHtml = day.chapters
          .map((ch) => {
            const done = Boolean(summary.completedMap[`${day.day_number}:${ch.book_code}:${ch.chapter}`]);
            const bName = getBookName(ch.book_code);
            return `
              <div class="plan-chapter-chip ${done ? "is-done" : ""}">
                <button
                  type="button"
                  class="plan-ch-toggle"
                  data-plan-toggle-ch="${esc(plan.id)}"
                  data-plan-day="${day.day_number}"
                  data-plan-book="${esc(ch.book_code)}"
                  data-plan-ch="${ch.chapter}"
                  data-plan-next="${done ? "0" : "1"}"
                  aria-pressed="${done}"
                  aria-label="${done ? `Mark ${bName} ${ch.chapter} unread` : `Mark ${bName} ${ch.chapter} read`}"
                >${done ? "✓" : "○"}</button>
                <button
                  type="button"
                  class="plan-ch-open"
                  data-plan-read="${esc(plan.id)}"
                  data-plan-day="${day.day_number}"
                  data-plan-book="${esc(ch.book_code)}"
                  data-plan-ch="${ch.chapter}"
                  title="Open ${esc(bName)} ${ch.chapter} in Reader"
                >${esc(bName)} ${ch.chapter} ↗</button>
              </div>
            `;
          })
          .join("");

        return `
          <div class="plan-day-row ${dayAllDone ? "is-day-done" : ""}">
            <div class="plan-day-head">
              <label class="plan-day-check-label">
                <input
                  type="checkbox"
                  data-plan-toggle-day="${esc(plan.id)}"
                  data-plan-day="${day.day_number}"
                  ${dayAllDone ? "checked" : ""}
                />
                <span class="plan-day-num">Day ${day.day_number}</span>
                <span class="plan-day-title">${esc(day.label)}</span>
              </label>
            </div>
            <div class="plan-day-chapters">${chaptersHtml}</div>
          </div>
        `;
      })
      .join("");
  }

  function openPlanDetail(planId) {
    inspectedPlanId = planId;
    pendingResetConfirm = false;
    renderDetailDialog();
    const dialog = document.getElementById("plan-detail-dialog");
    if (dialog && !dialog.open) {
      dialog.showModal();
    }
  }

  function closePlanDetail() {
    const dialog = document.getElementById("plan-detail-dialog");
    if (dialog && dialog.open) {
      dialog.close();
    }
    inspectedPlanId = null;
    pendingResetConfirm = false;
  }

  function renderReaderPlanBanner(bookCode, chapter) {
    const mount = document.getElementById("reader-plan-banner-mount");
    if (!mount || !catalogDoc) return;
    const allSummaries = getAllSummaries();
    const activeSummary = getActiveSummary(allSummaries);
    if (!activeSummary) {
      mount.innerHTML = "";
      return;
    }

    // Find matching day in the active plan for (bookCode, chapter), preferring readerContextPlanDay if valid
    let matchedDay = null;
    if (readerContextPlanDay && readerContextPlanDay.planId === activeSummary.plan.id) {
      const candidate = activeSummary.plan.days.find((d) => d.day_number === readerContextPlanDay.dayNumber);
      if (candidate?.chapters.some((c) => c.book_code === bookCode && c.chapter === chapter)) {
        matchedDay = candidate;
      }
    }
    if (!matchedDay) {
      matchedDay =
        activeSummary.plan.days.find(
          (d) =>
            d.chapters.some((c) => c.book_code === bookCode && c.chapter === chapter) &&
            !activeSummary.completedMap[`${d.day_number}:${bookCode}:${chapter}`]
        ) ||
        activeSummary.plan.days.find((d) =>
          d.chapters.some((c) => c.book_code === bookCode && c.chapter === chapter)
        );
    }

    if (!matchedDay) {
      mount.innerHTML = "";
      return;
    }

    const key = `${matchedDay.day_number}:${bookCode}:${chapter}`;
    const isChDone = Boolean(activeSummary.completedMap[key]);
    const bName = getBookName(bookCode);
    const nextRef = activeSummary.nextReading;

    mount.innerHTML = `
      <div class="reader-plan-banner">
        <div class="reader-plan-banner-inner">
          <div class="reader-plan-info">
            <span class="edition-role-badge main">Plan</span>
            <strong>${esc(activeSummary.plan.title)}</strong>
            <span>· Day ${matchedDay.day_number} (${esc(matchedDay.label)}) · ${activeSummary.progressPercent}%</span>
          </div>
          <div class="reader-plan-actions">
            <button
              type="button"
              class="btn-editorial ${isChDone ? "outline" : "solid"} compact-btn"
              data-plan-toggle-ch="${esc(activeSummary.plan.id)}"
              data-plan-day="${matchedDay.day_number}"
              data-plan-book="${esc(bookCode)}"
              data-plan-ch="${chapter}"
              data-plan-next="${isChDone ? "0" : "1"}"
            >
              ${isChDone ? `✓ ${esc(bName)} ${chapter} Completed` : `Mark ${esc(bName)} ${chapter} Complete`}
            </button>
            ${
              isChDone && nextRef && (nextRef.bookCode !== bookCode || nextRef.chapter !== chapter)
                ? `<button type="button" class="text-toggle-btn" data-plan-read="${esc(activeSummary.plan.id)}" data-plan-day="${nextRef.dayNumber}" data-plan-book="${esc(nextRef.bookCode)}" data-plan-ch="${nextRef.chapter}">
                     Next: ${esc(getBookName(nextRef.bookCode))} ${nextRef.chapter} →
                   </button>`
                : `<button type="button" class="text-toggle-btn" data-plan-inspect="${esc(activeSummary.plan.id)}">Schedule</button>`
            }
          </div>
        </div>
      </div>
    `;
  }

  function refreshAllViews(currentReaderCoords = null) {
    renderPlansPage();
    if (inspectedPlanId) {
      renderDetailDialog();
    }
    if (currentReaderCoords) {
      renderReaderPlanBanner(currentReaderCoords.book, currentReaderCoords.chapter);
    } else if (lastReaderCoords) {
      renderReaderPlanBanner(lastReaderCoords.book, lastReaderCoords.chapter);
    }
  }

  let lastReaderCoords = null;

  function setupDomListeners() {
    // Modern Web Guidance light-dismiss fallback for browsers without native HTMLDialogElement.prototype.closedBy
    const dialog = document.getElementById("plan-detail-dialog");
    if (dialog) {
      if (!("closedBy" in HTMLDialogElement.prototype)) {
        const outside = (ev, dlg) => {
          const r = dlg.getBoundingClientRect();
          return ev.clientX < r.left || ev.clientX > r.right || ev.clientY < r.top || ev.clientY > r.bottom;
        };
        let pressedOutside = false;
        dialog.addEventListener("pointerdown", (ev) => {
          pressedOutside = outside(ev, dialog);
        });
        dialog.addEventListener("pointerup", (ev) => {
          if (pressedOutside && outside(ev, dialog)) dialog.close();
        });
      }
      dialog.addEventListener("close", () => {
        dialog.returnValue = "";
        inspectedPlanId = null;
        pendingResetConfirm = false;
      });
    }

    document.getElementById("plan-dialog-close")?.addEventListener("click", () => {
      closePlanDetail();
    });

    document.getElementById("plans-search-input")?.addEventListener("input", (e) => {
      filters.query = e.target.value;
      onFilterUrlSync?.();
      renderPlansPage();
    });

    document.getElementById("plans-category-select")?.addEventListener("change", (e) => {
      filters.category = e.target.value;
      onFilterUrlSync?.();
      renderPlansPage();
    });

    document.getElementById("plans-duration-select")?.addEventListener("change", (e) => {
      filters.duration = e.target.value;
      onFilterUrlSync?.();
      renderPlansPage();
    });

    document.getElementById("plans-sort-select")?.addEventListener("change", (e) => {
      filters.sort = e.target.value;
      onFilterUrlSync?.();
      renderPlansPage();
    });

    document.getElementById("plans-clear-filters-btn")?.addEventListener("click", () => {
      clearFilters();
    });

    document.addEventListener("change", (e) => {
      const dayCb = e.target.closest("[data-plan-toggle-day]");
      if (dayCb) {
        const planId = dayCb.dataset.planToggleDay;
        const dayNum = Number(dayCb.dataset.planDay);
        setDayCompleted(planId, dayNum, dayCb.checked);
      }
    });

    document.addEventListener("click", async (e) => {
      const statusBtn = e.target.closest("[data-plan-status]");
      if (statusBtn) {
        filters.status = statusBtn.dataset.planStatus;
        onFilterUrlSync?.();
        renderPlansPage();
        return;
      }

      if (e.target.closest("[data-plan-clear-filters]")) {
        clearFilters();
        return;
      }

      const startBtn = e.target.closest("[data-plan-start]");
      if (startBtn) {
        enrollAndActivate(startBtn.dataset.planStart);
        return;
      }

      const inspectBtn = e.target.closest("[data-plan-inspect]");
      if (inspectBtn) {
        await ensureCatalogLoaded();
        openPlanDetail(inspectBtn.dataset.planInspect);
        return;
      }

      const toggleChBtn = e.target.closest("[data-plan-toggle-ch]");
      if (toggleChBtn) {
        setChapterCompleted(
          toggleChBtn.dataset.planToggleCh,
          Number(toggleChBtn.dataset.planDay),
          toggleChBtn.dataset.planBook,
          Number(toggleChBtn.dataset.planCh),
          toggleChBtn.dataset.planNext === "1"
        );
        return;
      }

      const readBtn = e.target.closest("[data-plan-read]");
      if (readBtn) {
        const planId = readBtn.dataset.planRead;
        const dayNumber = Number(readBtn.dataset.planDay);
        const bookCode = readBtn.dataset.planBook;
        const chapter = Number(readBtn.dataset.planCh);
        if (stored.activePlanId !== planId) {
          ensurePlanRecord(planId, Date.now());
          stored.activePlanId = planId;
          saveStoredState(stored);
        }
        readerContextPlanDay = { planId, dayNumber };
        closePlanDetail();
        await onOpenChapterInReader(bookCode, chapter);
        return;
      }

      if (e.target.closest("[data-plan-reset-ask]")) {
        pendingResetConfirm = true;
        renderDetailDialog();
        return;
      }

      if (e.target.closest("[data-plan-reset-cancel]")) {
        pendingResetConfirm = false;
        renderDetailDialog();
        return;
      }

      const confirmResetBtn = e.target.closest("[data-plan-reset-confirm]");
      if (confirmResetBtn) {
        resetPlan(confirmResetBtn.dataset.planResetConfirm);
      }
    });

    window.addEventListener("storage", (ev) => {
      if (ev.key === STORAGE_KEY) {
        stored = loadStoredState();
        refreshAllViews();
      }
    });
  }

  return {
    ensureCatalogLoaded,
    readUrlFilters,
    writeUrlFilters,
    setupDomListeners,
    renderPlansPage,
    notifyReaderChapter(book, chapter) {
      lastReaderCoords = { book, chapter };
      if (catalogDoc) {
        renderReaderPlanBanner(book, chapter);
      } else {
        ensureCatalogLoaded()
          .then(() => renderReaderPlanBanner(book, chapter))
          .catch(() => {});
      }
    },
  };
}
