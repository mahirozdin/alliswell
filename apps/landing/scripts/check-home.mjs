#!/usr/bin/env node
/**
 * `npm run check:home` — verify the built bilingual homepage.
 * Reads `dist/` after `npm run landing:build`.
 *
 * 1. Rendered on the server: exactly one <h1> per language, and it is the
 *    hero title from the content module (the old page shipped an empty
 *    container a crawler could not read).
 * 2. The MCP address and the connector guide are in the HTML itself, for the
 *    agents and crawlers that read this page without running it (OPH-364).
 * 3. Videos never autoplay and never preload; every <img> has alt, width and
 *    height (no layout shift); every /media, /shots and /fonts reference in
 *    the HTML is a file in dist.
 * 4. The homepage links the enterprise page and the API reference itself
 *    (the bundle-wide greps in ci.yml pass on the enterprise chunk alone).
 * 5. The home and enterprise pages use the Glass theme. The restored
 *    homepage renders product screenshots and carries no Dusk photograph.
 * 6. The built homepage CSS keeps keyboard focus and reduced-motion support.
 * 7. The first screen (OPH-412): the server renders the desktop action in the
 *    hero and the bar (a phone swaps it after hydration), the proof line, a
 *    GitHub button in the bar, and the licence question; nothing on the page
 *    calls the code open source except to say it is not.
 */
import { existsSync, readFileSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { HOME_PAGES, distPath } from './routes.js';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const dist = path.join(root, 'dist');
const problems = [];
const fail = (m) => problems.push(m);
const MCP_URL = 'https://api.alliswell.space/mcp';
const unescape = (s) => s.replace(/&#39;/g, "'").replace(/&quot;/g, '"').replace(/&amp;/g, '&');

if (!existsSync(dist)) {
  console.error('✗ home: no dist/ — run `npm run landing:build` first');
  process.exit(1);
}

const cssOf = (html) =>
  [...html.matchAll(/<link[^>]+rel="stylesheet"[^>]+href="([^"]+)"/g)]
    .map((m) => m[1])
    .filter((href) => href.startsWith('/assets/'))
    .map((href) => readFileSync(path.join(dist, href), 'utf8'))
    .join('\n');

for (const page of HOME_PAGES) {
  const route = `/${page.route}`;
  const html = readFileSync(path.join(dist, distPath(page.route)), 'utf8');
  const content = (await import(path.join(root, page.lang === 'tr' ? 'src/content.tr.js' : 'src/content.js'))).default;

  if (/photo-fog|hero__photo|hero__scrim/.test(html)) {
    fail(`${route}: the homepage still uses the Dusk photograph`);
  }
  if (!html.includes('hero__shots') || !html.includes('/shots/web/home-light.jpg')) {
    fail(`${route}: the Glass hero must show the application screenshot`);
  }

  // ── 1 ──
  const h1s = [...html.matchAll(/<h1[^>]*>([\s\S]*?)<\/h1>/g)];
  if (h1s.length !== 1) fail(`${route}: ${h1s.length} <h1> elements, expected one`);
  else if (unescape(h1s[0][1].replace(/<[^>]+>/g, '').trim()) !== content.hero.title) {
    fail(`${route}: the <h1> is not the hero title from the content module`);
  }
  if (html.includes('<!--ssr-outlet-->')) fail(`${route}: the SSR outlet marker survived; prerender did not run`);

  // ── 2 ──
  if (!html.includes(MCP_URL)) fail(`${route}: the MCP address ${MCP_URL} is not in the HTML`);
  if (!html.includes('href="/docs/mcp"')) fail(`${route}: no link to /docs/mcp in the HTML`);

  // ── 3 ──
  for (const [tag] of html.matchAll(/<video\b[^>]*>/g)) {
    if (/\sautoplay\b/.test(tag)) fail(`${route}: a <video> autoplays (${tag.slice(0, 80)}…)`);
    if (!/preload="none"/.test(tag)) fail(`${route}: a <video> without preload="none"`);
    if (!/\scontrols\b/.test(tag) && !(/\smuted\b/.test(tag) && /\splaysinline\b/.test(tag))) {
      fail(`${route}: a loop <video> without muted and playsinline`);
    }
  }
  for (const [tag] of html.matchAll(/<img\b[^>]*>/g)) {
    for (const attr of ['alt', 'width', 'height']) {
      if (!new RegExp(`\\s${attr}=`).test(tag)) fail(`${route}: an <img> without ${attr} (${tag.slice(0, 90)}…)`);
    }
  }
  for (const [, ref] of html.matchAll(/(?:src|href|poster|srcset|imagesrcset)="([^"]+)"/g)) {
    for (const part of ref.split(',')) {
      const url = part.trim().split(/\s+/)[0];
      if (!/^\/(media|shots|fonts)\//.test(url)) continue;
      if (!existsSync(path.join(dist, url))) fail(`${route}: ${url} is referenced but not in dist`);
    }
  }

  // ── 4 ──
  const enterprise = page.lang === 'tr' ? '/enterprise/tr' : '/enterprise';
  if (!html.includes(`href="${enterprise}"`)) fail(`${route}: no link to ${enterprise}`);
  if (!html.includes('href="/docs/api"')) fail(`${route}: no link to /docs/api`);

  // ── 7 ──
  const desktop = content.hero.primary.desktop;
  for (const where of ['hero-primary', 'nav-primary']) {
    const tag = html.match(new RegExp(`<a[^>]*data-cta="${where}"[^>]*>([\\s\\S]*?)<\\/a>`));
    if (!tag) fail(`${route}: no ${where} button in the HTML`);
    else if (!tag[0].includes(`href="${desktop.href}"`) || unescape(tag[1].replace(/<[^>]*>/g, '').trim()) !== desktop.label) {
      fail(`${route}: the ${where} button is not the desktop action "${desktop.label}"`);
    }
  }
  const proof = html.match(/<ul[^>]*data-proof[^>]*>([\s\S]*?)<\/ul>/);
  if (!proof) fail(`${route}: no proof line under the hero`);
  else {
    const text = unescape(proof[1].replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' '));
    for (const want of [content.proof.source.label, content.proof.free]) {
      if (!text.includes(want)) fail(`${route}: the proof line does not say "${want}"`);
    }
  }
  const bar = html.match(/<header class="hdr[\s\S]*?<\/header>/)?.[0] ?? '';
  if (!bar.includes(`href="${content.nav.github.href}"`)) fail(`${route}: no GitHub button in the bar`);
  if (!html.includes(unescape(content.faq.items[0].q)) || !/^(What is the licence\?|Lisans ne\?)$/.test(content.faq.items[0].q)) {
    fail(`${route}: the FAQ does not open with the licence question`);
  }
  const visible = unescape(html.replace(/<script[\s\S]*?<\/script>/g, '').replace(/<[^>]+>/g, ' '));
  const claims = (visible.match(/[^.]*\b(open[ -]source|açık kaynak)\b[^.]*/gi) ?? []).filter(
    (s) => !/not open source|açık kaynak değil/i.test(s),
  );
  if (claims.length) fail(`${route}: the page calls the code open source ("${claims[0].trim().slice(0, 80)}")`);

  const css = cssOf(html);
  if (!css.includes('--aw-bg-top')) fail(`${route}: the Glass stylesheet is missing`);
  if (/Wix Madefor|--color-day-ink/.test(css)) fail(`${route}: Dusk styles are still loaded`);
  if (!css.includes(':focus-visible')) fail(`${route}: the focus-visible styles are missing`);
  if (!/prefers-reduced-motion:\s*reduce/.test(css)) fail(`${route}: reduced-motion styles are missing`);
}

for (const entry of ['enterprise/index.html', 'enterprise/tr/index.html']) {
  const css = cssOf(readFileSync(path.join(dist, entry), 'utf8'));
  if (/Wix Madefor|--color-day-ink/.test(css)) fail(`/${entry}: Dusk styles are loaded`);
}

if (problems.length) {
  for (const p of problems) console.error(`::error::${p}`);
  console.error(`\n✗ home: ${problems.length} problem(s).`);
  process.exit(1);
}
console.log(`✓ home: ${HOME_PAGES.length} pages rendered on the server, Glass theme and application screenshots verified`);
