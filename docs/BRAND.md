# Brand & UI Design System — Axiom Interpretive Bible (AIB)

> **Status:** `Draft — Pending Marcus Logo Selection` · **Updated:** `2026-12-25`
> **Interactive Visual Workbench (Human View):** Open [`./DESIGN.html`](./DESIGN.html) to inspect Light, Dark, and Split side-by-side previews, live sample screens, component states, typography, and brand assets.

## 1. Product Identity & Visual Philosophy
- **Product:** Unified visual identity, app icon system, and color/typography tokens across native iOS (SwiftUI), native Android (Compose M3), and aibproject.org (CC0 Public Domain).
- **Target Platforms:** iOS 27 (SwiftUI), Android 16/17 (Compose M3), Web (aibproject.org)
- **Active Brand Direction:** `v1` — **Option 1 — Sculpted Bronze & Vellum Keystone (Recommended)** (Multi-layered cast bronze keystone arch framing deckled linen Scripture pages, a sculpted 3D serif A pinnacle, carnelian gem seal, and micro-etched brass compass ring.)
- **Other Explored Variations in `DESIGN.html`:** `v2` (Option 2 — Copperplate Engraved & Gold-Leaf Codex), `v3` (Option 3 — Carved Basalt & Terracotta Bas-Relief)

---

## 2. Locked Standard UI Component Stack
| Concern | Locked Choice | Package / Source | Notes |
| :--- | :--- | :--- | :--- |
| **Component Library** | SwiftUI (iOS) · Jetpack Compose Material 3 (Android) · Editorial Web CSS | `SwiftUI / androidx.compose.material3:1.5.0` | Warm Archival Linen (Light) & Obsidian Codex Vellum (Dark) shared across all three surfaces; icon-first toolbars; zero external Bible references. |
| **Icon Library** | SF Symbols 7 (iOS) · Material Symbols (Android) | `SF Symbols 7 (iOS) · Material Symbols (Android)` | Icon-first buttons with tooltips + accessible labels (`ux-principles`) |
| **Theme Entrypoint** | `ios/Packages/AIBCore/Sources/AIBCore/Theme/AIBTheme.swift · android/app/src/main/kotlin/org/aibproject/android/ui/theme/AibTheme.kt · web/src/styles.css` | Central theme provider | Single source of truth for Light & Dark tokens |

---

## 3. Semantic Color Tokens — Option 1 — Sculpted Bronze & Vellum Keystone (Recommended)

| Semantic Token | Role | Light (`hex`) | Dark (`hex`) |
| :--- | :--- | :--- | :--- |
| `bg.canvas` | Viewport root background | `#F7F3EB` | `#121317` |
| `bg.surface` | Primary panel / table / card | `#FDFBF7` | `#181A20` |
| `bg.elevated` | Dialog / menu / drawer / pill track | `#EFE9DC` | `#21242D` |
| `brand.primary` | Primary focus action & active state | `#9A4420` | `#E0A958` |
| `brand.primaryFg` | Foreground on brand.primary | `#FDFBF7` | `#121317` |
| `brand.secondary` | Secondary accent / highlight | `#8A6116` | `#E58B65` |
| `text.primary` | Primary reading & data copy | `#1D1A16` | `#EFE9DE` |
| `text.secondary` | Supporting labels & metadata | `#4A443B` | `#BEB6A8` |
| `border.subtle` | Hairline dividers & outlines | `#DCD3C2` | `#282B33` |
| `status.success` | Positive / synced state | `#1E6B3B` | `#57C785` |
| `status.warning` | Caution / pending state | `#966B1D` | `#E0A958` |
| `status.error` | Error / destructive state | `#B42318` | `#F97066` |

### Verified WCAG Contrast Ratios
| Pair | Light Ratio | Dark Ratio |
| :--- | :--- | :--- |
| Primary text on surface | `16.77:1` (AAA) | `14.39:1` (AAA) |
| Primary text on canvas | `15.66:1` (AAA) | `15.36:1` (AAA) |
| Secondary text on surface | `9.32:1` (AAA) | `8.65:1` (AAA) |
| Button fg on primary accent | `6.31:1` (AA) | `8.83:1` (AAA) |
| Primary accent on surface | `6.31:1` (AA) | `8.27:1` (AAA) |

---

## 4. Typography & Surface Geometry
- **Brand Typography:** Headings: `Atkinson Hyperlegible` · Body/UI: `Literata` — Exact typographic continuity with aibproject.org: purpose-built long-form book serif (Literata) paired with hyper-legible UI chrome.
- **Numeric & ID Alignment:** `font-variant-numeric: tabular-nums` (keeps columns aligned without scattering monospace fonts across UI chrome).
- **Font Loading:** `Bundled OFL Literata + System UI / SF Pro` (Fallback stack: `"Charter", "Iowan Old Style", Georgia, serif`)
- **Base Border Radius:** `10px`
- **Fluid Type Scale:**
  - `type.pageTitle`: `clamp(1.25rem, 1.1rem + 0.5vw, 1.5rem)` (`600` weight, `1.25` line-height)
  - `type.sectionTitle`: `clamp(1.0rem, 0.95rem + 0.25vw, 1.125rem)` (`600` weight, `1.3` line-height)
  - `type.body`: `clamp(0.875rem, 0.85rem + 0.15vw, 0.9375rem)` (`400` weight, `1.5` line-height)
  - `type.caption`: `0.75rem` (`500` weight, `1.4` line-height)

---

## 5. Platform Brand Asset Manifest
| Asset | Platform | Dimensions / Format | Repo Path | Status |
| :--- | :--- | :--- | :--- | :--- |
| **iOS 27 AppIcon Set (Light / Dark / Tinted)** | iOS | `1024×1024 PNG × 3` | `ios/AIBBibleApp/Assets.xcassets/AppIcon.appiconset/` | `Ready on Selection` |
| **Android Adaptive Icon (Foreground / Background / Monochrome)** | Android | `108dp VectorDrawable XML + 512×512 Play PNG` | `android/app/src/main/res/drawable/ic_launcher_foreground.xml` | `Ready on Selection` |
| **Google Play Feature Graphic** | Android | `1024×500 PNG` | `docs/brand/play-feature-1024x500.png` | `Ready on Selection` |
| **Web Vector Masthead & Tab Mark** | Web | `SVG + 180×180 Apple Touch PNG` | `web/public/brand/aib-mark.svg` | `Ready on Selection` |
| **OpenGraph Social Card (aibproject.org)** | Web | `1200×630 PNG` | `web/public/og-image.png` | `Ready on Selection` |
