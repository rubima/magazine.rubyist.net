# proto/ — デザインの試作

サイトには出さない（`_config.yml` の `exclude` に `proto` がある）。
見本（部品・トークン・本文の組版・るびまくん・ブレークポイント）だけは試作サイトに載せる（下）。意匠探索の 3 案（`a/` `b/` `c/`）はビルドせずに開く。

## 見本

| 見本 | パス | 中身 |
|---|---|---|
| 入口 | `index.html` → `/proto/` | 見本のページを一枚ずつカードで並べる |
| 部品見本 | `parts/` → `/proto/parts/` | DESIGN.md「共通の部品」の実物 |
| トークン一覧 | `tokens/` → `/proto/tokens/` | `css/renewal.css` の `:root` のトークン |
| 本文の組版見本 | `typeset/` → `/proto/typeset/` | 記事本文（md）の語彙を実在の記事から一つずつ |
| るびまくん | `kun/` → `/proto/kun/` | 形・大きさ・目線・瞬きと、住んでいる所 |
| ブレークポイントの見本 | `folds/` → `/proto/folds/` | 主なページを組みの変わる幅ごとに並べる |

### 見る

- **試作サイト**: https://rubima-renewal.igiari.workers.dev/proto/ 。枝のプレビューなら `https://<枝名>-rubima-renewal.igiari.workers.dev/proto/`。URL を渡せば誰でも見られる
- **手元**:

```bash
bundle exec ruby proto/build.rb          # tmp/proto-site/ に組む → tmp/proto-site/proto/index.html
bundle exec ruby proto/build.rb serve    # jekyll serve → http://127.0.0.1:4002/proto/
```

### 組まれ方

`_plugins/proto_showcase.rb` が、試作サイトのビルド（Cloudflare。環境変数 `WORKERS_CI`）と手元の `RUBIMA_PROTO=1`（`build.rb` が立てる）の時だけ動く:

- `exclude` から `proto` を外す（入口と、`SHOWCASES` に並べたディレクトリの `index.html` だけを組み、ほかの試作と `build.rb` は写さない）
- 見本ごとの材料を配る: 部品見本には DESIGN.md の表（`site.parts_groups`）、トークン一覧には `:root`（`site.token_groups`）、本文の組版見本には記事から抜いた HTML（`page.typeset_groups`）

本家（magazine.rubyist.net）のビルドと `check_renewal.rb` には出てこない。試作サイトは丸ごと noindex（`_plugins/staging_noindex.rb`）なので、見本も検索には載らない。
plugin か DESIGN.md の表か `:root` を直したら serve を立て直す（`jekyll serve` は `_plugins` の変更を拾わず、表と CSS は立ち上げた時に一度だけ読む）。

### 見本を足す時

1. `proto/<名前>/index.html` を作り、frontmatter に `showcase`（名前）・`showcase_order`（入口と帯の並び）・`showcase_lead`（カードの説明）を書く
2. 頭に `{% include proto_nav.html %}` を置く（入口と見本どうしを行き来する帯。`_includes/proto_nav.html`）
3. `_plugins/proto_showcase.rb` の `SHOWCASES` にディレクトリ名を足す（足さないと exclude で組まれない）
4. 台紙の CSS はそのページの `<style>` に置く。`css/renewal.css` には入れない
5. この README の表と節、AGENTS.md の構成の表に足す

Jekyll の `exclude` は前方一致で効くので、ディレクトリ名はほかの試作（`a/` `b/` `c/` `shots/` …）の名前で始めない（`body/` は `b/` に弾かれる）。

## 部品見本（`parts/`）

DESIGN.md「共通の部品」の表の順に、実物の include と class を実在の号のデータで並べた一枚。
新しく部品を作る前に「既にあるもので足りないか」を目で確かめる・変種を見比べる・ダークや狭い幅の見え方を確かめる・`/zukai` の撮影の台に使う。

### 部品が増えた・変わった時

1. **名前・使う所・決め事**は DESIGN.md の表を直すだけ。見本の横の文は組み直すと付いてくる
2. **見本の中身**は `parts/index.html` の `case` に、表の部品名（最初の `` `…` ``）で `when` を足す。足し忘れると、その部品の所に「見本がまだ無い」と赤字で出る
3. 部品は本物の器（`.vol-toc` / `.home-series` / `.home-recent` など）に入れて置く。器の外だと templates 層の指定が効かず、本番と違う見た目になる
4. 見本の台紙の CSS（`.parts-*`）は `parts/index.html` の `<style>` に置く
5. データは frontmatter の `sample_volume`（号）と `sample_series`（シリーズ）から引く。ダミーは作らない。
   号は大・中・小の三段がそろう号を選ぶ（0064 号は小さい段に記事が無い）

## トークン一覧（`tokens/`）

`css/renewal.css` の `:root` のトークン（色・書体・字の大きさ・行送り・字間・余白・幅・角丸・影・重なり順・動き）を、組ごとに実物の値で並べた一枚。
部品の側に生の値を書く前に、近いトークンが無いかを目で探す・ライトとダークの色を見比べる・バネの緩急を動かして比べるのに使う。

`_plugins/proto_showcase.rb` が `:root`（ライト）・`:root[data-theme="dark"]`（ダーク）・`linear()` の `@supports` を読んで `site.token_groups` に配る。
名前・値・コメントは CSS から付いてくるので、トークンを足しても直しても、組み直せば一覧も替わる。

- 色は「いま」（`var()` で塗る。ヘッダのスイッチに付いてくる）・「ライト」・「ダーク」（plugin が `var()` を解いた値で塗る）の三つを並べる。ダークで差し替えない色は、ダークの見本の縁が点線
- 新しい系統の名前（`--foo-*`）を `:root` に足したら、plugin の `RubimaTokens::GROUPS` に組を足す。足さないと最後の「そのほか」に値だけで並ぶ
- 見本の台紙の CSS（`.tokens-*`）は `tokens/index.html` の `<style>` に置く

## 本文の組版見本（`typeset/`）

記事本文（md）の語彙（見出し・段落・リスト・表・引用・コードの板・写真・書影・脚注・hr・iframe）を、実在の記事から一つずつ抜いて、
記事ページと同じ `article.article-body#post-body` の中に並べた一枚。本文の CSS や `js/renewal.js` の本文の後始末を直した時に、崩れが無いかを一目で見る。

- 抜く語彙と拾う条件は `_plugins/proto_showcase.rb` の `RubimaTypeset::GROUPS`（Nokogiri の CSS セレクタと条件）。記事を新しい順に見て、最初に当たった一つを使う。ダミーの文は作らない
- 当たる記事が無い語彙は赤字で「当たる記事が無い」と出る。条件を見直す
- 記事の HTML は描いた後のものを使う（記事はページより先に描かれる）。相対の `src` / `href` は見本のページから辿れるように付け替える

## るびまくん（`kun/`）

るびまくんの暮らし（ヘッダと同じ `rkLife` で動く一匹）・大きさ・favicon・目線（`--look-x` / `--look-y`）・瞬き（`.is-blinking`）と、住んでいる所の一覧。
本棚のチップ・Random Pick・フッタの覗き方はページの中の仕掛けと結び付いているので、ここでは再現せず、住んでいる所から実物へ飛ぶ。

## ブレークポイントの見本（`folds/`）

主なページを、組みの変わる幅（1280・1121・1120・900・480・375px）の iframe で組ませて縮めて並べる一枚。上のボタンかパスの欄で映すページを替える（URL の `#/パス` でも開ける）。
幅と映すページは `folds/index.html` の中だけで決めている。

## 意匠探索（`a/` `b/` `c/`）

「るびまデザインプロトタイプ Phase 1」の記録。
発注書: リポジトリ直下 `HATCHU-design-proto.md`（正本: Issue #16）。
「あわい」憲法の内側で、方向性の違う意匠 3 案 × トップ+記事ページの一枚絵。

### 見方

ビルド不要。ブラウザで直接開ける（Google Fonts と GitHub アバターだけネットワークを使う）。

| 案 | 狙い | トップ | 記事 | 意図メモ |
|---|---|---|---|---|
| **A「静けさ」** | Claude オフィシャル寄りのミニマル。余白最大・遊び最少 | `a/top.html` | `a/article.html` | `a/NOTES.md` |
| **B「誌面」** | エディトリアル最強化。明朝大見出し・ジャンプ率MAX・縦書き題箋 | `b/top.html` | `b/article.html` | `b/NOTES.md` |
| **C「あわい」** | AとBの間+すみっコの住人「るびぃ」+マイクロインタラクション（本命） | `c/top.html` | `c/article.html` | `c/NOTES.md` |

- 案C の記事ページには **フォントつまみ仮UI**（サイドバー最上部）と
  **検収用ヘッダ画像あり/なし切替**（画面左下のスイッチ）が載っている
- 右サイドバーはブラウザ幅 1180px 以下で本文カラム内の `<details>` に畳まれる

### スクショ（`shots/`）

- `{a,b,c}-{top,article}-1280.png` … デスクトップ幅・フルページ
- `{a,b,c}-{top,article}-390.png` … モバイル幅・フルページ（サイドバーが畳まれた状態）
- `c-article-390-railopen.png` … 畳んだサイドバーを開いた状態（toggle 挙動）
- `c-article-1280-nohero.png` … 記事ヘッダ画像「なし」版

### 3案は「選ぶ」ためでなく「混ぜる素材を見つける」ためのもの

検収は taea の目視。「Aのここ+Cのここ」の混合指示を想定。
選定・混合ののち Phase 2 = design tokens + コンポーネント台帳化へ（別発注）。
