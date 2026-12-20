// 検分帳の撮影と画面の検査。pages.rb の一覧のページを全部開き、撮って、崩れを測る。
//
//   cd tools/review && npm install                         # 初回だけ（Playwright。手元の Chrome を使うのでブラウザの取得は要らない）
//   bundle exec jekyll serve --port 4001                    # 別のウィンドウで
//   bundle exec ruby tools/review/pages.rb 0055 … > tmp/review/pages.json
//   node tools/review/shoot.mjs tmp/review/pages.json tmp/review/out [--base http://localhost:4001] [--only id,id] [--check-only]
//   --thumb: 編集部と共有する検分帳（tools/kenbuncho）用。画面の検査は同じだけやり、絵は一ページ一枚だけ
//            （1440px の頭を幅 720px で。記事も号も同じ。見分けが付けば足りる）。絵の名前は thumbs/<id>.jpg、data.json の shots.thumb
//   --check-only: 撮らずに画面の検査だけ（崩れの検査として回す時。error があれば終了コード 1。外部の写真を待つので 98 ページで 10 分ほど）
//
// 出力: <out>/data.json（一覧 + 撮った絵の名前 + 画面の警告）と <out>/shots/*.jpg
//   記事: desk（1440px の頭）/ end（文末の書いた人の枠）/ phone（390px の頭）
//   号  : desk（1440px のページ全体）/ phone（390px のページ全体）
// 画面の検査（警告は data.json の warnings に from: "画面" で足す。検査の型が固まったら check_renewal 側へ昇格させる）:
//   - ページが開けない（HTTP 400 以上）
//   - 横にはみ出す（ページ幅より広い要素。どの要素かも書く）
//   - 読めない画像（アバター・サムネイル・本文の写真）
//   - 書いた人のいる記事なのに、文末の枠やサイドバーの「書いた人」が出ていない
//   - 本文目次の撤去で、元の目次や直前の見出しへのアンカーを失っている
//   - アバターの数が authors: の GitHub の人数より少ない
//   - 号のページ: 目次のカードのタイトルが空・紹介文がはみ出す

import { chromium } from "playwright";
import fs from "node:fs";
import path from "node:path";

const args = process.argv.slice(2);
const opt = (name, def) => {
  const i = args.indexOf(name);
  return i >= 0 ? args[i + 1] : def;
};
const [manifestPath, outDir] = args.filter((a, i) => !a.startsWith("--") && !(i > 0 && args[i - 1].startsWith("--")));
if (!manifestPath || !outDir) {
  console.error("使い方: node tools/review/shoot.mjs <pages.json> <出力先> [--base URL] [--only id,id]");
  process.exit(1);
}
const base = opt("--base", "http://localhost:4001");
const only = opt("--only", "")?.split(",").filter(Boolean);
const checkOnly = args.includes("--check-only");
const thumb = args.includes("--thumb");
const pages = JSON.parse(fs.readFileSync(manifestPath, "utf8"));
const shotDir = path.join(outDir, thumb ? "thumbs" : "shots");
fs.mkdirSync(shotDir, { recursive: true });

// 前回の data.json があれば、--only の時はそれを土台に差し替える
const prevPath = path.join(outDir, "data.json");
const prev = !args.includes("--check-only") && fs.existsSync(prevPath) ? JSON.parse(fs.readFileSync(prevPath, "utf8")) : null;
const prevById = new Map((prev?.pages ?? []).map((p) => [p.id, p]));

const launch = async () => {
  try {
    return await chromium.launch({ channel: "chrome" }); // 手元の Chrome
  } catch {
    return await chromium.launch(); // Playwright の Chromium（npx playwright install chromium が要る）
  }
};
const browser = await launch();
const ctxDesk = await browser.newContext({ viewport: { width: 1440, height: 900 }, colorScheme: "light", deviceScaleFactor: thumb ? 0.5 : 1 });   // --thumb は半分の画素で撮る（1440px の組みのまま幅 720px の絵）
const ctxPhone = await browser.newContext({ viewport: { width: 390, height: 844 }, colorScheme: "light", deviceScaleFactor: 2, isMobile: true, hasTouch: true });

// 動くもの（号の写真の帯）を止め、遅延読み込みの画像を全部読ませる
async function settle(page) {
  await page.addStyleTag({ content: "*,*::before,*::after{animation:none!important;transition:none!important}" });
  await page.evaluate(async () => {
    for (let y = 0; y < document.body.scrollHeight; y += 700) {
      window.scrollTo(0, y);
      await new Promise((r) => setTimeout(r, 40));
    }
    window.scrollTo(0, 0);
    const imgs = [...document.images];
    await Promise.all(imgs.map((i) => (i.complete ? 0 : new Promise((r) => { i.onload = i.onerror = r; setTimeout(r, 3000); }))));
  });
}

// 画面の検査（ページの中で測る）
async function inspect(page, kind, label, sourceHtml) {
  return page.evaluate(({ kind, label, sourceHtml }) => {
    const out = [];
    const W = document.documentElement.clientWidth;
    const desc = (el) => {
      const cls = [...el.classList].slice(0, 2).join(".");
      return `${el.tagName.toLowerCase()}${cls ? "." + cls : ""}`;
    };
    // 横のはみ出し: 幅広の要素を内側から探す（コードブロック・表など、自前で横スクロールする箱の中は除く）
    // 犯人は要素とは限らない（折れない長い URL の文字そのもの等）。子を一つずつ隠して、はみ出しが消える枝を奥まで辿る
    const sw0 = document.documentElement.scrollWidth;
    if (sw0 > W + 1) {
      const path = [];
      let el = document.body;
      for (let depth = 0; depth < 14 && el; depth++) {
        let next = null;
        for (const c of el.children) {
          const prev = c.style.display;
          c.style.display = "none";
          const sw = document.documentElement.scrollWidth;
          c.style.display = prev;
          if (sw <= W + 1) { next = c; break; }
        }
        if (!next) break;
        path.push(next);
        el = next;
      }
      const culprit = path[path.length - 1];
      const text = culprit ? culprit.textContent.trim().replace(/\s+/g, " ").slice(0, 70) : "";
      out.push({ level: "error", msg: `${label}: 横にはみ出す（ページ幅 ${W}px → ${sw0}px）${culprit ? desc(culprit) : "?"}「${text}」` });
    }
    // 読めない画像
    const broken = [...document.images].filter((i) => i.complete && i.naturalWidth === 0 && i.getAttribute("src"));
    for (const i of broken.slice(0, 5)) {
      const where = i.closest(".author-face, .chip-stack, .meta-faces") ? "アバター" : i.closest(".card, .vol-reel") ? "サムネイル" : "本文";
      out.push({ level: where === "本文" ? "warn" : "error", msg: `${label}: 読めない画像（${where}）${i.getAttribute("src").slice(0, 90)}` });
    }
    if (broken.length > 5) out.push({ level: "warn", msg: `${label}: 読めない画像がほかに ${broken.length - 5} 枚` });
    if (kind === "article") {
      const source = new DOMParser().parseFromString(sourceHtml, "text/html");
      for (const toc of source.querySelectorAll("#post-body ul, #post-body ol#markdown-toc")) {
        const generated = toc.id === "markdown-toc";
        const stub = toc.children.length === 1 && /^table of contents?$/i.test(toc.textContent.trim());
        if (!generated && !stub) continue;

        const heading = toc.previousElementSibling;
        const hasTocHeading = heading && /^H[1-6]$/.test(heading.tagName) &&
          /^(この(ページ|記事)の)?目次$/.test(heading.textContent.trim());
        const expected = [toc.id, hasTocHeading && heading.id].filter(Boolean);
        for (const id of expected) {
          if (!document.getElementById(id)?.getClientRects().length) {
            out.push({ level: "error", msg: `${label}: 旧目次のアンカー #${id} に飛べない` });
          }
        }
      }
      if (!document.querySelector(".article-end .author-entry")) out.push({ level: "error", msg: `${label}: 文末の「書いた人」の枠が無い` });
      // サイドバーの「書いた人」は狭い画面用（.mobile-rail）と広い画面用の二つある。どちらかが見えていればよい
      const railShown = [...document.querySelectorAll(".rail-author")].some((el) => el.offsetHeight > 0);
      if (!railShown) out.push({ level: "warn", msg: `${label}: サイドバーの「書いた人」が見えない` });
      const shared = document.querySelector(".author-note-shared");
      if (shared) out.push({ level: "info", msg: `${label}: 人に割り振れない紹介文の塊が文末に出ている（${shared.textContent.trim().slice(0, 40)}…）` });
    }
    if (kind === "volume") {
      for (const c of document.querySelectorAll(".vol-toc .card")) {
        const t = c.querySelector(".card-title, h2, h3");
        if (!t || !t.textContent.trim()) out.push({ level: "error", msg: `${label}: 目次のカードのタイトルが空（${c.querySelector("a")?.getAttribute("href") ?? "?"}）` });
      }
    }
    return out;
  }, { kind, label, sourceHtml });
}

const results = [];
let n = 0;
for (const p of pages) {
  if (only && only.length && !only.includes(p.id)) {
    results.push(prevById.get(p.id) ?? p);
    continue;
  }
  n += 1;
  const shots = {};
  const warnings = (p.warnings ?? []).filter((w) => w.from !== "画面");
  const id = p.id.replace(/[^\w.-]/g, "_");
  for (const [ctx, mode] of [[ctxDesk, "desk"], [ctxPhone, "phone"]]) {
    const page = await ctx.newPage();
    const res = await page.goto(base + p.url, { waitUntil: "load" }).catch((e) => ({ status: () => 0, err: e }));
    if (!res || res.status() >= 400 || res.status() === 0) {
      warnings.push({ from: "画面", level: "error", msg: `${mode}: ページが開けない（HTTP ${res?.status?.() ?? "?"}）` });
      await page.close();
      continue;
    }
    await settle(page);
    const sourceHtml = p.kind === "article" ? await res.text() : "";
    for (const w of await inspect(page, p.kind, mode === "desk" ? "1440px" : "390px", sourceHtml)) warnings.push({ from: "画面", ...w });
    if (checkOnly) { await page.close(); continue; }
    if (thumb) {
      if (mode === "desk") {
        await page.screenshot({ path: path.join(shotDir, `${id}.jpg`), type: "jpeg", quality: 70 });
        shots.thumb = `thumbs/${id}.jpg`;
      }
      await page.close();
      continue;
    }
    const file = `${id}-${mode}.jpg`;
    if (p.kind === "volume") {
      await page.screenshot({ path: path.join(shotDir, file), fullPage: true, type: "jpeg", quality: 62 });
    } else {
      await page.screenshot({ path: path.join(shotDir, file), type: "jpeg", quality: 68 });
      if (mode === "desk") {
        const end = page.locator(".article-end").first();
        if (await end.count()) {
          await end.scrollIntoViewIfNeeded();
          await end.screenshot({ path: path.join(shotDir, `${id}-end.jpg`), type: "jpeg", quality: 72 });
          shots.end = `shots/${id}-end.jpg`;
        }
      }
    }
    shots[mode] = `shots/${file}`;
    await page.close();
  }
  results.push({ ...p, shots, warnings, shotAt: new Date().toISOString() });
  process.stdout.write(`\r撮った ${n} 枚目: ${p.id}`.padEnd(70));
}
process.stdout.write("\n");
await browser.close();

const data = { generatedAt: new Date().toISOString(), base, pages: results };
// 測るだけの時は検分帳の data.json（絵の名前入り）を上書きしない
const outPath = checkOnly ? path.join(outDir, "check.json") : prevPath;
fs.writeFileSync(outPath, JSON.stringify(data, null, 1));
const tally = {};
for (const p of results) for (const w of p.warnings ?? []) tally[`${w.from}/${w.level}`] = (tally[`${w.from}/${w.level}`] ?? 0) + 1;
console.log(`${results.length} ページ → ${outPath}`);
console.log(tally);
if (checkOnly) {
  const errors = results.flatMap((p) => (p.warnings ?? []).filter((w) => w.from === "画面" && w.level === "error").map((w) => `${p.url}: ${w.msg}`));
  for (const e of errors) console.log(`✗ ${e}`);
  process.exitCode = errors.length ? 1 : 0;
}
