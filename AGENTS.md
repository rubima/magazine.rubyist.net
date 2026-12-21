# るびまリニューアル — エージェント向けの手引き

Rubyist Magazine（るびま、magazine.rubyist.net）のデザインリニューアルのリポジトリ。
本家 `rubima/magazine.rubyist.net` の private ミラー（`rubima/rubima-renewal`）。

## ブランチ

| ブランチ | 役割 |
|---|---|
| `master` | 本家の写し。直接コミットしない（上流同期だけ） |
| `renewal` | リニューアルの幹（default branch）。作業ブランチはここから切り、PR でここへ戻す |

- 上流同期: `git fetch upstream && git checkout master && git merge --ff-only upstream/master && git checkout renewal && git merge master`
- 本家に提案する時は `master..renewal` の差分が全貌になる

## 進行表

https://github.com/orgs/rubima/projects/1 （Backlog → Todo → In Progress → Review → Done）

- PR 本文に `closes #N` / `refs #N` を書いて Issue と紐づける（カンバンの自動化がこれで動く）
- PR は列なしで入ってくるので、出したら Review に置く
  （`gh project item-list 1 --owner rubima --format json` で item id を引いて `gh project item-edit`）

## ビルドと確認

```bash
bundle install
bundle exec jekyll build                  # _site/ に生成
bundle exec jekyll serve --port 4001      # ローカル確認
bundle exec ruby tools/check_renewal.rb   # 退行検査（PR の前に手で回す。CI では走らない）
ruby tools/convention_lint.rb             # 書き方のルールだけを一瞬で見る（check_renewal にも入っている）
ruby tools/design_lint.rb                 # デザインのルールの違反と、許可の一覧に無い生の値（見ておく）の一覧。認めた例外は件数だけ（check_renewal にも入っている）
```

- 記事のリンクを直してマージしたら、renewal の上で `bundle exec ruby tools/kenbuncho/relink.rb --since HEAD~1` を回す（検分帳のリンク切れの欄を、そのページだけ送り直す。`tools/kenbuncho/README.md`）

- デプロイ: Cloudflare Workers Builds（push で自動）。`bundle exec jekyll build` → `npx wrangler deploy`（`wrangler.jsonc` が `_site` を静的配信）
- 本番: https://rubima-renewal.igiari.workers.dev/ （production branch は `renewal`）
- ブランチプレビュー: `https://<ブランチ名>-rubima-renewal.igiari.workers.dev/`
- 見た目を変えないリファクタの検収は `tools/shot-compare.sh`（before / after の画素比較。使い方はスクリプト冒頭）

## 構成

各ファイルの役目は、ファイルの頭のコメントに書いてある。ここは地図だけ。

| 場所 | 中身 |
|---|---|
| `_layouts/` | `home`（トップ）/ `post`（記事と号のページの二役。`tags` に `index` があれば号）/ `page`（常設ページ。FAQ・記事の書き方など号に紐づかない読み物を記事と同じ組みで）/ `default`（汎用）/ `series` |
| `_includes/` | 部品。`home/`（トップの節）・`volume/`（号のページ）・`article/`（記事ページ）。`index_toc.md` が号の目次 |
| `_plugins/` | ビルド時の加工。`home_data.rb` がデータの元締め（`site.data.home` と記事・号への後付け） |
| `_data/` | `series.yml`（シリーズ台帳。足すと `/series/<tag>/` ができる） |
| `css/renewal.css` | 全スタイル。素の CSS 一本・ビルド無し |
| `js/renewal.js` / `js/search.js` | 本文の DOM の後始末・ヘッダ・スライドショー等 / サイト内検索 |
| `tools/` | `check_renewal.rb`（退行検査）・`convention_lint.rb`（書き方のルール）・`design_lint.rb` と `design_lint_allow.yml`（デザインのルール と例外の棚卸し・理由つきで認めた例外の一覧）・`profile_lint.rb`（著者枠の崩れ）・`kaikan.rb`（WIP 号の index 生成）・`ship.rb`（刊行用の表紙・雛形生成）・`generate_ogp.rb` と `ogp/`（OGP 画像。焼いて `images/ogp/` にコミットする）・`review/` と `kenbuncho/`（検分帳。`tools/kenbuncho/README.md`）・`people_merges.yml`（人の名寄せの正本） |
| `proto/` | デザインの試作。サイトには出さない。`proto/index.html` は見本の入口、`proto/parts/`（部品）・`proto/tokens/`（トークン）・`proto/typeset/`（本文の組版）・`proto/kun/`（るびまくん）・`proto/folds/`（ブレークポイント）は見本（どれも試作サイトにだけ載る。手元は `bundle exec ruby proto/build.rb`。`proto/README.md`） |
| `DESIGN.md` | デザイン憲法（コンセプト・五箇条・トンマナ・禁じ手） |
| `articles/NNNN/_posts/` | 記事（`YYYY-MM-DD-名前.md`）と号 index（`*-index.md`） |

## 設計方針

1. **既存記事の本文はなるべく触らない**。20 年分の記事に服だけ着せ替える。表示時の加工（plugin・CSS・JS）で済むならそれを先に考える。
   本文を直すのは必要な時だけ、文字は変えず構造（見出し・空行・リスト）だけ。コミットは `content:` で分ける。
   frontmatter のメタデータは機械で足してよい
2. **書き手が置いた並びを動かさない**。写真の位置も原稿のうち。JS で組み替えない
3. **編集部の運用を重くしない**。新機能は「yml に足すだけ」「マージするだけ」に寄せる
4. **幅は二段構え**: 記事本文 740px（`--container-article`）、カード面 1080px。サイドバーと並ぶ広い画面（1121px 以上）では本文を 764px にして、本文の字の左端とサイドバーのベースの右端をカード面の 1080px に揃える
5. **WIP 号**: 号 index の frontmatter `wip: true` で「編集中」表示 + noindex + 目次の自動収集。
   Ship = 巻頭言と `articles_in_volume` を書いて `wip` を外す

## デザインの判断

**見た目に関わる変更（CSS・テンプレート・画像・アイコン・動き・画面に出る文言の調子）の前に `DESIGN.md` を読む**。
頼まれていなくても読む。判断に迷ったら五箇条に照らし、PR にはどの条に拠ったかを一言書く。

1. 本文が主賓（主役を食う装飾は削る）
2. 迷ったら、あわいに立つ（日記⇄雑誌、私⇄公、懐かしさ⇄先進性の、両方を感じられる方）
3. 温もりは細部に、静けさは全体に
4. 二十年は倉庫でなく本棚
5. 書き手の顔が見える

禁じ手: トリッキーなナビゲーション / 主張しすぎるアニメーション / 時代遅れに見える懐古 / 本文より目立つ装飾。
具体の決め事（ヒーロー写真・本棚の装丁・るびまくんなど）も `DESIGN.md` にある。新しく決めたらそこを書き換える。

## 用語

コメント・手引き・PR で使う呼び名。旧い呼び名は `tools/convention_lint.rb` が落とす（同じ字で別の意味の言葉は拾わない）。
新しく呼び名を決めたら、この表に足す。

| 使う | 使わない | 指す物 |
|---|---|---|
| トークン | 段 | `:root` の `--text-*` / `--space-*` などの値。段落・二段組・「一段深い紙」の段は別の言葉なのでそのまま |
| サイドバー | 柱 | 記事ページの右の列（`.article-rail`）と、バックナンバーの右の年の目次。「るびまの柱」のような別の意味の柱はそのまま |
| アバター | 顔 | 著者の写真の丸（`author_face.html`・`.noface`）。記事・号のカードの写真はサムネイル。「書き手の顔が見える」「顔を出す」・るびまくんの顔・似顔絵はそのまま |
| サイズ | 寸法 | 箱・画像・アイコンの大きさ |
| ベース | 地・素地 | 下に敷く面とその色（ベースの色・ベースを敷く・ベースの板）と、要素の素の状態（`base` 層）。地の文・着地・地域・地図は別の言葉なのでそのまま |
| ウィンドウ | 窓 | ブラウザの表示域（「ウィンドウの幅」） |
| ルール | 掟 | 人が守る決め事も、機械で落とす検査（`convention_lint.rb` / `design_lint.rb`）の中身も「ルール」。道具そのものは lint |
| タイトル | 題・題字 | 記事・号・一覧・節のタイトル。副題はサブタイトル |
| カード | 札 | 記事の一枚（`.card` / `.vol-card`）・巻頭言の一枚（`.vol-foreword`）・検分帳の一枚 |
| チップ | 札 | 号の案内の小さな一枚（`.vol-chip`） |
| ラベル | 札 | 小さな印（`.sign-role`・`.hero-badge` など） |
| OGP 画像 | 札 | OGP の一枚 |
| ブレークポイント | 折り目 | `@media` の幅の境目（900px・480px・1121px など）。ヒーローのめくれの紙の折り目・コピーの一行目の折り目は別の言葉なのでそのまま |

## コメントと文書のルール

1. **コメントは、書いていないと次の人が困ることだけ**。残すのは三つ:
   - **罠**: 知らずに直すと壊れること（ブラウザの癖・層や詳細度の勝ち負け・読み飛ばされる書き方・計算の都合で動かせない値）
   - **よそとの約束**: このファイルだけ読んでも見えない受け渡し（JS が付ける class・plugin が配る値・include の引数・テストの意図）
   - **出どころの見えない数字**: 足し算や実測で決めた値。`calc()` で式に書けるなら、コメントでなく式にする

   書かないもの: コードを読めば分かる説明、見出し代わりの名札、見た目を選んだ理由と経緯（PR に残る）、
   lint と許可の一覧（`tools/design_lint_allow.yml`）・この手引きに書いてある決まりの繰り返し。
   templates 層の節の頭の `/* ---------- ファイル名 ---------- */` は目印なので残す
2. **コメントに経緯を書かない**: Issue / PR の番号、日付、誰の判断か、試してやめた案。それはコミットと PR に書く
   （`tools/convention_lint.rb` が落とす）
3. **ファイルの役目は、そのファイルの頭のコメントに短く書く**。この手引きには場所の地図だけを置く
4. **手引きは今の決め事だけ**。済んだ話・残課題・進捗は Issue と PR へ。決め事が変わったら古い記述を書き換える（追記で積まない）
5. **手引きの本体は `AGENTS.md`**。`CLAUDE.md` は読み込み（`@` の行）だけにする
6. **手引きで指すパスは実在させる**。ファイルを消す・動かす時は、指している記述も同じ PR で直す
7. **一度きりの道具は、役目が済んだら消す**（git の履歴から戻せる）。残す道具は「構成」の表に載せる
8. **サイトに出さないファイルを足したら `_config.yml` の `exclude` に足す**（Jekyll は知らないファイルをそのまま `_site` に写す）

## 書いた人（authors:）の決め方

書いた人の欄は「**記事の文を書いた人**」の欄。アバター・GitHub・紹介文は一人を指す前提で作ってある。クレジットを漏れなく拾う場ではない。

**入れる**
- 本文の「書いた人：」の行、節ごとの「書いた人」の欄、本文末の署名（署名に並ぶ人は、一部の節しか書いていなくても全員）
- 役つきで本文に名がある人: 訳・注釈・編集・まとめ（`role:` を付ける）
- 対談・インタビュー: 聞き手は `authors:` に `role: 聞き手`、語り手は `guests:`
- 本文に個人の書き手があれば**個人だけ**。元の目次の名乗りが「〇〇 Ruby 会議 NN 実行委員会」でも団体は並べない

**入れない**
- 撮影・写真提供の人（名前は本文に残る）
- 寄せ書き: 編集後記・周年のたより・「識者からのメッセージ」など。一人ずつ署名があっても `るびま編集部`（github: rubima）か、元の目次の署名で畳む
- 文末のあいさつだけに名がある人
- 敬称つき・サービス上の別名のままの名前（`tools/people_merges.yml` の本名に寄せる）

**人数は 6 人くらいが目安**（`guests:` は別に数える）。7 人以上になりそうなら団体名で畳むか相談する。
呼び名だけで誰か分からない人が多い時と、個人が分からない時は団体名のまま。迷ったら本家の号の目次の「書いた人 :」を基準にする。

**書く欄は `name` / `github` / `role` / `profile` だけ。`x:` は書かない**（`check_renewal.rb` が落とす）。
X のハンドルは `tools/people_merges.yml` の `x:` に置く。ただし紹介文の原文に筆者が書いていたアカウントや所属の書き添えは落とさず、
原文の書き方のまま `profile:` の頭に戻す。

**検分・レビューで直す時**
1. 直すのは誤りだけ（違う人に付いている・誤記・本文に無い人）。足せる情報（クレジットの補い・ID の追加）は PR に入れず、一覧で提案する
2. マージ済みの号と書き方が変わる直しは入れずに「要相談」として出す。揃いが網羅より先
3. 書いた人を変える時は、本文の根拠の行（ファイルと行番号・引用）を PR に添える
4. 名前を替えたら `tools/people_merges.yml` にも足す
5. 紹介文（`profile:`）の切れたリンクは張り替えない（当時の本人の文として残す）

## スタイリングのルール

`css/renewal.css` 一本を手で書く。

1. **層は三つ**（`@layer base, components, templates;`。詳細度より層の順が先に効く）
   - `base` … 要素のベース
   - `components` … 部品・md 語彙・JS が付け外しする状態
   - `templates` … テンプレの一点物。`_layouts` / `_includes` のファイルごとに節を切る。components より常に勝つ
2. **md（記事本文・号 index）から使う class は components 層**
3. **記事本文のタイポグラフィは要素セレクタ**（`.article-body h2` 等）
4. **class 名は意味で付ける**（`.hero-title`。`.mt-4` のような見た目の名前は付けない）。
   形は「部品-部分」のケバブケース（`.vol-hero-head`）。変種も同じ `-` で繋ぎ（`.vol-cards-feature` / `.shelf-btn-prev`）、
   JS が付け外しする状態は `.is-*`（`.is-open`）。BEM の `__` / `--` は使わない。
   局所の custom property も略さない（`--footer-paper`。`--fp` にしない）
5. **狭幅のブレークポイントは 900px と 480px の二つ**。`max-width` で書き、同じ要素なら 480px を後に置く
6. **CSS の入れ子（`&`・ルールの中の `@media`）は使わない**。Safari / iOS 17.2 未満・Chrome 120 未満が丸ごと読み飛ばす
7. **ダークは `:root` のトークンを差し替えるだけ**。ダークの `:root` は `[data-theme="dark"]` と
   `@media (prefers-color-scheme: dark)` の `:not([data-theme="light"])` の**二か所に同じ中身**がある。両方直すこと。
   部品の側に素の `@media (prefers-color-scheme: dark)` を書かない（OS がダークでスイッチを「ライト」にした人にだけ効く）
8. **字の大きさは rem、余白・幅・罫は px**。rem はブラウザの文字の大きさの設定に付いていく。
   px の値が読めるよう `calc(13.5rem / 16)` と書く（16px は `1rem`）。
   px の箱に収める字（アバターの頭文字・背表紙など）と、ウィンドウの幅で決める `clamp()` の字は px のまま
11. **字の大きさ・行送り・字間・余白・角丸・影・重なり順は `:root` のトークン（`--text-*` / `--leading-*` / `--tracking-*` / `--space-*` / `--radius-*` / `--shadow-*` / `--z-*`）から選ぶ**。
   トークンの外の値を書く前に、近いトークンで足りないか確かめる。トークンの外の値は `tools/design_lint.rb` が拾い、
   許可の一覧（`tools/design_lint_allow.yml`）に無いものが一つでもあると「見ておく」に並んで `check_renewal.rb` が落とす。
   どうしてもトークンの外が要る時は、一覧の理由の組にその場所（セレクタと値）を足す。合う組が無ければ理由ごと組を足す（理由は一覧が正本。CSS の側には書かない）。
   一覧は値でなく場所で照らす（同じ値の崩れを素通りさせない）。値を直して例外でなくなったら一覧の行も消す（残すと落ちる）
   トークンを増やす時は `:root` に足す（部品の側で新しい生の値を増やさない）
9. **見出しとタイトルは `word-break: auto-phrase`**（文節で折る）。見出しは base 層でまとめて当ててある。
   説明文と地の文には掛けない（行末まで詰めて流す）。一行ずつ帯や行に組んで見せる飾りの文（ヒーローのコピーの帯・フッタの寄稿の案内）は見出しの側
10. **明朝（`--font-serif` / `--font-display`）には `letter-spacing: var(--tracking-serif)` と
   `font-feature-settings: var(--feature-serif)` を必ず添える**（書かないと親の字間を継ぐ。ロゴ `.brand-logo` の字間だけ別）

## 罠

**Jekyll / Liquid**
- **相対パス**: このサイトは `{{base}}` で `../` を数える。新しいレイアウトでも `{% include base.html %}` を先頭に置く
- **号かどうかの判定は `page.tags contains 'index'`**。`articles_in_volume` の有無で見ない（WIP 号に無い）
- **Liquid の `where` は plugin が後付けした値（`volume_num` 等）を拾えず、黙って 0 件を返す**。`where_exp` を使う
- **並べ替えは Liquid でやらず `site.data.home.posts` / `series_posts` を使う**。Liquid の `sort` は 1 キーで同日の順が保証されない。
  「新しい順」は公開日（`published_on`）で数える（ファイル名の日付は地域会議レポートだと開催日寄りでずれる）
- **公開日は git の履歴が無いと 0067 号以降が狂う**（`_plugins/published_on.rb`）。CI の checkout は `fetch-depth: 0`
- **引数なしの `Date.new` は例外でなく紀元前 4712 年を返す**。読めない日付を rescue 頼みで倒さない
- **Markdown の中に置かれる include（`index_toc.md` とその部品）は空行を出さない**。根は block 要素（div）にする
  （インライン要素で始めると kramdown が段落として読む）

**CSS**
- **記事本文（`.article-body`）は reset の外**。20 年分の md が UA 既定の余白に頼っている。
  素に戻しているのは案A の面（`.site-header` / `.home` / `.site-footer` / `.article-chrome` 等）の中だけ
- **号の目次（`.vol-toc`）は本文（`.post-body`）の中に置かれる**。目次に部品を足す時は templates 層の index_toc.md の節に書く
  （components 層に書くと `.post-body p` 等に負ける）
- **`hidden` 属性は CSS の `display` に負ける**。`hidden` で出し入れする要素には `.x[hidden] { display: none; }` を添える
- **横のはみ出しの犯人は要素とは限らない**（折れない長い URL・文中の code）。`tools/review/shoot.mjs` が名指しできる

**ビルド環境**
- **CI は LANG 未設定**で、日本語ファイル名が ASCII-8BIT になり Jekyll が落ちる。`_plugins/encoding_utf8.rb` が対策（消さない）。
  macOS では再現しない
- **Gemfile.lock の PLATFORMS** は `ruby` / `x86_64-linux` / `arm64-darwin` の 3 つが要る。
  `bundle lock --add-platform` は既存のものを落とすことがあるので、実行後に確かめる
- **CF の「Retry deployment」は同じコミットを焼き直すだけ**。直したのに同じエラーが出る時はビルド対象のコミットを疑う
- **CF の production branch は `renewal`**（Settings → Build → Branch control）。ここが違うと `wrangler versions upload` だけが走り、
  ビルドが緑でもサイトが更新されない

**スクリーンショット（Chrome headless）**
- **OS のダークモードを拾う**。ライトで撮るなら `--blink-settings=preferredColorScheme=1`
- **ウィンドウは 500px より狭くならない**。狭い幅は iframe に入れて撮る（`tools/shot-compare.sh` がそうしている）
- ダークの検分は、OS の配色とスイッチが逆向きの組み合わせも見る（Playwright の `emulateMedia({ colorScheme })`）
