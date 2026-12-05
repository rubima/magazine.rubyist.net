# CLAUDE.md — るびまリニューアル プロトタイプ

@~/.claude/nagaya.md

Rubyist Magazine（るびま、magazine.rubyist.net）のリニューアル試作リポジトリ。
本家 `rubima/magazine.rubyist.net` の private ミラー（`rubima/rubima-renewal`）で、taea がデザインリニューアルを担当している。

## ブランチの家割り（重要）

| ブランチ | 役割 | 掟 |
|---|---|---|
| `master` | **上流の鏡**（本家の写し） | 直接コミットしない。上流同期専用 |
| `renewal` | **リニューアルの幹**。全成果はここ | 作業ブランチはここから切り、PR でここへ戻す |
| feature 枝 | `renewal` から切る | 例: `tailwind-ka` |

- 上流同期: `git fetch upstream && git checkout master && git merge --ff-only upstream/master && git checkout renewal && git merge master`
- いつか本家に提案する際は `master..renewal` の差分が全貌になる。master を汚さないこと

## 進行表（GitHub Project）

**https://github.com/orgs/rubima/projects/1** 「るびま 2026 リニューアル」（rubima org・非公開・2026-09-19 開設）

- 列: **Backlog**（いつか）→ **Todo**（次やる）→ **In Progress** → **Review**（PR が出ている / ねこさん・編集部の返事待ち）→ **Done**
- 札 `Area`: デザイン（taea の手仕事・並走可）/ 実装 / 運用・相談
- 自動化: このリポジトリの open な Issue・PR は**自動で追加**される。新しい Issue は Backlog に落ちる。
  PR が Issue に紐づくとその Issue は Review へ、close / merge で Done へ
- **PR は列なしで入ってくる**（「追加時の初期列」は1種類にしか効かせられず、Issue 用の Backlog に使ったため）。
  PR を出したら Review に置く:
  `gh project item-list 1 --owner rubima --format json` で item id を引いて `gh project item-edit`（Status の field / option id は `gh project field-list 1 --owner rubima --format json`）
- PR 本文に `closes #N` / `refs #N` を書いて Issue と紐づけること（カンバンの自動化がこれで動く）
- 罠: **Status の選択肢を API（`updateProjectV2Field`）で入れ替えると option id が全部振り直され、既定のワークフローが
  「A value is required」で黙って止まる**。列を足し引きしたら Workflows 画面で赤い「！」を見て値を入れ直す。
  ビューの layout（Board）と Auto-add ワークフローは API に口が無く、画面操作でしか設定できない
- 「Auto-close issue」（カードを Done へ動かすと Issue が閉じる）は切ってある

## ビルドと確認

```bash
bundle install
bundle exec jekyll build          # _site/ に生成（約5秒）
bundle exec jekyll serve --port 4001   # ローカル確認
```

- デプロイ: Cloudflare Workers Builds（Git 連携・push で自動）。Build command `bundle exec jekyll build` → `npx wrangler deploy`（`wrangler.jsonc` が `_site` を静的配信）
- 本番: https://rubima-renewal.igiari.workers.dev/ （production branch: `renewal`。GitHub の default branch も `renewal`）
- ブランチプレビュー: `https://<ブランチ名>-rubima-renewal.igiari.workers.dev/`。PR には CF 公式 bot がプレビュー URL をコメントする

## リポジトリ構造（リニューアルで触る場所）

```
_layouts/
  home.html      … トップページ（案A）。_includes/home/ の5節を並べるだけ。帯を紙面いっぱいに敷くので幅の檻なし
  default.html   … 汎用ページ（FAQ・バックナンバー等。page.wide で広幅 1080px。
                   page.listing で一覧モード: .post-body の組版を着せず、案A の面として素に戻す）
  post.html      … 記事 + 号 index の二役（tags に 'index' を含むと号モード）。
                   号モード（号のページ・Issue #4）: 窓幅いっぱいの頭（volume/hero.html）の下に、目次原稿の本文を 1080px で流す。
                   目次は本文の中の index_toc.md が組む。本文に目次を書いている号（0064 号まで）は CSS で罫線の目次の行に整えるだけ。
                   記事モードは proto/a/article.html の翻訳:
                   記事の頭の下の本文の列（.article-main）の右に柱を立て、サイドバー（著者・目次・共有）はその中で sticky。
                   本文と柱は一組で画面の中央、記事の頭はその上に窓幅いっぱいの帯（Issue #90）。1120px 以下は本文の上の三枠に畳み、SHARE は画面下に浮かぶ
  series.html    … シリーズページ（プラグインが自動生成）
_includes/
  base.html      … 相対パス計算（下記「罠」参照）
  renewal_head.html / renewal_header.html / renewal_footer.html
  index_toc.md   … 号の目次（Issue #4）。振り分けは home_data.rb が済ませて page.volume_toc に配る（目次原稿の順は変えない）:
                   巻頭言（一行）→ 記事のカード（上ほど大きく: 大 2 列 / 中 3 列 / 小 4 列）→ 常設記事・外部リンク（一行ずつ）
                   → 編集後記（常設記事と同じ一行・書いた人つき。本文は載せない）。articles_in_volume が無い WIP 号は同号ディレクトリの記事を新しい順に自動収集し、
                   「この号はただいま編集中です」のお知らせは、題字の段の紹介文の下（volume/hero.html）と本文の最後（post.html）に置く
  volume/        … 号のページの部品: hero（頭。ヘッダ直下に号の写真 最大 5 枚を一列で右から左へ流す飾りの帯 → 題字の段
                   〔誌名・発行年月・号数 | 縦罫 | 誌の紹介〕。題字の段の窓の左右の端に前の号・次の号の矢印と号数〔Issue #181。行き先は home_data.rb の link_neighbors が号数の順で配る。
                   Ship 済みの号だけ・特集号には出ない。マウスの時は段の左半分・右半分に載るまで隠す（js/renewal.js。隠すのは renewal_head.html が描画前に付ける <html class="js"> の時だけ。矢印を押して移った直後はその側を動かさずに出しておく）。1320px 以下（題字の 1080px の列の外に置き場が無い幅。号の横移動だけの折り目）は段の一番下の左右の端に丸い矢印と、その横に小さな号数をいつも出す〔Issue #194〕〕。本文の誌の紹介の一文は post.html が外す）/ toc_card（目次の記事一枚。
                   トップと同じ .card。写真の無い記事はどの段でも色面を置かず題と説明文だけ（.vol-card-text）。題と説明文の字は写真の有る無しで変えず段ごとに一つ。難易度は日付の隣に小さな字）
  icon_wip.html  … 「編集中」の印（Material Icons の construction＝工事の道具をインライン SVG・単色。鉛筆は Edit ボタンに見えるのでやめた）。編集中のお知らせ（volume/wip_note.html。題字の段の紹介文の下と本文の最後の二か所・赤枠赤字）で使う
  tile_authors.html … 号の目次のカードの著者欄（author_chip.html の wide を着る。トップのカードと同じ: 1 名 A / 2 名 A・B / 3 名以上は顔 2 つ重ね「A ほか」）
  series_row.html … シリーズ一覧の一枚（地色の板。名前 → 紹介 → 最新 4 本のタイル → 本数とすべて読む。写真の無い記事は題と説明文だけ）
  listing_head.html … 一覧ページの頭（バックナンバー・シリーズ一覧・シリーズページ。Issue #37）
  volume_spread.html … バックナンバー一覧の号の見開き（一号一行。左に号の写真 3 枚、右に号数と目次の抜粋 6 本）
  volume_num.html … 号数の組み（頭の 0 は薄墨・大きな数字・小さな「号」）。ヒーローと見開きで共用
  home/          … トップの5節（hero / recent / indexes / shelf / about）+ card / index_list
                   card は trim（題の頭のシリーズ名を畳む）/ summary（説明文）/ nothumb / noauthor を受ける
  author_chip.html / author_face.html … 著者表記（人数で丸める・アバター無しは頭文字の丸）
  author_names.html … 一覧の著者名を「A・B」と全員ならべる。post_author は台帳キーなので生で表示しない。敬称は付けない
  author_byline.html … 著者枠の署名「本名 @ID」。ID がプロフィールへのリンク。本名の無い人は ID だけ
  icon_chevron.html … 矢印はこれ一本（Material Icons の chevron をインライン SVG）
  share_links.html … 共有ボタン3つ（X / Facebook / はてブ）。フッタと記事サイドバーで共用
  article/       … 記事ページの部品: rail_author（書いた人）/ recommend（るびまガチャ＝ランダムな号・同じ号の記事・最新記事。
                   JS がビルド時に焼いた号データ JSON からランダムに1本引く。JS 無しでは最新号のまま・Issue #141）
                   / backnumber（連載一覧。書いた人の枠の後ろ・Issue #137）
_data/
  series.yml     … シリーズ台帳（26本）。1件足すと /series/<tag>/ ページ・一覧・ナビに自動反映
  authors.yml    … 著者台帳。キーは記事 frontmatter の post_author と完全一致。
                   github: で GitHub アバター、icon: で手動上書き。各自 PR で育てる追記式
_plugins/
  series_pages.rb    … series.yml から /series/<tag>/ を生成
  home_data.rb       … トップのデータ供給（site.data.home）。記事に first_image / published_on /
                       author_list / volume_num を足す。号 index には volume（号の概要）と volume_toc（役どころで分けた目次。
                       編集後記の本文の HTML つき）を配る（Issue #4）。任意 frontmatter: 号 index の hero_image /
                       hero_caption / special_title、記事の thumbnail_text・thumbnail_image（本文の一枚目がカードに向かない時にタイル・号の写真に使う一枚）・message_list（寄せられたコメント集。「コメント」「メッセージ」の節の「### 名前」＋本文を js/renewal.js が Hotlinks と同じ dl に組み替える）・afterword（文末の「編集後記」。post.html が読む）
                       （全部無くても動く）
  author_note.rb     … 本文の「著者について」節をビルド時に切り出し、文末の著者枠へ移す（Issue #44）。md は無改造。
                       連名は人名見出しを台帳と照合して著者ごとに割り振る（a.note）。一人でも照合できなければ塊のまま。
                       台帳の bio より優先。長い節と Hotlinks（ゲスト紹介）は本文に残す。
                       article_content だけを加工し、post.content は RSS 用に全文を保持。元の見出し id は移設先に引き継ぐ
  backnumber.rb      … 本文の末尾の「… 連載一覧」「バックナンバー」節（箇条書き一つ）をビルド時に切り出し、文末の書いた人の後ろへ移す（Issue #137）。
                       md は無改造・post.content は RSS 用に全文のまま。連載名の繰り返しを畳み「【第 N 回】」を回の数字に分け、今の回を灯す。
                       元の見出し id は移設先に引き継ぐ。形の違う節は本文に残す
  page_nav.rb        … 何ページかに割った記事のページ送りを部品（nav.page-nav）に組み替える（Issue #164）。md は無改造・post.content は RSS 用に元のまま。
                       「[ [1](…) | 2 | [3](…) ]」（0008 号 Hotlinks。kramdown が一行の表に読んでいた）と
                       「[前のページへ] [目次へ] [次のページへ]」だけの段落（CGI 入門）の二つの形。形が違えば本文に残す
  foreword_title.rb  … 巻頭言の記事ページで、本文の頭の見出し（題）を外す（記事の頭の題に出すので二度出さない）。md は無改造。
                       題（headline）は home_data.rb が md の頭の見出し（# / ## / ###）から拾う。記事の頭の題は headline だけ、
                       <title>・og:title・RSS は「NNNN 号 巻頭言：題」。題の無い 0026・0044・0056 号は「NNNN 号 巻頭言」のまま
  volume_index.rb    … 号の目次（本文の節 / articles_in_volume）から「この号の記事と目次の紹介」を引く部品。difficulty / summary が使う
  summary.rb         … 記事の説明文 summary を決める（Issue #47-3）。目次の一言紹介 → 本文の冒頭の地の文 → 無し（head がサイトの説明に倒す）。
                       新しく文は作らない・frontmatter の欄も足さない。meta description / og:description と WIP 号の目次タイルが使う
  difficulty.rb      … 号の目次から過去の難易度を引き、その号の記事に difficulty を配る（Issue #36）。
                       記事ページの「掲載」の並びに出る。常設記事（FirstStepRuby）には配らない。難易度は 0066 号から廃止
  published_on.rb    … 記事の公開日（published_on）を一か所で決める（Issue #47-6）。0067 号からは git のマージ日
                       （HEAD の first-parent でファイルが足された日）、0066 号までは created_on、取れなければファイル名の日付。
                       トップの並び・記事の「掲載」・地域 Ruby 会議の採番が全部これを見る。staging では _site/build-info.txt に出所を書く
  encoding_utf8.rb   … CI（LANG=C）対策。消すと CF ビルドが落ちる
  search_index.rb    … サイト内検索の索引（Issue #129 / #163）。目録 search.json（Liquid）と本文の束 search/body-N.json（70 本ずつ・ビルド時 NFKC 済み）。
                       検索ページは search.html + js/search.js。明示的な号数（0042・42号・第42号）はその号へ移り、素の数字（42 等）は該当号への案内とキーワード検索を並べて出す。
                       ヘッダの検索の口（_includes/site_search.html）は search.html?q= へ GET で送るだけ（JS 無しでも号数の一覧が残る）。
                       口は二つ置いて幅で出し分ける: 広い画面はロゴの右、狭幅はメニューのパネルの一番上
  staging_noindex.rb … CF のビルド（環境変数 WORKERS_CI）の時だけ全ページ noindex + _headers の X-Robots-Tag +
                       robots.txt を出す。本家・ローカルでは何もしない（手元で試すなら RUBIMA_STAGING=1）
css/renewal.css  … リニューアルの全スタイル。素の CSS 一本・ビルド無し（旧 theme.css 等は未使用のまま残置）
js/renewal.js    … 記事の目次自動生成 + 冒頭画像のヘッダ昇格 + md 自前目次の掃除（効いている目次は外して柱を深く） + 狭幅 SHARE の出し入れ
                   + トップの本棚（スクロール・ポップ）+ ヘッダ右端の配色スイッチ（Issue #7）
                   + トップのヒーローのスライドショー（Issue #29-1。最大 5 枚・hero_image は 1 枚目に固定）
                   + バックナンバー一覧の年の目次で、読んでいる年を灯す（Issue #37）
                   + るびまガチャ（Issue #141。記事末尾のおすすめ欄で最新号の代わりにランダムな号を表示）
tools/
  generate_ogp.rb  … 仮 OGP 画像生成（ImageMagick + ヒラギノ。macOS ローカルで実行し、
                     images/ogp/ をコミットする運用。--force で全焼き直し）
  kaikan.rb        … 開巻: 記事はあるが index の無い号に WIP index を生成
  check_renewal.rb … 実記事の一時ビルドでアンカー・RSS・公開日・サムネイル・著者枠の紹介文の崩れ・複数号の開巻を検査（bundle exec ruby tools/check_renewal.rb）
  profile_lint.rb  … 著者枠の紹介文の崩れ（check_renewal.rb が落とす）と「見ておく」（長い・画像・節ごとの塊 等）の一覧。焼いた _site を読む（Issue #110）
  rubimakun/       … るびまくんの下書きを組む台本（Issue #27）。形の正本は poses.js（ES3 で書く。Illustrator と node が同じものを読む）。
                     preview.js で SVG の下見、build.sh で Illustrator に組んで .ai に保存（macOS + Illustrator。組む時に Illustrator が前に出る）。
                     出力は proto/rubimakun/。taea が .ai を手で仕上げ始めたら台本は用済み（流し直すと上書きする）
  people_flow.rb   … 号の流し込み（Issue #114）: 記事の authors: / guests: と号の articles_in_volume を一度に書く。
                     先に people_census.rb → people_ids.rb（名寄せ。判定の正本は people_merges.yml）。全号が済んだら撤去（#101）
  audit_nagashikomi.rb … 流し込み後の品質監査（Issue #114）: origin/master の元著者節から URL / @handle / 画像 / 見出し括弧書きが
                     落ちていないか、people_merges.yml の確定 github: が漏れていないかを検査（bundle exec ruby tools/audit_nagashikomi.rb [号範囲]）
  review/          … 検分帳（Issue #114）: pages.rb（ページの一覧とデータの警告）→ shoot.mjs（Playwright で撮って画面を測る。
                     横はみ出し・読めない画像・書いた人の枠の欠け。--check-only で測るだけ）→ sheet.html（Artifact の本体。判定は db の verdicts）。
                     開発用の Node（cd tools/review && npm install）。サイトのビルドには使わない。出力は tmp/review/（git に入らない）
                     pages.rb --all で全号（号かどうかは tags に index を含むかで見る。RubyKaja も一号）、shoot.mjs --thumb で一ページ一枚、
                     links.mjs で本文のリンク切れと読めない画像（サイト内は _site の実物、外部は実際に取りに行く。Issue #128）
  kenbuncho/       … 編集部と共有する検分帳（Issue #128）。https://rubima-kenbuncho.igiari.workers.dev/ （GitHub ログイン・rubima org）。
                     Cloudflare の Worker 一つ（画面 public/ と API src/）＋ D1 ＋ R2 ＋ Access ＋ GitHub App。サイト本体とは別の Worker で、
                     出すのは手元から（ruby tools/kenbuncho/publish.rb。Git 連携のビルドは無い）。
                     コメント一件 = Issue 一件（ラベル「検分帳」）。Issue が閉じるとコメントが「対応済み」になるので、
                     直しの PR には closes #N を書く。撮り直し・初回の設定・罠は tools/kenbuncho/README.md。リニューアルが済んだら撤去
.github/workflows/
  kaikan.yml       … 開巻の自動 PR（新しい号の最初の記事 push で発火）
articles/NNNN/_posts/  … 記事本体（YYYY-MM-DD-名前.md）と号 index（*-index.md）
```

## 設計方針（変えないこと）

1. **既存記事の本文は無改造**。20年分の資産にレイアウトの服だけ着せ替える。
   ただし **frontmatter のメタデータ（`post_author` 等）は機械で足してよい**（Issue #51 で B 案を採択・2026-10-09）。
   号ごとの PR に割って編集部がレビューできる形にすること。本文（`---` より下）には触らない
2. **記事本文は 740px（本文 17px・スマホ 16px）、タイル面は 1080px** の二段構え（hibi = taea.kani.show 譲りの骨格。
   記事本文は issue #23 で 640 → 740px / 16 → 18px、Issue #187 で 17px に。トークンは `--container-article`）
3. **編集部の運用を重くしない**。新機能は「yml に足すだけ」「マージするだけ」に寄せる
4. デザイントークンは `css/renewal.css` の `:root` 変数。ダークは **OS 追従 + 配色スイッチで上書き**（Issue #7）:
   `<html data-theme="light|dark">` があればそれ、無ければ `prefers-color-scheme`（= 自動）。
   選んだ値は `localStorage` の `rubima-theme`、描画前に `renewal_head.html` のインラインスクリプトが当てる
5. **WIP号方式**: 号 index の frontmatter `wip: true` で「🚧 編集中」表示 + noindex + 目次自動収集。
   Ship = 巻頭言 + `articles_in_volume` を書いて `wip` を外す（詳細: taea.esa.io posts/1027）

## 書いた人（authors:）の決め方（号の流し込み・検分の物差し。Issue #114・2026-11-23 taea 判）

書いた人の欄は「**記事の文を書いた人**」の欄。顔・GitHub・紹介文・著者ごとの一覧（#101）は一人を指す前提で作ってある。
クレジットを漏れなく拾う場ではない。流し込みも検分（敵対的レビュー含む）もこの物差しで測ること。

**入れる**
- 本文の「書いた人：」の行、節ごとの「書いた人」の欄、本文末の署名（例: 0042 福岡 Ruby 会議 01 の「@morygonzalez ＆ @Spring_MT」。
  署名に並ぶ人は、一部の節しか書いていなくても全員入れる）
- 役つきで本文に名がある人: 訳（`role: 訳`）・注釈（`role: 注釈`。例: 0037 の「書いた人：yhara (注釈：nari3)」）・編集・まとめ
- 対談・インタビュー: 聞き手は `authors:` に `role: 聞き手`、語り手は `guests:`
- 本文に個人の書き手があれば**個人だけ**。元の目次の名乗りが「〇〇 Ruby 会議 NN 実行委員会」でも団体は並べない

**入れない**
- **撮影・写真提供の人**（名前は本文の「写真の提供」の節に残る。入れると収拾がつかない）
- **寄せ書き**: 編集後記（EditorsNote）・周年のたより（NNNN-Comments）・特集の入口の「識者からのメッセージ」など。
  一人ずつ署名があっても `るびま編集部`（github: rubima）か、元の目次の署名（例: 0041 200Special の「編集：ささだ」）で畳む
- **文末のあいさつだけに名がある人**（例: 0040 岡山 Ruby 会議 01 の「最後に　実行委員長　山口真央」）。レポートの書き手とは言えない
- 敬称（「高井さん」）や、サービス上の別名（Flickr の「recompile_net」）のままの名前。台帳（`tools/people_merges.yml`）の本名に寄せる

**人数は 6 人くらいが目安**（`authors:` の数。語り手の `guests:` は別に数える・2026-11-23 taea 判）。決まりではなく目安。
新しく個人に開く時、7 人以上になりそうなら団体名（元の目次の署名）で畳むか taea に相談する。
例: 0035 rk10interview は聞き手 6 人で個人のまま。前から 7 人の 0043 RubyKaigi2013・0050 松江 Ruby 会議 05 もそのまま（畳まない）。
人数に関わらず、**呼び名（「みうら」「中村」）だけで誰か分からない人が多い**なら団体名のまま（例: 0036 RubyConf2011 は「RubyConf 参加者一同」）。

**書く欄は `name` / `github` / `role`（と `profile`）だけ。`x:` は書かない**（2026-11-23 廃止）。X のハンドルは表示に使わない
（署名に出すのは GitHub だけ・顔も GitHub だけ）ので、本文に「@handle」があっても frontmatter には持ち込まず、
名寄せ帳（`tools/people_merges.yml` の `x:`）に置く。`tools/check_renewal.rb` が frontmatter の `x:` を見つけると落ちる。
理由: X のアカウントは人の紐づけに使えず、みんなが書いているものでもないのでリニューアルの必須要件ではない。欄を設けると書き手・編集の手間も増える。
ただし**紹介文の原文に筆者の意思で書かれていたアカウント**（「著者について」の人名見出しの「郡司啓(@gunjisatoshi)」等）は落とさない。
流し込みで見出しが名前だけになった時は、原文の書き方のまま（リンク付きならリンク付き）`profile:` の頭に一行で戻す。所属・本名の書き添えも同じ（2026-11-24 taea 判）

**個人が分からない時だけ**団体名（「〇〇 Ruby 会議 NN 実行委員会」）のまま。迷ったら本家の号の目次の「書いた人 :」を基準にする。

**検分・レビューで直す時の作法**
1. 直すのは**誤り**だけ（違う人に付いている・名前の誤記・切れたリンク・本文に無い人）。**足せる情報**（クレジットの補い・ID の追加）は PR に入れず、一覧で提案する
2. マージ済みの号と**書き方が変わる直し**（例: 編集後記を個人に開く）は入れずに「要相談」として出す。揃いが網羅より先
3. 書いた人を変える時は、**本文の根拠の行**（ファイルと行番号・引用）を PR に添える
4. 触るのは frontmatter だけ。本文・plugin・CSS には触らない（仕組みの直しが要るなら別に相談）
5. 名前を替えたら `tools/people_merges.yml` にも足す
6. **紹介文（`profile:`）の切れたリンクは張り替えない**。紹介文は本文の「著者について」から移した本人の文なので、当時のまま残す
   （web.archive.org の保存版や今のサイトへの張り替えはしない・2026-11-23 taea 判）。本家が揃えた張り替え（RubyEventCheck の cosen.se 等）の漏れを合わせるのは可

## スタイリングの掟（2026-11-14 改定・素の CSS に戻した。Issue #66）

`css/renewal.css` 一本を手で書く。ビルドも Node も要らない（直せばそのまま配信される）。
2026-07〜11 は Tailwind v4 で書いていたが（PR #1）、使い方が軽く、罠と工程の重さ（原稿と焼き上がりの二重コミット等）が
見合わないので戻した。戻す工事は画素比較で据え置き確認済み

1. **層は三つ**（`@layer base, components, templates;`。後ろほど強く、詳細度より層の順が先に効く）
   - `base` … 要素の素地（body / a / main）
   - `components` … 部品・md 語彙・JS が付け外しする状態・細工（柱と sticky、`:has()`、罫線グリッドの擬似要素、本棚 等）
   - `templates` … テンプレの一点物。**_layouts / _includes のファイルごとに節を切って**置く。components の部品より常に勝つ
2. **md（記事本文・号 index）から使う class は components 層**。components 層がそのまま「**md 語彙の台帳**」になる
3. **記事本文のタイポグラフィは要素セレクタ**（`.article-body h2` 等）。md 無改造の掟の続き
4. **class 名は意味で付ける**（`.hero-title` / `.card-date` 等）。見た目の名前（`.mt-4` `.red`）は付けない。
   同じ組み合わせが 3 回出たら components 層の部品に昇格させる
5. **狭幅の折り目は 900px（narrow）と 480px（phone）の二つ**。`@media (max-width: 900px)` / `(max-width: 480px)` と「以下」で書き、
   同じ要素なら phone を narrow より後に置く
6. **CSS の入れ子（`&`・ルールの中の `@media`）は使わない**。Safari / iOS 17.2 未満・Chrome 120 未満は入れ子を丸ごと読み飛ばす
7. **ダークは `:root` のトークンを差し替えるだけ**。部品ごとの色が要る時もトークン（`--lv-low-bg` 等）を立てて `:root` 側で切り替える。
   ダークの `:root` は「`[data-theme="dark"]`」と「`@media (prefers-color-scheme: dark)` の `:not([data-theme="light"])`」の
   **二か所に同じ中身**がある。片方だけ直すと「自動」と「ダーク固定」で色が割れる
8. **明朝（`--font-serif` / `--font-display`）の字間は `letter-spacing: var(--tracking-serif)`**（値は 0。記事タイトルに揃えた・2026-11-15）。
   明朝を使う見出しを足したら必ずこれを書く（`.site-header` / `.home` / `.site-footer` が 0.02em を配るので、書かないと継いで開く）。仮ロゴ `.brand-logo` だけ除外。
   あわせて **`font-feature-settings: var(--feature-serif)`（= `"palt"`）も必ず添える**（明朝は全部プロポーショナル詰め・2026-11-16。こちらは仮ロゴにも当てる）

## 罠（先人が踏んだもの）

- **base.html の相対パス**: このサイトは `{{base}}` で `../` を数える方式。ディレクトリ URL（`/series/` 等）は
  index.html ぶん1段深く数える補正が入っている。新レイアウトでも必ず `{% include base.html %}` を先頭に
- **CI は LANG 未設定**: 日本語ファイル名が ASCII-8BIT になり Jekyll が落ちる → `_plugins/encoding_utf8.rb` が対策。
  対策の本体は `Jekyll::URL.unescape_path` へのパッチ（`path.encode("utf-8")` が傷口）。
  `Encoding.default_external` の設定だけでは**原理的に足りない**——Ruby はファイルシステムの
  エンコーディングを初回アクセス時に確定してキャッシュするが、Jekyll は「_config.yml を読む →
  プラグインを読む」の順なので、プラグインが動く頃には手遅れ（2026-09-09 に CF で再発して判明）
- **この罠は macOS ローカルでは再現しない**: APFS が常に UTF-8 でファイル名を返すため、
  `LANG=C bundle exec jekyll build` は通ってしまう（Linux 専用の罠）。再現するには
  ASCII-8BIT のパスを直接 `Jekyll::URL.unescape_path` に渡す
- **CF の「Retry deployment」は同じコミットを焼き直すだけ**。push した修正を取りに行かないので、
  直したのに同じエラーが出続ける時はまずビルド対象のコミットハッシュを疑う
- **CF の production branch は Worker 作成ウィザードで指定できない**（リポジトリの default branch が
  自動採用される）。作成後に Settings → Build → Branch control で設定する。ここが `renewal` に
  なっていないと、非production 用の `npx wrangler versions upload` が走る。これは **version を
  置くだけでルートを張らない**ので、ビルドが緑になってもサイトが更新されない（`workers.dev` は
  error 1042 の 404）。切り分けは `npx wrangler deployments list --name rubima-renewal` と
  `versions list` の比較——version だけ増えて deployment が増えていなければこの症状
  （2026-09-09 の org 移管でプロジェクトを作り直した際に踏んだ）
- **Gemfile.lock の PLATFORMS**: `ruby` / `x86_64-linux`（CF 用）/ `arm64-darwin`（ローカル用）の3つが必要。
  `bundle lock --add-platform` は既存プラットフォームを落とすことがあるので、実行後に3つ揃っているか確認
- **同じブランチを複数 worktree で checkout できない**（git の掟）
- 号レイアウトの判定は `page.tags contains 'index'`。`articles_in_volume` の有無で判定してはいけない（WIP号に無いため)
- **号の目次（.vol-toc）は目次原稿の本文（.post-body）の中に置かれる**。本文の組版（段落の空き・リンクの下線・画像の余白と角丸）を
  かぶるので、templates 層の `:where(.vol-toc) :where(…)` で素に戻している（詳細度ゼロ。部品の指定は全部これに勝つ）。
  目次に部品を足す時、components 層に書くと `.post-body p` 等に負ける——templates 層の index_toc.md の節に書くこと
- **index_toc.md の出力の根は block 要素（div）にする**。`<a>` 等のインライン要素で始めると kramdown が段落として読み、空行で割れる
- **記事本文（.article-body）は reset の外**。20 年分の md が UA 既定の余白（ul の字下げ等）に頼っているので、
  記事の飾り（見出し・サイドバー・文末・レコメンド）だけに `.article-chrome` を貼って素に戻している
- **md 自前の目次 `- Table of content` + `{:toc}` は約 200 記事で効いていない**（`{:toc}` が字下げされていて kramdown が拾わない）。
  サイドに目次を作るので、js/renewal.js がその一行と直前の「目次」見出しを本文から外している。
  **効いている約 200 記事（`#markdown-toc`）も本文から外し、その記事だけ柱の目次を h4 以下まで深くする**
  （柱は普段 h2・h3 だけ。md の目次は h4 以下も拾うので、ただ外すと 151 本で道案内が欠ける。2026-11-20 taea 判）
- 「描画据え置き」工事（HTML の class や CSS の書き方が変わるリファクタ）の検収は `tools/shot-compare.sh`
  （Chrome headless 決定論スクショ + ImageMagick 画素比較。使い方はスクリプト冒頭）。
  既定でライト / ダーク両方撮る。`PAGES` / `RESP_PAGES` で撮るページを差し替えられる。
  台帳に afterword・bio を持つ記事がまだ無いので、文末の箱を検分する時は before / after の両方に仮の値を差して焼く
- **公開日は git の履歴が無いと 0067 号以降が狂う**: `_plugins/published_on.rb` はマージ日を git から引く。
  履歴の浅い clone（`actions/checkout` の既定 depth 1 など）だと、それを見分けてファイル名の日付に倒し、警告を出す。
  本家の GitHub Actions は `fetch-depth: 0` を入れてある。0066 号までは created_on なので履歴が無くても変わらない
- **「新しい順」は `created_on`（公開日）で数える**。ファイル名の日付は地域会議レポートだと開催日寄りで、
  公開順とずれる（例: 0066 ながらRuby会議01 = ファイル名 2025-09 / 公開 2026-05）。しかも `created_on` は
  20 年ぶん書式が揺れている（Date / `2019/03/26` / `2013年2月24日` / 無し）。`home_data.rb` の
  `published_on` が吸収済み。**並べ替えは Liquid でやらず `site.data.home.posts` / `series_posts` を使う**。
  Liquid の `sort` は1キーで同日の順が保証されず、連載の本編が付録ページの後ろへ沈む（PR #67 で踏んだ）
- **Liquid の `where` は plugin が後付けした値（`volume_num` 等）を拾えず 0 件を返す**。`where_exp` なら拾える
  （`site.posts | where_exp: "p", "p.volume_num == vnum"`）。エラーにならず黙って空になるので気づきにくい
- **引数なしの `Date.new` は例外でなく紀元前 4712 年を返す**。読めない日付を rescue 頼みで倒すと、
  `created_on` の無い号が「大昔」扱いになり最新号が棚の奥へ飛ぶ（2026-09-19 に踏んだ）
- **Chrome headless のスクショは OS のダークモードを拾う**。ライトで撮るなら
  `--blink-settings=preferredColorScheme=1`。本棚の検分は `?scroll=300&pop=0053` の裏口が使える
- **部品の側に素の `@media (prefers-color-scheme: dark)` を書かない**（ダークは `:root` のトークンで切り替える）。部品に直接書くと、OS がダークでスイッチを「ライト」にした人にだけ効いて配色が混ざる。
  検分は Playwright の `emulateMedia({ colorScheme })` で OS を偽装し、スイッチと逆向きの組み合わせも必ず見る
- **Chrome headless の窓は 500px より狭くならない**。`--window-size=375,…` でも innerWidth は 500 のままで、
  撮れるのは 500px 画面の左 375px——`@media (max-width: 480px)` が一度も効かない。shot-compare.sh は
  500px 未満の幅をその幅の iframe に入れて撮る（2026-10-09 に判明。それ以前の 375px 検分は 500px 相当だった）
- **CSS の入れ子は古いブラウザが丸ごと読み飛ばす**。Safari / iOS 17.2 未満・Chrome 120 未満は `.x { @media … { … } }` を
  無視する——Tailwind 時代に狭幅の組み替えが古い iPhone で消えて判明（2026-10-09）。平らに書くこと
- **`hidden` 属性は CSS の `display` に負ける**。UA の `[hidden] { display: none }` は一番弱いので、`display: flex` 等を当てた要素は
  `hidden` を付けても見えたまま。`hidden` で出し入れする要素には `.x[hidden] { display: none; }` を添える
  （ヒーローのスライド操作が JS 無しでも見えていた。Tailwind 時代からの見落とし・2026-11-15 に直した）
- **案A の面（.site-header / .home / .site-footer / 記事の飾り .article-chrome）の中だけ余白とリンクを素に戻している**（preflight を
  入れていないため。renewal.css の components 層の `:where(...)` リセット）。この外に案A の部品を持ち出す時は余白に注意
- **横のはみ出しの犯人は要素とは限らない**。本文に生で書いた長い URL や長い文中の code は、折れない文字として箱を突き破る
  （要素の幅を測っても見つからない）。`.article-body` の `overflow-wrap: break-word` で折っている（2026-11-19。それまでスマホで 5 本はみ出していた）。
  `tools/review/shoot.mjs` は子を一つずつ隠してはみ出しが消える枝を辿るので、文字が犯人でも名指しできる

## 関連ドキュメント（taea.esa.io）

- posts/1026 … 事前調査（現状サイト・技術スタック・デザイン参考）
- posts/1027 … リリースフロー提案: WIP号方式
- posts/1028 … 進捗報告 2026-07-06（プロトタイプ一式の全容）
- posts/1029 … git worktree 解説（番頭+職人方式の作業場について）

## 現在の残課題

- ~~Tailwind 化~~ ✅ PR #1（2026-07-07）→ ~~Tailwind やめ~~ ✅ Issue #66（2026-11-14。素の CSS 一本に戻した・見た目据え置き）
- **トップページ案A の本実装**（2026-09-19 着手・枝 `top-page-a`）: ねこさん相談 6 項目は proto/RULES.md の 🤝。
  ダーク配色「夜の書斎」は仮仕立て。狭幅ヘッダはメニューボタンで開くパネルに畳んだ（Issue #20）。
  SHARE の Mastodon は保留。次は記事ページ（Issue #9 / #23）
- **漆塗り（進行中 2026-07-08〜）**: 「るびま」ロゴ作字・カラースキーム確定・OGP テンプレ本デザイン（taea のデザイン担当領域）
- 検索 / 人気記事 / コミッター図鑑（本家 issue #613）
- OGP 生成の CI 移行（現状は macOS ローカル生成 + コミット）
