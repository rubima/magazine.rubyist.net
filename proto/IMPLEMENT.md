# 実装指示書 — 案A トップページ（proto → 本実装）

2026-08-08 の磨き込み（issue #18）の決定稿を本実装へ翻訳するための指示書。
**見た目の正は `proto/a/top.html` + `style.css` + `shelf.js`**。運用ルールの正は `proto/RULES.md`（状態つき）。

## 0. 前提と掟

- 触る場所: `_layouts/default.html`（home）・`_includes/renewal_*.html`・`css/renewal.src.css`・`js/renewal.js`
- スタイリングは CLAUDE.md の掟に従う: **utility 第一 → 3回繰り返したら components 昇格**。
  原稿は `renewal.src.css`、`npm run css` で焼いて**両方コミット**
- 既存記事 md は無改造。新 frontmatter キーは全て**任意**（無くても機械フォールバックが効くこと）
- RULES.md で 🤝相談中 の項目は、実装前にねこさんと決着させる（先行実装するなら提案どおりで作って PR 上で相談）

## 1. データ供給（新しい JSON / md は作らない）

全て既存データから機械で引く。**編集部の新しい手間はゼロ**が合格条件。

| データ | 出どころ |
|---|---|
| 号の一覧・刊行年月 | `tags` に `index` を含む投稿（号 index）。日付はファイル名由来の `page.date` |
| 最新号 | 上記を日付降順で先頭 |
| 号内記事の抽出 | `articles_in_volume` があれば優先、無ければ同号 posts を日付降順。**巻頭言(ForeWord)・First Step Ruby・編集後記(EditorsNote) をタグで除外**（RULES 2） |
| 著者表示 | `post_author` をカンマで割り `authors.yml` 突き合わせ。RULES 3 の丸めルール。台帳に無い名前は「そのまま表示 + 頭文字アイコン」 |
| 号の代表写真 | 号内記事の冒頭画像を自動収集。frontmatter `hero_image:` で上書き（RULES 1） |
| 記事タイル短語 | frontmatter `thumbnail_text:`、無ければカテゴリ名/号数（RULES 4） |
| 特集号 | 号 index に `special_title:` を書いた号だけ幅広装丁（RULES 7） |
| 動的キャプション | 「(NN 年前)」= `site.time` − 2004-09 の経過年。「通算 NN 号」= 号 index の総数 |

## 2. セクション別の要点

### ヒーロー（最新号）

- `--paper-2` の帯で包む（純白は試して不採用、経緯は style.css コメント）
- 「最新号」= 墨ベタチップ。タイトル・写真・ボタンの3箇所とも号ページへリンク
- 号内記事は 6 件、タイトル左（太字）+ 著者チップ右（10.5px / アイコン 18px）
- ボタンは Ruby 赤 + 太字 + chevron（hover: 深い赤 #8E1526 + 浮き + 矢印右移動）

### 最新記事（8件・罫線グリッド）

- カードは gap で等幅を保ち、**罫線は擬似要素でガター中央**（proto の .cards / .card::before/::after をそのまま移植）。
  行頭に縦線なし・2段目から全幅横線。4列→2列→1列の nth 敷き直しも proto の通り
- 画像なしタイルは**桜鼠一色**（3色ローテは不採用）。noface アイコンも同色
- 「すべての記事」は末尾・右揃え・罫線上

### リンクの作法（全サイト共通の文法）

- 矢印は **Material Icons `chevron_right` のインライン SVG に統一**（アイコンフォント不使用）。
  `_includes/icon_chevron.html` 的な partial に切り出して使い回す
- 見出しリンク・末尾リンク: 既定グレー(--ink-2) → hover で Ruby 赤 + 3px 右移動
- 記事タイトルは**全部 weight 700**（カード・一覧・リスト共通）

### Rubyist Hotlinks / 地域 Ruby 会議

- タグで絞って新しい順 5 件（Hotlinks / regionalRubyKaigi）
- 2列の**ガターは 200px**、中央に区切り罫線（grid 子の丈揃いを利用）。1列時は罫線なし
- 末尾リンクは「〜一覧」の文言で、**記事単位バックナンバーページのアンカー**へ

### 本棚（全バックナンバー）

- 見出し「Rubyist Magazine 全バックナンバー」+ 創刊キャプションを**2行センター**
- 背表紙は Liquid ループで生成。装丁は剰余で機械決定（RULES 7）:
  地色 = 号数 % 3、赤 = 創刊号+10号毎、判型高さ = 号数 % 4。**記事件数との連動はしない**（決着済み）
- 号数は縦書き・太字(700)・上寄り。**X センターは `line-height: 背の内幅` の技**（style.css 参照）
- 年ゲージ: ループ内で前号と年を比べ、5年境界をまたいだら点線目盛りを挟む
- 全幅スクローラ + ← → ボタン + 端フェード出し入れ + hover ポップ = `proto/a/shelf.js` を移植
  （ISSUES ハードコードは、Liquid が焼く `<script type="application/json" id="shelf-data">` に置換。
    写真はポップを開いた瞬間に src を差す遅延読み込み）
- 棚板線は `.shelf::after` 方式（着地中の本の下辺線と重なって同化。hover の浮きで裾が抜けない）
- **WIP 号を棚に並べるかは未決**（ねこさん相談。並べるなら仮綴じ風の装丁案）

### るびまとは

- 本文は静的（include 化）。**文面は創作なのでねこさん検収必須**（RULES 8）
- 巻頭言引用は一旦なし。末尾に「るびまについて FAQ ›」をセンター揃え（section-more 作法）
- FAQ は別ページへ移動してリンク（RULES 9）

## 3. 検収

- 見た目が変わる工事なので shot-compare（画素比較）は使えない。**proto と並べて目検分**
- `LANG=C bundle exec jekyll build` が通ること（CI 再現）
- `npm run css` 後に `git status` が clean なこと（src と焼きの両コミット確認）
- 確認画面幅: 1440 / 900 / 480（罫線グリッドの敷き直しと棚のスクロールを重点に）

## 4. 実装前にねこさんと決着させる項目（RULES.md の 🤝相談中）

1. ヒーロー写真の選び方（RULES 1）
2. 号内記事一覧の選定（RULES 2）
3. 著者複数の表記（RULES 3）
4. 画像なしタイルの短語運用（RULES 4）
5. 最新記事の件数 8件 or 4+テキスト（RULES 5。proto は案a=8件で進行中）
6. WIP 号の棚での扱い（RULES 7 派生）
