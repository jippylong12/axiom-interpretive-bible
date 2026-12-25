/**
 * High-Definition PBR Three.js 3D Six-Sided Hexagonal Axiom Monolith.
 *
 * - Studio PMREM environment reflections (`RoomEnvironment`) + `MeshPhysicalMaterial` clearcoat,
 *   machined antique-gold/bronze vertex columns, stepped hexagonal capitals, dual gimbal astrolabe rings,
 *   and 1536×2304 (3.5 MP per face) engraved + bump-mapped typographic plates with 16× anisotropic filtering.
 * - Re-renders plates automatically once `document.fonts.ready` resolves so open-source `Literata`,
 *   `Gentium Plus`, and `Atkinson Hyperlegible` render at razor-sharp 4K Retina fidelity.
 * - Drag to spin, click any of the 6 faces in 3D space to refract the active Scripture passage,
 *   or scroll down to watch the Hexagon spin, tilt, and whoosh across the page.
 */

import * as THREE from "three";
import { RoomEnvironment } from "three/examples/jsm/environments/RoomEnvironment.js";

const FACET_DEFS = [
  {
    slug: "clear-modern",
    code: "AIBM",
    numeral: "I",
    title: "AIB Modern (Main)",
    axiom: "Dedicated Main English Bible",
    glyph: "Λόγος",
    translit: "LOGOS · LIVING WORD",
    active: true,
  },
  {
    slug: "anchor-literal",
    code: "AIBL",
    numeral: "II",
    title: "Anchor Literal",
    axiom: "Formal Root & Syntax Transparency",
    glyph: "Πίστις",
    translit: "PISTIS · STEADFAST FAITH",
    active: false,
  },
  {
    slug: "patristic-byzantine",
    code: "AIBP",
    numeral: "III",
    title: "Patristic Majority",
    axiom: "Byzantine Liturgical Stream",
    glyph: "Χάρις",
    translit: "CHARIS · ABUNDANT GRACE",
    active: false,
  },
  {
    slug: "catholic-literary",
    code: "AIBC",
    numeral: "IV",
    title: "Catholic Literary",
    axiom: "Sacramental Literary Prose",
    glyph: "Ἀγάπη",
    translit: "AGAPE · SACRED CHARITY",
    active: false,
  },
  {
    slug: "messianic-hebraic",
    code: "AIBH",
    numeral: "V",
    title: "Messianic Hebraic",
    axiom: "Covenant Semitic Roots",
    glyph: "חֶסֶד",
    translit: "CHESED · COVENANT LOVE",
    active: false,
  },
  {
    slug: "plain-global",
    code: "AIBG",
    numeral: "VI",
    title: "Plain Global",
    axiom: "Direct Worldwide Clarity",
    glyph: "Φῶς",
    translit: "PHOS · UNCLOUDED LIGHT",
    active: false,
  },
];

function drawHexagonPath(ctx, cx, cy, radius, rotation = 0) {
  ctx.beginPath();
  for (let i = 0; i < 6; i++) {
    const a = rotation + (i * Math.PI) / 3;
    const x = cx + Math.cos(a) * radius;
    const y = cy + Math.sin(a) * radius;
    if (i === 0) ctx.moveTo(x, y);
    else ctx.lineTo(x, y);
  }
  ctx.closePath();
}

/**
 * Render a 1536×2304 (2K/Retina) diffuse texture AND a matching engraved relief bump map
 * for one facet of the Six-Sided Axiom Hexagon.
 */
function makeHiDefFacetMaps(facet, isDark, isSelected, maxAnisotropy) {
  const W = 1536;
  const H = 2304;

  const colorCanvas = document.createElement("canvas");
  colorCanvas.width = W;
  colorCanvas.height = H;
  const ctx = colorCanvas.getContext("2d");

  const bumpCanvas = document.createElement("canvas");
  bumpCanvas.width = W;
  bumpCanvas.height = H;
  const bctx = bumpCanvas.getContext("2d");

  // Neutral mid-gray plane on bump map (white = raised inlay, dark = recessed engraving)
  bctx.fillStyle = "#808080";
  bctx.fillRect(0, 0, W, H);

  // 1. Rich Architectural Vellum / Honed Basalt Surface Gradient
  const bg = ctx.createLinearGradient(0, 0, W * 0.35, H);
  if (isDark) {
    bg.addColorStop(0, isSelected ? "#26211A" : "#1B1E25");
    bg.addColorStop(0.5, isSelected ? "#1D1914" : "#15181E");
    bg.addColorStop(1, isSelected ? "#14110E" : "#101217");
  } else {
    bg.addColorStop(0, isSelected ? "#FFFDF9" : "#F6F1E7");
    bg.addColorStop(0.55, isSelected ? "#FAF3E6" : "#EDE5D6");
    bg.addColorStop(1, isSelected ? "#F1E5D1" : "#E3D9C6");
  }
  ctx.fillStyle = bg;
  ctx.fillRect(0, 0, W, H);

  // Subtle radial illumination glow behind central glyph
  const glow = ctx.createRadialGradient(W / 2, H * 0.42, 40, W / 2, H * 0.42, W * 0.54);
  if (isDark) {
    glow.addColorStop(0, isSelected ? "rgba(232, 178, 98, 0.16)" : "rgba(210, 175, 120, 0.05)");
    glow.addColorStop(1, "rgba(0, 0, 0, 0)");
  } else {
    glow.addColorStop(0, isSelected ? "rgba(180, 102, 42, 0.11)" : "rgba(140, 110, 75, 0.04)");
    glow.addColorStop(1, "rgba(255, 255, 255, 0)");
  }
  ctx.fillStyle = glow;
  ctx.fillRect(0, 0, W, H);

  const goldInk = isSelected
    ? (isDark ? "#ECC074" : "#9A421E")
    : (isDark ? "rgba(224, 176, 102, 0.48)" : "rgba(130, 96, 62, 0.52)");

  const fineRule = isDark
    ? (isSelected ? "rgba(236, 192, 116, 0.34)" : "rgba(255, 255, 255, 0.11)")
    : (isSelected ? "rgba(154, 66, 30, 0.30)" : "rgba(35, 28, 20, 0.13)");

  // 2. Precision Double Architectural Frame + Corner Miters (also embossed on bump map)
  ctx.strokeStyle = goldInk;
  ctx.lineWidth = isSelected ? 14 : 7;
  ctx.strokeRect(58, 58, W - 116, H - 116);

  bctx.strokeStyle = "#D8D8D8";
  bctx.lineWidth = 14;
  bctx.strokeRect(58, 58, W - 116, H - 116);

  ctx.strokeStyle = fineRule;
  ctx.lineWidth = 3.5;
  ctx.strokeRect(98, 98, W - 196, H - 196);

  bctx.strokeStyle = "#525252";
  bctx.lineWidth = 5;
  bctx.strokeRect(98, 98, W - 196, H - 196);

  // Corner geometric ornaments
  const corners = [
    [98, 98, 1, 1],
    [W - 98, 98, -1, 1],
    [98, H - 98, 1, -1],
    [W - 98, H - 98, -1, -1],
  ];
  ctx.strokeStyle = goldInk;
  ctx.lineWidth = 4;
  for (const [cx, cy, sx, sy] of corners) {
    ctx.beginPath();
    ctx.moveTo(cx, cy + sy * 56);
    ctx.lineTo(cx + sx * 56, cy + sy * 56);
    ctx.lineTo(cx + sx * 56, cy);
    ctx.stroke();
  }

  // 3. Delicate Etched Guilloché Hexagonal Rose Compass Behind the Glyph
  const roseX = W / 2;
  const roseY = H * 0.415;
  ctx.save();
  ctx.strokeStyle = fineRule;
  ctx.lineWidth = 2.5;

  for (const rad of [370, 305, 225]) {
    ctx.beginPath();
    ctx.arc(roseX, roseY, rad, 0, Math.PI * 2);
    ctx.stroke();
  }

  // Dual counter-rotated inscribed hexagons
  ctx.strokeStyle = isSelected
    ? (isDark ? "rgba(236, 192, 116, 0.28)" : "rgba(154, 66, 30, 0.22)")
    : fineRule;
  ctx.lineWidth = 3;
  drawHexagonPath(ctx, roseX, roseY, 305, Math.PI / 6);
  ctx.stroke();
  drawHexagonPath(ctx, roseX, roseY, 305, 0);
  ctx.stroke();

  // Engrave compass rings into bump map for subtle tactile sheen
  bctx.strokeStyle = "#666666";
  bctx.lineWidth = 4;
  bctx.beginPath();
  bctx.arc(roseX, roseY, 305, 0, Math.PI * 2);
  bctx.stroke();
  drawHexagonPath(bctx, roseX, roseY, 305, Math.PI / 6);
  bctx.stroke();

  // 24 fine degree ticks around outer compass circle
  ctx.strokeStyle = goldInk;
  ctx.lineWidth = 2.5;
  for (let t = 0; t < 24; t++) {
    const a = (t * Math.PI) / 12;
    const r0 = t % 4 === 0 ? 344 : 356;
    const r1 = 370;
    ctx.beginPath();
    ctx.moveTo(roseX + Math.cos(a) * r0, roseY + Math.sin(a) * r0);
    ctx.lineTo(roseX + Math.cos(a) * r1, roseY + Math.sin(a) * r1);
    ctx.stroke();
  }
  ctx.restore();

  // 4. Top Header: Roman Numeral & Engraved Divider
  ctx.textAlign = "center";
  ctx.textBaseline = "alphabetic";
  ctx.fillStyle = isSelected
    ? (isDark ? "#ECC074" : "#9A421E")
    : (isDark ? "#A9A092" : "#6A6053");
  ctx.font = '600 66px "Literata", Georgia, serif';
  ctx.fillText(`EDITION  ${facet.numeral}`, W / 2, 272);

  bctx.textAlign = "center";
  bctx.fillStyle = "#C8C8C8";
  bctx.font = '600 66px "Literata", Georgia, serif';
  bctx.fillText(`EDITION  ${facet.numeral}`, W / 2, 272);

  // Fine diamond rule beneath header
  ctx.strokeStyle = goldInk;
  ctx.lineWidth = 3.5;
  ctx.beginPath();
  ctx.moveTo(W / 2 - 250, 326);
  ctx.lineTo(W / 2 - 22, 326);
  ctx.moveTo(W / 2 + 22, 326);
  ctx.lineTo(W / 2 + 250, 326);
  ctx.stroke();

  ctx.fillStyle = goldInk;
  ctx.beginPath();
  ctx.moveTo(W / 2, 313);
  ctx.lineTo(W / 2 + 13, 326);
  ctx.lineTo(W / 2, 339);
  ctx.lineTo(W / 2 - 13, 326);
  ctx.closePath();
  ctx.fill();

  // 5. Centerpiece Polytonic Greek / Biblical Hebrew Root Word
  ctx.fillStyle = isDark
    ? (isSelected ? "#FAF4E8" : "#DCD4C6")
    : (isSelected ? "#191612" : "#2D2822");
  ctx.font = '400 224px "Gentium Plus", "Times New Roman", serif';
  ctx.fillText(facet.glyph, W / 2, roseY + 72);

  // Raised gold/ink relief on bump map for the centerpiece glyph
  bctx.fillStyle = "#EFEFEF";
  bctx.font = '400 224px "Gentium Plus", "Times New Roman", serif';
  bctx.fillText(facet.glyph, W / 2, roseY + 72);

  // Transliteration & lexical gloss caption below compass
  ctx.fillStyle = isSelected
    ? (isDark ? "#E5B769" : "#9A421E")
    : (isDark ? "#978E80" : "#6E6457");
  ctx.font = '700 40px "Atkinson Hyperlegible", sans-serif';
  ctx.fillText(facet.translit, W / 2, 1418);

  // 6. Lower Typographic Plaque: 4-Letter Code, Edition Name & Axiom Rule
  ctx.fillStyle = isSelected
    ? (isDark ? "#F2C97D" : "#8F3B19")
    : (isDark ? "#E5DDD0" : "#2A251F");
  ctx.font = '700 154px "Literata", Georgia, serif';
  ctx.fillText(facet.code, W / 2, 1624);

  bctx.fillStyle = "#E4E4E4";
  bctx.font = '700 154px "Literata", Georgia, serif';
  bctx.fillText(facet.code, W / 2, 1624);

  ctx.fillStyle = isDark ? "#DED6C8" : "#352F27";
  ctx.font = '700 72px "Atkinson Hyperlegible", sans-serif';
  ctx.fillText(facet.title, W / 2, 1742);

  ctx.fillStyle = isDark ? "#A39A8B" : "#655C50";
  ctx.font = '400 54px "Atkinson Hyperlegible", sans-serif';
  ctx.fillText(facet.axiom, W / 2, 1834);

  // Bottom Seal Rule
  ctx.strokeStyle = fineRule;
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(260, 1988);
  ctx.lineTo(W - 260, 1988);
  ctx.stroke();

  ctx.font = '700 46px "Atkinson Hyperlegible", sans-serif';
  if (facet.active) {
    ctx.fillStyle = isDark ? "#ECC074" : "#9A421E";
    ctx.fillText("★ MAIN BIBLE  ·  CC0 1.0", W / 2, 2092);
  } else {
    ctx.fillStyle = isDark ? "rgba(184, 176, 162, 0.68)" : "rgba(96, 86, 74, 0.72)";
    ctx.fillText("PREVIEW EDITION  ·  WIP SAMPLE", W / 2, 2092);
  }

  const mapTex = new THREE.CanvasTexture(colorCanvas);
  mapTex.colorSpace = THREE.SRGBColorSpace;
  mapTex.anisotropy = maxAnisotropy;
  mapTex.minFilter = THREE.LinearMipmapLinearFilter;
  mapTex.magFilter = THREE.LinearFilter;
  mapTex.generateMipmaps = true;

  const bumpTex = new THREE.CanvasTexture(bumpCanvas);
  bumpTex.anisotropy = maxAnisotropy;
  bumpTex.minFilter = THREE.LinearMipmapLinearFilter;
  bumpTex.magFilter = THREE.LinearFilter;
  bumpTex.generateMipmaps = true;

  return { mapTex, bumpTex };
}

function makePedestalShadowTexture(isDark) {
  const c = document.createElement("canvas");
  c.width = 512;
  c.height = 512;
  const ctx = c.getContext("2d");
  const g = ctx.createRadialGradient(256, 256, 18, 256, 256, 240);
  if (isDark) {
    g.addColorStop(0, "rgba(224, 169, 88, 0.22)");
    g.addColorStop(0.45, "rgba(0, 0, 0, 0.42)");
    g.addColorStop(1, "rgba(0, 0, 0, 0)");
  } else {
    g.addColorStop(0, "rgba(55, 42, 26, 0.22)");
    g.addColorStop(0.55, "rgba(55, 42, 26, 0.07)");
    g.addColorStop(1, "rgba(55, 42, 26, 0)");
  }
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, 512, 512);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  return t;
}

export function createHexagonPrismScene(mountEl, { onFacetSelect } = {}) {
  if (!mountEl) {
    return {
      selectFacet() {},
      setScrollProgress() {},
      refreshTheme() {},
      togglePause() { return true; },
      isPaused() { return true; },
    };
  }

  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");
  let paused = reducedMotion.matches;
  let selectedIdx = 0;
  let scrollProgress = 0;

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(31, 1, 0.1, 100);
  camera.position.set(0, 0.12, 7.45);

  let renderer;
  try {
    renderer = new THREE.WebGLRenderer({
      antialias: true,
      alpha: true,
      powerPreference: "high-performance",
    });
  } catch (_) {
    return {
      selectFacet(idx) { selectedIdx = idx; },
      setScrollProgress() {},
      refreshTheme() {},
      togglePause() { paused = !paused; return paused; },
      isPaused() { return paused; },
    };
  }

  // True HiDPI / Supersampled Pixel Ratio (minimum 2x even on 1x displays for crisp anti-aliased edges, up to 3x on Retina)
  const hiDpiRatio = Math.min(Math.max(window.devicePixelRatio || 1, 2), 3);
  renderer.setPixelRatio(hiDpiRatio);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.12;
  mountEl.appendChild(renderer.domElement);

  const maxAniso = renderer.capabilities.getMaxAnisotropy() || 8;

  // Studio PMREM HDRI Environment for realistic metallic & clearcoat reflections
  const pmrem = new THREE.PMREMGenerator(renderer);
  const envScene = new RoomEnvironment();
  const envRT = pmrem.fromScene(envScene, 0.035);
  scene.environment = envRT.texture;
  envScene.dispose();
  pmrem.dispose();

  // Key, Fill, and Warm Rim Studio Lights
  const keyLight = new THREE.DirectionalLight(0xfff1d8, 2.2);
  keyLight.position.set(4.8, 6.2, 6.5);
  scene.add(keyLight);

  const fillLight = new THREE.DirectionalLight(0xe6eefc, 0.85);
  fillLight.position.set(-5.2, 2.0, 4.2);
  scene.add(fillLight);

  const rimLight = new THREE.DirectionalLight(0xe59a4c, 1.55);
  rimLight.position.set(0.5, -4.5, -5.0);
  scene.add(rimLight);

  const stageGroup = new THREE.Group();
  const prismGroup = new THREE.Group();
  stageGroup.add(prismGroup);
  scene.add(stageGroup);

  function isDarkScheme() {
    const meta = document.querySelector('meta[name="color-scheme"]')?.content || "light dark";
    if (meta === "dark") return true;
    if (meta === "light") return false;
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  }

  // Dimensions of the Six-Sided Monolith
  const R = 1.56;
  const H = 2.66;
  const apothem = R * Math.cos(Math.PI / 6);
  const faceWidth = 2 * R * Math.sin(Math.PI / 6);

  // Shared Machined Brushed Antique-Gold / Bronze Material
  const metalMat = new THREE.MeshPhysicalMaterial({
    color: 0xcfa054,
    metalness: 0.88,
    roughness: 0.24,
    clearcoat: 0.35,
    clearcoatRoughness: 0.2,
    envMapIntensity: 1.35,
  });

  // Honed Stone / Obsidian Structural Core Material
  const stoneMat = new THREE.MeshPhysicalMaterial({
    color: 0x1b1d23,
    metalness: 0.14,
    roughness: 0.44,
    clearcoat: 0.25,
    envMapIntensity: 0.9,
  });

  // 1. Central Hexagonal Stone Body
  const coreGeo = new THREE.CylinderGeometry(R * 0.994, R * 0.994, H, 6, 1, false);
  coreGeo.rotateY(Math.PI / 6);
  prismGroup.add(new THREE.Mesh(coreGeo, stoneMat));

  // 2. Six High-Definition Engraved Lacquered Plates
  const facetMeshes = [];
  const plateGeo = new THREE.PlaneGeometry(faceWidth * 0.962, H * 0.968);

  for (let i = 0; i < 6; i++) {
    const angle = i * (Math.PI / 3);
    const mat = new THREE.MeshPhysicalMaterial({
      roughness: 0.30,
      metalness: 0.06,
      clearcoat: 0.62,
      clearcoatRoughness: 0.18,
      bumpScale: 0.015,
      envMapIntensity: 0.85,
    });
    const mesh = new THREE.Mesh(plateGeo, mat);
    mesh.position.set(
      Math.sin(angle) * (apothem + 0.006),
      0,
      Math.cos(angle) * (apothem + 0.006)
    );
    mesh.rotation.y = angle;
    mesh.userData.facetIndex = i;
    prismGroup.add(mesh);
    facetMeshes.push(mesh);
  }

  // 3. Six Physical Machined Bronze/Gold Vertex Columns + Ornamental Finials
  const pillarGeo = new THREE.CylinderGeometry(0.032, 0.032, H + 0.05, 24);
  const collarGeo = new THREE.CylinderGeometry(0.048, 0.048, 0.07, 24);
  for (let i = 0; i < 6; i++) {
    const vertexAngle = i * (Math.PI / 3) + Math.PI / 6;
    const vx = Math.sin(vertexAngle) * R;
    const vz = Math.cos(vertexAngle) * R;

    const pillar = new THREE.Mesh(pillarGeo, metalMat);
    pillar.position.set(vx, 0, vz);
    prismGroup.add(pillar);

    for (const sy of [-1, 1]) {
      const collar = new THREE.Mesh(collarGeo, metalMat);
      collar.position.set(vx, sy * (H / 2), vz);
      prismGroup.add(collar);
    }
  }

  // 4. Twelve Horizontal Beveled Brass Molding Bars Framing Top & Bottom of All 6 Plates
  const barGeo = new THREE.CylinderGeometry(0.022, 0.022, faceWidth * 0.98, 20);
  barGeo.rotateZ(Math.PI / 2);
  for (let i = 0; i < 6; i++) {
    const angle = i * (Math.PI / 3);
    for (const sy of [-1, 1]) {
      const bar = new THREE.Mesh(barGeo, metalMat);
      bar.position.set(
        Math.sin(angle) * (apothem + 0.008),
        sy * (H / 2),
        Math.cos(angle) * (apothem + 0.008)
      );
      bar.rotation.y = angle;
      prismGroup.add(bar);
    }
  }

  // 5. Stepped Hexagonal Architectural Crown (Top) & Plinth (Bottom)
  const tiers = [
    { rTop: R * 1.045, rBot: R * 1.02, h: 0.075, yOff: 0.04, mat: metalMat },
    { rTop: R * 0.94, rBot: R * 1.03, h: 0.11, yOff: 0.13, mat: stoneMat },
    { rTop: R * 0.72, rBot: R * 0.92, h: 0.08, yOff: 0.225, mat: metalMat },
  ];
  for (const sy of [1, -1]) {
    for (const t of tiers) {
      const r1 = sy === 1 ? t.rTop : t.rBot;
      const r2 = sy === 1 ? t.rBot : t.rTop;
      const capGeo = new THREE.CylinderGeometry(r1, r2, t.h, 6);
      capGeo.rotateY(Math.PI / 6);
      const capMesh = new THREE.Mesh(capGeo, t.mat);
      capMesh.position.y = sy * (H / 2 + t.yOff);
      prismGroup.add(capMesh);
    }
  }

  // 6. Dual High-Segment Machined Astrolabe Gimbal Rings Around the Monolith
  const gimbalOuter = new THREE.Mesh(
    new THREE.TorusGeometry(R * 1.36, 0.014, 24, 160),
    metalMat
  );
  gimbalOuter.rotation.x = Math.PI / 2.25;
  stageGroup.add(gimbalOuter);

  const gimbalInner = new THREE.Mesh(
    new THREE.TorusGeometry(R * 1.26, 0.0085, 20, 144),
    metalMat
  );
  gimbalInner.rotation.x = Math.PI / 1.85;
  gimbalInner.rotation.y = Math.PI / 5;
  stageGroup.add(gimbalInner);

  // 6 small brass astrolabe nodes along the outer gimbal ring
  const nodeGeo = new THREE.SphereGeometry(0.034, 18, 18);
  for (let i = 0; i < 6; i++) {
    const a = (i * Math.PI) / 3;
    const node = new THREE.Mesh(nodeGeo, metalMat);
    node.position.set(Math.cos(a) * R * 1.36, Math.sin(a) * R * 1.36, 0);
    gimbalOuter.add(node);
  }

  // 7. Ground Contact Shadow Plane Underneath the Floating Monolith
  const shadowMat = new THREE.MeshBasicMaterial({
    transparent: true,
    depthWrite: false,
    opacity: 0.9,
  });
  const shadowPlane = new THREE.Mesh(new THREE.PlaneGeometry(4.4, 4.4), shadowMat);
  shadowPlane.rotation.x = -Math.PI / 2;
  shadowPlane.position.y = -2.02;
  scene.add(shadowPlane);

  function rebuildTextures() {
    const dark = isDarkScheme();
    stoneMat.color.setHex(dark ? 0x16181f : 0xe5ddce);
    metalMat.color.setHex(dark ? 0xd8a85b : 0xb37b34);

    if (shadowMat.map) shadowMat.map.dispose();
    shadowMat.map = makePedestalShadowTexture(dark);
    shadowMat.needsUpdate = true;

    facetMeshes.forEach((mesh, idx) => {
      if (mesh.material.map) mesh.material.map.dispose();
      if (mesh.material.bumpMap) mesh.material.bumpMap.dispose();
      const { mapTex, bumpTex } = makeHiDefFacetMaps(
        FACET_DEFS[idx],
        dark,
        idx === selectedIdx,
        maxAniso
      );
      mesh.material.map = mapTex;
      mesh.material.bumpMap = bumpTex;
      mesh.material.needsUpdate = true;
    });
  }

  rebuildTextures();

  // Re-engrave all 6 2K plates once custom Google/OFL fonts finish loading!
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => {
      rebuildTextures();
      renderOnce(performance.now());
    });
  }

  // Physics & Pointer Interaction
  let currentY = 0;
  let targetY = 0;
  let dragVelocity = 0;
  let isDragging = false;
  let pointerDownX = 0;
  let lastPointerX = 0;
  let dragMoved = false;
  let smoothScroll = 0;
  let rafId = 0;

  function shortestAngleTarget(current, desiredMod) {
    const twoPi = Math.PI * 2;
    const diff = (((desiredMod - current) % twoPi) + twoPi + Math.PI) % twoPi - Math.PI;
    return current + diff;
  }

  function selectFacet(idx, notify = false) {
    selectedIdx = ((idx % 6) + 6) % 6;
    const desiredAngle = -selectedIdx * (Math.PI / 3);
    targetY = shortestAngleTarget(currentY, desiredAngle);
    rebuildTextures();
    if (notify && typeof onFacetSelect === "function") {
      onFacetSelect(FACET_DEFS[selectedIdx], selectedIdx);
    }
    if (paused) renderOnce(performance.now());
  }

  const raycaster = new THREE.Raycaster();
  const pointerNdc = new THREE.Vector2();
  const dom = renderer.domElement;
  dom.style.cursor = "grab";
  dom.style.touchAction = "pan-y";

  dom.addEventListener("pointerdown", (e) => {
    isDragging = true;
    dragMoved = false;
    pointerDownX = e.clientX;
    lastPointerX = e.clientX;
    dragVelocity = 0;
    dom.style.cursor = "grabbing";
  });

  window.addEventListener("pointermove", (e) => {
    if (!isDragging) return;
    const dx = e.clientX - lastPointerX;
    lastPointerX = e.clientX;
    if (Math.abs(e.clientX - pointerDownX) > 5) dragMoved = true;
    const deltaAngle = dx * 0.0085;
    currentY += deltaAngle;
    targetY = currentY;
    dragVelocity = deltaAngle;
    if (paused) renderOnce(performance.now());
  });

  window.addEventListener("pointerup", (e) => {
    if (!isDragging) return;
    isDragging = false;
    dom.style.cursor = "grab";

    if (!dragMoved) {
      const rect = dom.getBoundingClientRect();
      pointerNdc.x = ((e.clientX - rect.left) / rect.width) * 2 - 1;
      pointerNdc.y = -((e.clientY - rect.top) / rect.height) * 2 + 1;
      raycaster.setFromCamera(pointerNdc, camera);
      const hits = raycaster.intersectObjects(facetMeshes, false);
      if (hits.length > 0) {
        selectFacet(hits[0].object.userData.facetIndex, true);
        return;
      }
    }

    const projected = currentY + dragVelocity * 6;
    const sector = Math.round(-projected / (Math.PI / 3));
    selectFacet(sector, true);
  });

  function resize() {
    const rect = mountEl.getBoundingClientRect();
    const w = Math.max(260, Math.floor(rect.width));
    const h = Math.max(260, Math.floor(rect.height));
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderer.setPixelRatio(Math.min(Math.max(window.devicePixelRatio || 1, 2), 3));
    // IMPORTANT: pass updateStyle=true so CSS width/height match `w`×`h` while buffer stays 2x-3x HiDPI!
    renderer.setSize(w, h, true);
    renderOnce(performance.now());
  }

  function renderOnce(now) {
    smoothScroll += (scrollProgress - smoothScroll) * (paused ? 1 : 0.09);

    if (!isDragging) {
      currentY += (targetY - currentY) * (paused ? 1 : 0.11);
    }

    const scrollSpinOffset = paused ? 0 : smoothScroll * Math.PI * 2.0;
    const idleFloat = paused ? 0 : Math.sin(now * 0.00105) * 0.055;

    prismGroup.rotation.y = currentY + scrollSpinOffset;
    stageGroup.position.y = idleFloat;
    stageGroup.rotation.x = 0.08 + Math.sin(smoothScroll * Math.PI) * 0.34;
    stageGroup.rotation.z = Math.sin(smoothScroll * Math.PI * 2) * 0.10;

    const scalePulse = 1.0 - Math.sin(smoothScroll * Math.PI) * 0.06;
    stageGroup.scale.setScalar(scalePulse);
    shadowPlane.scale.setScalar(1.0 - idleFloat * 0.45);

    gimbalOuter.rotation.z = paused ? 0 : now * 0.00022 + smoothScroll * 2.1;
    gimbalInner.rotation.z = paused ? 0 : -now * 0.00031 - smoothScroll * 1.6;

    renderer.render(scene, camera);
  }

  function tick(now) {
    renderOnce(now);
    if (!paused) {
      rafId = requestAnimationFrame(tick);
    }
  }

  function startLoop() {
    cancelAnimationFrame(rafId);
    if (!paused) {
      rafId = requestAnimationFrame(tick);
    } else {
      renderOnce(performance.now());
    }
  }

  reducedMotion.addEventListener("change", (e) => {
    paused = e.matches;
    startLoop();
  });

  const ro = new ResizeObserver(resize);
  ro.observe(mountEl);
  resize();
  startLoop();

  return {
    FACET_DEFS,
    selectFacet(idx, notify = false) {
      selectFacet(idx, notify);
    },
    setScrollProgress(p) {
      scrollProgress = Math.max(0, Math.min(1, p));
      if (paused) renderOnce(performance.now());
    },
    refreshTheme() {
      rebuildTextures();
      renderOnce(performance.now());
    },
    togglePause() {
      paused = !paused;
      startLoop();
      return paused;
    },
    isPaused() {
      return paused;
    },
  };
}
