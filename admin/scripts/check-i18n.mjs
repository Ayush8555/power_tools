// Checks (1) every t('key') used in the code exists in en.json, (2) all 4 language files have the same keys and
// the same {placeholders}, with no empty values. Run: npm run check:i18n
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';

const root = new URL('..', import.meta.url).pathname;
const L = ['en', 'hi', 'te', 'hi-Latn'];
const msgs = Object.fromEntries(L.map((l) => [l, JSON.parse(readFileSync(join(root, 'messages', `${l}.json`), 'utf8'))]));
const flat = (o, p = '') => Object.entries(o).flatMap(([k, v]) => (typeof v === 'object' ? flat(v, p + k + '.') : [[p + k, v]]));
const maps = Object.fromEntries(L.map((l) => [l, new Map(flat(msgs[l]))]));
let bad = 0;
const fail = (m) => { bad++; console.error('✗', m); };

const ph = (s) => [...String(s).matchAll(/\{(\w+)\}/g)].map((m) => m[1]).sort().join(',');
for (const [k, v] of maps.en) {
  for (const l of L.slice(1)) {
    if (!maps[l].has(k)) fail(`${l}: missing ${k}`);
    else if (ph(maps[l].get(k)) !== ph(v)) fail(`${l}: placeholders differ in ${k}`);
  }
  for (const l of L) if (maps[l].has(k) && !String(maps[l].get(k)).trim()) fail(`${l}: empty ${k}`);
}
for (const l of L.slice(1)) for (const k of maps[l].keys()) if (!maps.en.has(k)) fail(`${l}: extra key ${k}`);

const files = [];
const walk = (d) => { for (const f of readdirSync(d)) { const p = join(d, f); if (f === 'node_modules' || f.startsWith('.')) continue; if (statSync(p).isDirectory()) walk(p); else if (/\.tsx?$/.test(f)) files.push(p); } };
['app', 'components', 'lib'].forEach((d) => walk(join(root, d)));
for (const f of files) {
  const src = readFileSync(f, 'utf8');
  // each call uses the nearest useTranslations() above it with the same variable name
  const decls = [...src.matchAll(/const (\w+) = useTranslations\((?:'([\w.]+)')?\)/g)].map((m) => ({ v: m[1], ns: m[2] ?? '', at: m.index }));
  for (const v of new Set(decls.map((d) => d.v))) {
    const re = new RegExp(`(?<![\\w.])${v}(?:\\.has)?\\('([\\w.]+)'`, 'g');
    for (const m of src.matchAll(re)) {
      const d = decls.filter((x) => x.v === v && x.at < m.index).pop();
      if (!d) continue;
      const key = d.ns ? `${d.ns}.${m[1]}` : m[1];
      if (!maps.en.has(key) && ![...maps.en.keys()].some((k) => k.startsWith(key + '.'))) fail(`${f.replace(root, '')}: unknown key ${key}`);
    }
  }
}
if (bad) { console.error(`\n${bad} problem(s)`); process.exit(1); }
console.log(`i18n OK: ${maps.en.size} keys × ${L.length} languages, ${files.length} files checked`);
