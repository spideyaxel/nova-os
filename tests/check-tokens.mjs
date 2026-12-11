#!/usr/bin/env node
// NOVA OS — validation des jetons de design.
// Calcule les ratios de contraste WCAG 2.1 réels entre les couleurs de texte
// et les surfaces du thème clair et du thème sombre.
// Échoue si un seuil n'est pas atteint : le confort visuel n'est pas négociable.

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const here = dirname(fileURLToPath(import.meta.url));
const tokens = JSON.parse(
  readFileSync(join(here, "..", "branding", "tokens", "nova.tokens.json"), "utf8")
);

/** #rrggbb -> [r,g,b] (0-255) */
function hexToRgb(hex) {
  const m = /^#([0-9a-f]{6})$/i.exec(hex.trim());
  if (!m) throw new Error(`couleur non hexadécimale : ${hex}`);
  const v = parseInt(m[1], 16);
  return [(v >> 16) & 255, (v >> 8) & 255, v & 255];
}

/** luminance relative WCAG */
function luminance([r, g, b]) {
  const f = (c) => {
    const s = c / 255;
    return s <= 0.03928 ? s / 12.92 : Math.pow((s + 0.055) / 1.055, 2.4);
  };
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b);
}

function contrast(a, b) {
  const la = luminance(a);
  const lb = luminance(b);
  const [hi, lo] = la > lb ? [la, lb] : [lb, la];
  return (hi + 0.05) / (lo + 0.05);
}

// Seuils WCAG 2.1
const RULES = [
  { fg: "text-primary",   bg: "bg-surface", min: 7.0, label: "texte principal / surface (AAA)" },
  { fg: "text-primary",   bg: "bg-base",    min: 7.0, label: "texte principal / fond (AAA)" },
  { fg: "text-secondary", bg: "bg-surface", min: 4.5, label: "texte secondaire / surface (AA)" },
  { fg: "text-secondary", bg: "bg-base",    min: 4.5, label: "texte secondaire / fond (AA)" },
  { fg: "text-tertiary",  bg: "bg-surface", min: 3.0, label: "texte tertiaire / surface (AA large)" },
  { fg: "accent",         bg: "bg-surface", min: 3.0, label: "accent / surface (AA large)" },
];

let failures = 0;
const themes = ["light", "dark"];

console.log("    ratios de contraste WCAG 2.1");
for (const theme of themes) {
  console.log(`\n    thème ${theme}`);
  for (const rule of RULES) {
    const fg = tokens.color[rule.fg]?.[theme];
    const bg = tokens.color[rule.bg]?.[theme];
    if (!fg || !bg) {
      console.log(`      ✗ ${rule.label} — jeton absent`);
      failures++;
      continue;
    }
    if (fg.startsWith("rgba") || bg.startsWith("rgba")) {
      console.log(`      – ${rule.label} — rgba ignoré`);
      continue;
    }
    const ratio = contrast(hexToRgb(fg), hexToRgb(bg));
    const state = ratio >= rule.min ? "✓" : "✗";
    if (ratio < rule.min) failures++;
    console.log(
      `      ${state} ${ratio.toFixed(2)}:1 (min ${rule.min})  ${rule.label}`
    );
  }
}

// Cohérence structurelle des échelles
const checks = [
  ["radius.window > 0", tokens.radius.window > 0],
  ["layout.topbar-height entre 24 et 40", tokens.layout["topbar-height"] >= 24 && tokens.layout["topbar-height"] <= 40],
  ["dock-magnify-max > 1", tokens.layout["dock-magnify-max"] > 1],
  ["motion.window.duration >= 200", tokens.motion.window.duration >= 200],
  ["polices déclarées (3)", Object.keys(tokens.font.family).length === 3],
];

console.log("\n    cohérence des jetons");
for (const [label, okState] of checks) {
  console.log(`      ${okState ? "✓" : "✗"} ${label}`);
  if (!okState) failures++;
}

console.log("");
if (failures > 0) {
  console.log(`    ${failures} non-conformité(s)`);
  process.exit(1);
}
console.log("    tous les seuils sont respectés");
