// OGP 画像の撮影。tools/generate_ogp.rb が書いた cards.json を読み、card.html で一枚ずつ組んで JPEG に焼く。
// 直に叩かず generate_ogp.rb から呼ばれる。
//
//   node tools/ogp/shoot.mjs <cards.json> <出力先>
//
// 成功した slug を一行ずつ標準出力に返す（generate_ogp.rb がそれだけを済みとして記録する）。
// 読めない画像があった OGP 画像は警告を標準エラーに出し、撮ってはおく（アバターの頭文字・写真の無い組みに倒れるわけではないので気づけるように）。

import { chromium } from "playwright";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const [cardsPath, outDir] = process.argv.slice(2);
if (!cardsPath || !outDir) {
  console.error("使い方: node tools/ogp/shoot.mjs <cards.json> <出力先>");
  process.exit(1);
}
const cards = JSON.parse(fs.readFileSync(cardsPath, "utf8"));
const template = pathToFileURL(path.join(path.dirname(fileURLToPath(import.meta.url)), "card.html")).href;

const launch = async () => {
  try {
    return await chromium.launch({ channel: "chrome" }); // 手元の Chrome
  } catch {
    return await chromium.launch(); // Playwright の Chromium（npx playwright install chromium が要る）
  }
};
const browser = await launch();
// 雛形は file:// で開き、画像もリポジトリから file:// で読む
const context = await browser.newContext({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1, colorScheme: "light" });
const page = await context.newPage();
await page.goto(template);

let failed = 0;
for (const [i, card] of cards.entries()) {
  try {
    // 前の一枚の画像や字の測り値を持ち越さないよう、一枚ごとに開き直す
    if (i > 0) await page.goto(template);
    const broken = await page.evaluate((c) => window.render(c), card);
    if (broken.length) console.error(`画像が読めない: ${card.slug}: ${broken.join(", ")}`);
    await page.screenshot({ path: path.join(outDir, `${card.slug}.jpg`), type: "jpeg", quality: 85 });
    console.log(card.slug);
  } catch (e) {
    failed += 1;
    console.error(`NG: ${card.slug}: ${e.message}`);
  }
}
await browser.close();
process.exit(failed ? 1 : 0);
