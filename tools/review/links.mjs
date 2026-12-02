// 記事本文のリンク切れを調べる（Issue #128。編集部と共有する検分帳に載せる検分資料）。
//
//   bundle exec jekyll build
//   bundle exec ruby tools/review/pages.rb --all > tmp/review/pages.json
//   node tools/review/links.mjs tmp/review/pages.json tmp/review/links.json [--site _site] [--no-external] [--only id,id]
//
// 見るのは本文のリンク（<a href>）と画像（<img src>）だけ（記事は #post-body の中、号のページは目次原稿の本文）。
// ヘッダ・フッタ・柱・文末の書いた人の枠は見ない（紹介文のリンクは当時のまま残す決まり）。
// 画像は shoot.mjs も「読めない画像」として見ているが、あちらは一ページ 5 枚までしか書かないので、一覧はこちらが正本。
//
// - サイト内のリンク（相対・/ 始まり・magazine.rubyist.net）: _site にファイルがあるか、# の先の id があるかを見る。確実
// - 外部のリンク: 実際に取りに行く。同じ URL は一度だけ。結果は tmp/review/linkcache.json に覚え、やり直しは続きから
//     dead   … 404 / 410、サーバーの名前が引けない、つながらない
//     unsure … 時間切れ・403・429・5xx・証明書の不具合・トップページへの転送（ページが消えた・ドメインが売られた等）。人が見て決める
//
// 出力: { generatedAt, pages: { <ページの id>: [{ kind: "link" | "img", url, text, state, note }] }, stats }

import fs from "node:fs";
import path from "node:path";

const args = process.argv.slice(2);
const opt = (name, def) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : def; };
const [manifestPath, outPath] = args.filter((a, i) => !a.startsWith("--") && !["--site", "--only"].includes(args[i - 1]));
if (!manifestPath || !outPath) {
  console.error("使い方: node tools/review/links.mjs <pages.json> <links.json> [--site _site] [--no-external] [--only id,id]");
  process.exit(1);
}
const site = path.resolve(opt("--site", "_site"));
const noExternal = args.includes("--no-external");
const only = opt("--only", "")?.split(",").filter(Boolean);
const cachePath = path.join(path.dirname(outPath), "linkcache.json");
const SELF_HOSTS = new Set(["magazine.rubyist.net"]);
const pages = JSON.parse(fs.readFileSync(manifestPath, "utf8")).filter((p) => !only?.length || only.includes(p.id));

const unescape = (s) => s.replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;|&apos;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&#x([0-9a-f]+);/gi, (_, h) => String.fromCodePoint(parseInt(h, 16))).replace(/&#(\d+);/g, (_, d) => String.fromCodePoint(Number(d)));

// 本文の切り出し
function bodyOf(html, kind) {
  if (kind === "article") {
    const s = html.search(/<article[^>]*\bid="post-body"/);
    if (s < 0) return "";
    const e = html.indexOf("</article>", s);
    return html.slice(s, e < 0 ? undefined : e);
  }
  const s = html.search(/<div[^>]*\bclass="[^"]*\bpost-body\b/);
  if (s < 0) return "";
  const e = html.indexOf("<footer", s);
  return html.slice(s, e < 0 ? undefined : e);
}

const idCache = new Map();   // ファイル → その中の id / name の集合
function idsOf(file) {
  if (!idCache.has(file)) {
    const html = fs.readFileSync(file, "utf8");
    const set = new Set();
    for (const m of html.matchAll(/\b(?:id|name)=(?:"([^"]*)"|'([^']*)')/g)) set.add(unescape(m[1] ?? m[2]));
    idCache.set(file, set);
  }
  return idCache.get(file);
}

function fileFor(pathname) {
  let p;
  try { p = decodeURIComponent(pathname); } catch { p = pathname; }
  const base = path.join(site, p);
  const tries = p.endsWith("/") ? [path.join(base, "index.html")] : [base, `${base}.html`, path.join(base, "index.html")];
  return tries.find((f) => fs.existsSync(f) && fs.statSync(f).isFile()) || null;
}

// ---- 拾う ----
const found = new Map();      // ページの id → [{url, text, state?, note?}]
const external = new Map();   // URL（# を外したもの）→ 結果
let total = 0;
for (const p of pages) {
  const file = fileFor(p.url);
  const list = [];
  found.set(p.id, list);
  if (!file) { list.push({ kind: "link", url: p.url, text: "", state: "dead", note: "このページ自体が _site に無い" }); continue; }
  const html = fs.readFileSync(file, "utf8");
  const seen = new Set();
  const body = bodyOf(html, p.kind);
  const refs = [];
  for (const m of body.matchAll(/<a\b[^>]*?\bhref=(?:"([^"]*)"|'([^']*)')[^>]*>([\s\S]*?)<\/a>/g)) {
    refs.push({ kind: "link", raw: m[1] ?? m[2], text: m[3].replace(/<[^>]+>/g, "") });
  }
  for (const m of body.matchAll(/<img\b[^>]*>/g)) {
    const src = m[0].match(/\bsrc=(?:"([^"]*)"|'([^']*)')/);
    const alt = m[0].match(/\balt=(?:"([^"]*)"|'([^']*)')/);
    if (src) refs.push({ kind: "img", raw: src[1] ?? src[2], text: alt ? alt[1] ?? alt[2] : "" });
  }
  for (const ref of refs) {
    const kind = ref.kind;
    const raw = unescape(ref.raw.trim());
    const text = unescape(ref.text).replace(/\s+/g, " ").trim().slice(0, 80);
    if (!raw || /^(mailto:|javascript:|tel:|data:|irc:|news:)/i.test(raw)) continue;
    if (seen.has(kind + raw)) continue;
    seen.add(kind + raw);
    total += 1;
    let u;
    try { u = new URL(raw, `https://magazine.rubyist.net${p.url}`); } catch { list.push({ kind, url: raw, text, state: "dead", note: "URL の形が壊れている" }); continue; }
    if (!/^https?:$/.test(u.protocol)) { if (u.protocol === "ftp:") list.push({ kind, url: raw, text, state: "unsure", note: "ftp（今のブラウザでは開けない）" }); continue; }
    if (SELF_HOSTS.has(u.hostname)) {
      const target = fileFor(u.pathname);
      if (!target) { list.push({ kind, url: raw, text, state: "dead", note: "サイト内: ページ・ファイルが無い" }); continue; }
      if (u.hash.length > 1 && target.endsWith(".html")) {
        let id;
        try { id = decodeURIComponent(u.hash.slice(1)); } catch { id = u.hash.slice(1); }
        if (!idsOf(target).has(id)) list.push({ kind, url: raw, text, state: "dead", note: `サイト内: 飛び先の #${id} が無い` });
      }
      continue;
    }
    u.hash = "";
    const key = u.href;
    if (!external.has(key)) external.set(key, null);
    list.push({ kind, url: raw, text, key });
  }
}
console.log(`${pages.length} ページ・本文のリンクと画像 ${total} 本（外部は ${external.size} 種）`);

// ---- 外部を確かめる ----
const cache = fs.existsSync(cachePath) ? JSON.parse(fs.readFileSync(cachePath, "utf8")) : {};
const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36 linkcheck";
const DEAD_CODES = new Set(["ENOTFOUND", "ECONNREFUSED", "EAI_NONAME", "ENODATA"]);

async function probe(url) {
  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const res = await fetch(url, { redirect: "follow", signal: AbortSignal.timeout(15000), headers: { "User-Agent": UA, Accept: "text/html,application/xhtml+xml,*/*;q=0.8", "Accept-Language": "ja,en;q=0.8" } });
      res.body?.cancel().catch(() => {});
      if (res.status === 404 || res.status === 410) return { state: "dead", note: `HTTP ${res.status}` };
      if (res.status >= 400) {
        if (attempt === 0 && res.status >= 500) continue;
        return { state: "unsure", note: `HTTP ${res.status}` };
      }
      const from = new URL(url);
      const to = new URL(res.url);
      // 転送の先でページが出ていれば生きている（youtu.be → youtube.com、はてなダイアリー → はてなブログ 等の引っ越し）。
      // 怪しいのは、下の階のページがトップページへ飛ばされる時だけ（ページが消えた・ドメインが売られた）
      if (from.pathname.length > 1 && to.pathname === "/" && !to.search) {
        return { state: "unsure", note: from.hostname === to.hostname ? "トップページへ転送（元のページは無いかも）" : `よそのトップページへ転送: ${to.hostname}（元のページは無いかも）` };
      }
      return { state: "ok" };
    } catch (e) {
      const code = e.cause?.code || e.cause?.cause?.code || e.name;
      if (DEAD_CODES.has(code)) return { state: "dead", note: code === "ECONNREFUSED" ? "つながらない（接続を断られる）" : "サーバーの名前が引けない（ドメインが無い）" };
      if (attempt === 0) continue;
      return { state: "unsure", note: code === "TimeoutError" || /TIMEOUT/.test(String(code)) ? "時間切れ" : /CERT|SSL|TLS/.test(String(code)) ? `証明書の不具合（${code}）` : `つながらない（${code}）` };
    }
  }
  return { state: "unsure", note: "確かめられない" };
}

if (!noExternal) {
  const todo = [...external.keys()].filter((u) => !cache[u]);
  console.log(`外部 ${external.size} 種のうち、これから確かめるのは ${todo.length} 種`);
  const byHost = new Map();   // 同じサーバーには一度に 2 本まで
  let done = 0;
  let next = 0;
  const worker = async () => {
    while (next < todo.length) {
      const url = todo[next++];
      const host = new URL(url).hostname;
      while ((byHost.get(host) || 0) >= 2) await new Promise((r) => setTimeout(r, 150));
      byHost.set(host, (byHost.get(host) || 0) + 1);
      cache[url] = { ...(await probe(url)), at: new Date().toISOString() };
      byHost.set(host, byHost.get(host) - 1);
      done += 1;
      if (done % 200 === 0) { fs.writeFileSync(cachePath, JSON.stringify(cache)); console.log(`  ${done} / ${todo.length}`); }
    }
  };
  await Promise.all(Array.from({ length: 24 }, worker));
  fs.writeFileSync(cachePath, JSON.stringify(cache));
}

// ---- まとめる ----
const out = {};
const stats = { pages: pages.length, links: total, external: external.size, dead: 0, unsure: 0, pagesWithDead: 0 };
for (const [id, list] of found) {
  const rows = [];
  for (const l of list) {
    if (l.key) {
      const r = cache[l.key];
      if (!r || r.state === "ok") continue;
      rows.push({ kind: l.kind, url: l.url, text: l.text, state: r.state, note: r.note });
    } else rows.push(l);
  }
  for (const r of rows) stats[r.state] += 1;
  if (rows.some((r) => r.state === "dead")) stats.pagesWithDead += 1;
  if (rows.length) out[id] = rows;
}
fs.writeFileSync(outPath, JSON.stringify({ generatedAt: new Date().toISOString(), stats, pages: out }, null, 1));
console.log(stats);
console.log(`→ ${outPath}`);
